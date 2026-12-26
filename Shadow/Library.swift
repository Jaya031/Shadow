import AVFoundation
import Observation
import UIKit
import UniformTypeIdentifiers

extension UTType {
    static let shadowClip = UTType(exportedAs: "com.deepu.shadow.clip")
}

struct Playlist: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var clipIDs: [String] = []
}

/// Clips on disk: Application Support/Clips/<id>/{clip.plist, audio.<ext>, artwork}.
@MainActor @Observable
final class Library {
    private(set) var clips: [Clip] = []
    private(set) var playlists: [Playlist] = []
    private(set) var lastPlayed: [String: Date] = [:]
    private(set) var chunks: [String: [Chunk]] = [:]   // by clip ID
    var message: String?
    @ObservationIgnored let root: URL

    static let subtitleTypes = ["lrc", "srt", "vtt"]
    static let audioTypes = ["m4a", "mp3", "wav", "aac", "aif", "aiff", "caf", "flac", "mp4", "m4b"]

    init(root: URL = URL.applicationSupportDirectory.appending(path: "Clips")) {
        self.root = root
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        if let data = try? Data(contentsOf: listFile), let saved = try? JSONDecoder().decode(Lists.self, from: data) {
            playlists = saved.playlists
            lastPlayed = saved.lastPlayed
            chunks = saved.chunks ?? [:]
        }
        reload()
    }

    // MARK: Playlists and history

    private struct Lists: Codable { var playlists: [Playlist]; var lastPlayed: [String: Date]; var chunks: [String: [Chunk]]? }
    private var listFile: URL { root.appending(path: "lists.json") }

    private func saveLists() {
        do { try JSONEncoder().encode(Lists(playlists: playlists, lastPlayed: lastPlayed, chunks: chunks)).write(to: listFile, options: .atomic) }
        catch { message = "The playlists could not be saved. \(error.localizedDescription)" }
    }

    var recentlyPlayed: [Clip] {
        clips.filter { lastPlayed[$0.id] != nil }.sorted { lastPlayed[$0.id]! > lastPlayed[$1.id]! }
    }

    /// Accents in the library with their number of clips, most clips first.
    var accents: [(accent: Accent, count: Int)] {
        Dictionary(grouping: clips.compactMap(\.accentInfo), by: \.self).map { ($0.key, $0.value.count) }
            .sorted { ($1.count, $0.accent.name) < ($0.count, $1.accent.name) }
    }

    func isSaved(_ chunk: Chunk, for clip: Clip) -> Bool { chunks[clip.id, default: []].contains { $0.start == chunk.start && $0.end == chunk.end } }
    func toggleSaved(_ chunk: Chunk, for clip: Clip) {
        if isSaved(chunk, for: clip) { chunks[clip.id]?.removeAll { $0.start == chunk.start && $0.end == chunk.end } }
        else { chunks[clip.id, default: []].append(chunk) }
        saveLists()
    }

    func markPlayed(_ id: String) { lastPlayed[id] = .now; saveLists() }
    func clips(in playlist: Playlist) -> [Clip] { playlist.clipIDs.compactMap { id in clips.first { $0.id == id } } }
    func playlist(_ id: UUID) -> Playlist? { playlists.first { $0.id == id } }

    func addPlaylist(_ name: String, with clip: Clip? = nil) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        playlists.insert(Playlist(name: clean.isEmpty ? "New Playlist" : clean, clipIDs: clip.map { [$0.id] } ?? []), at: 0)
        saveLists()
    }

    func change(_ id: UUID, _ edit: (inout Playlist) -> Void) {
        guard let i = playlists.firstIndex(where: { $0.id == id }) else { return }
        edit(&playlists[i])
        saveLists()
    }

    func add(_ clip: Clip, to playlist: Playlist) { change(playlist.id) { if !$0.clipIDs.contains(clip.id) { $0.clipIDs.append(clip.id) } } }
    func deletePlaylist(_ id: UUID) { playlists.removeAll { $0.id == id }; saveLists() }

    /// Saves changed details (title, speaker, accent). The audio file is not touched.
    func update(_ clip: Clip) throws {
        try PropertyListEncoder().encode(clip).write(to: folder(clip.id).appending(path: "clip.plist"), options: .atomic)
        reload()
    }

    func folder(_ id: String) -> URL { root.appending(path: id) }
    func audioURL(_ clip: Clip) -> URL { folder(clip.id).appending(path: "audio.\(clip.audioExt)") }
    @ObservationIgnored private let cache = NSCache<NSString, NSArray>()
    /// Changes when a picture changes, so every screen that shows one draws it again.
    private var pictureCount = 0
    static let mostPictures = 6

    /// The first picture. Lists, cards and the lock screen use it.
    func artwork(_ clip: Clip) -> UIImage? { pictures(clip).first }

    /// All pictures of a clip, in order.
    func pictures(_ clip: Clip) -> [UIImage] {
        _ = pictureCount
        if let known = cache.object(forKey: clip.id as NSString) as? [UIImage] { return known }
        let images = pictureFiles(clip).compactMap { UIImage(contentsOfFile: $0.path) }
        cache.setObject(images as NSArray, forKey: clip.id as NSString)
        return images
    }

    /// Files: "artwork", then "picture-2", "picture-3" and so on.
    private func pictureFiles(_ clip: Clip) -> [URL] {
        (1...Self.mostPictures).map { folder(clip.id).appending(path: Self.pictureName($0)) }.filter { FileManager.default.fileExists(atPath: $0.path) }
    }
    private static func pictureName(_ number: Int) -> String { number == 1 ? "artwork" : "picture-\(number)" }

    /// Replaces all pictures of a clip. An empty list removes them.
    func setPictures(_ data: [Data], for clip: Clip) throws {
        defer { forgetPicture(clip.id) }
        for file in pictureFiles(clip) { try FileManager.default.removeItem(at: file) }
        try Self.write(data, to: folder(clip.id))
    }

    private static func write(_ pictures: [Data], to folder: URL) throws {
        for (i, data) in pictures.prefix(mostPictures).enumerated() { try data.write(to: folder.appending(path: pictureName(i + 1)), options: .atomic) }
    }

    private func forgetPicture(_ id: String) {
        cache.removeObject(forKey: id as NSString)
        pictureCount += 1
    }

    func reload() {
        let folders = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: [.creationDateKey])) ?? []
        let dated: [(Date, Clip)] = folders.compactMap { url in
            guard let data = try? Data(contentsOf: url.appending(path: "clip.plist")),
                  let clip = try? PropertyListDecoder().decode(Clip.self, from: data) else { return nil }
            let date = (try? url.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? .distantPast
            return (date, clip)
        }
        clips = dated.sorted { $0.0 > $1.0 }.map(\.1)
    }

    /// Saves a clip. A clip with the same ID is replaced, so a corrected transcript updates in place.
    @discardableResult
    func save(_ file: ClipFile) throws -> Clip {
        let fm = FileManager.default
        let temp = root.appending(path: ".new-\(UUID().uuidString)")
        try fm.createDirectory(at: temp, withIntermediateDirectories: true)
        do {
            try file.audio.write(to: temp.appending(path: "audio.\(file.clip.audioExt)"))
            try Self.write([file.artwork].compactMap(\.self) + (file.pictures ?? []), to: temp)
            try PropertyListEncoder().encode(file.clip).write(to: temp.appending(path: "clip.plist"))
            let target = folder(file.clip.id)
            if fm.fileExists(atPath: target.path) { try fm.removeItem(at: target) }
            try fm.moveItem(at: temp, to: target)
        } catch {
            try? fm.removeItem(at: temp)
            throw error
        }
        forgetPicture(file.clip.id)
        reload()
        return file.clip
    }

    func delete(_ clip: Clip) {
        try? FileManager.default.removeItem(at: folder(clip.id))
        forgetPicture(clip.id)
        for i in playlists.indices { playlists[i].clipIDs.removeAll { $0 == clip.id } }
        lastPlayed[clip.id] = nil
        chunks[clip.id] = nil
        saveLists()
        reload()
    }

    /// Writes a `.shadowclip` file for the share sheet.
    func export(_ clip: Clip) throws -> URL {
        let pictures = pictureFiles(clip).compactMap { try? Data(contentsOf: $0) }
        let file = ClipFile(clip: clip, audio: try Data(contentsOf: audioURL(clip)),
                            artwork: pictures.first, pictures: pictures.count > 1 ? Array(pictures.dropFirst()) : nil)
        let name = clip.title.components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>\n")).joined(separator: "-")
        var short = name.prefix(80)
        while short.utf8.count > 200 { short.removeLast() }   // a file name can hold 255 bytes, and one emoji can use 28
        let url = URL.temporaryDirectory.appending(path: "\(short.isEmpty ? "Clip" : String(short)).shadowclip")
        try file.encoded().write(to: url, options: .atomic)
        return url
    }

    /// Imports any mix of `.shadowclip` files and audio files with their lyrics files.
    @discardableResult
    func importFiles(_ urls: [URL]) async -> [Clip] {
        let scoped = urls.filter { $0.startAccessingSecurityScopedResource() }
        defer { scoped.forEach { $0.stopAccessingSecurityScopedResource() } }
        var added: [Clip] = []
        var problems: [String] = []

        for url in urls where url.pathExtension.lowercased() == "shadowclip" {
            do {
                let file = try ClipFile.decode(try Data(contentsOf: url))
                try await checkAudio(file)
                added.append(try save(file))
            }
            catch { problems.append("\(url.lastPathComponent): \(error.localizedDescription)") }
        }
        let audio = urls.filter { Self.audioTypes.contains($0.pathExtension.lowercased()) }
        let subs = urls.filter { Self.subtitleTypes.contains($0.pathExtension.lowercased()) }
        let known = ["shadowclip"] + Self.audioTypes + Self.subtitleTypes
        problems += urls.filter { !known.contains($0.pathExtension.lowercased()) }.map { ImportError.unreadable($0.lastPathComponent).localizedDescription }
        if audio.isEmpty, !subs.isEmpty { problems.append(ImportError.noAudio.localizedDescription) }
        for url in audio {
            let base = url.deletingPathExtension().lastPathComponent
            let match = subs.first { $0.deletingPathExtension().lastPathComponent == base }
                ?? (audio.count == 1 && subs.count == 1 ? subs[0] : nil)
            do { added.append(try await importAudio(url, lyrics: match, title: base)) }
            catch { problems.append("\(url.lastPathComponent): \(error.localizedDescription)") }
        }
        if !problems.isEmpty { message = problems.joined(separator: "\n") }
        return added
    }

    /// Refuses a clip that iOS cannot play. Without this check the player would show "playing" in silence.
    private func checkAudio(_ file: ClipFile) async throws {
        let temp = URL.temporaryDirectory.appending(path: "check-\(UUID().uuidString).\(file.clip.audioExt)")
        defer { try? FileManager.default.removeItem(at: temp) }
        try file.audio.write(to: temp)
        guard (try? await AVURLAsset(url: temp).load(.isPlayable)) == true else { throw ImportError.damaged("iOS cannot play its audio.") }
    }

    private func importAudio(_ url: URL, lyrics: URL?, title: String) async throws -> Clip {
        let duration = try await AVURLAsset(url: url).load(.duration).seconds
        guard duration.isFinite, duration > 0 else { throw ImportError.unreadable(url.lastPathComponent) }
        var lines: [Line] = []
        if let lyrics {
            let data = try Data(contentsOf: lyrics)
            let isUTF16 = data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF])
            let encodings: [String.Encoding] = isUTF16 ? [.utf16] : [.utf8, .windowsCP1252, .isoLatin1]
            guard let text = encodings.lazy.compactMap({ String(data: data, encoding: $0) }).first else { throw ImportError.unreadable(lyrics.lastPathComponent) }
            lines = SubtitleParser.parse(text, ext: lyrics.pathExtension, duration: duration)
        }
        let clip = Clip(id: UUID().uuidString, title: title, speaker: "", accent: "", source: "", audioExt: url.pathExtension.lowercased(),
                        duration: duration, lines: lines, glossary: [:])
        return try save(ClipFile(clip: clip, audio: try Data(contentsOf: url), artwork: nil))
    }

    /// Imports `.shadowclip` files put in the app's folder (Files app, or a cable from the Mac), then removes that copy.
    func importDropped() async {
        let files = (try? FileManager.default.contentsOfDirectory(at: .documentsDirectory, includingPropertiesForKeys: nil)) ?? []
        for url in files where url.pathExtension.lowercased() == "shadowclip" {
            if await !importFiles([url]).isEmpty { try? FileManager.default.removeItem(at: url) }
        }
    }

    /// Adds the built-in examples to a new installation. If you delete them, they do not come back.
    func addExampleOnce() async {
        guard !UserDefaults.standard.bool(forKey: "exampleAdded") else { return }
        let urls = ["ExampleScene", "Example"].compactMap { Bundle.main.url(forResource: $0, withExtension: "shadowclip") }
        if await !importFiles(urls).isEmpty { UserDefaults.standard.set(true, forKey: "exampleAdded") }
    }
}
