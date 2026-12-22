import XCTest
@testable import Shadow

final class ShadowTests: XCTestCase {
    private var example: ClipFile {
        get throws {
            let url = try XCTUnwrap(Bundle.main.url(forResource: "Example", withExtension: "shadowclip"))
            return try ClipFile.decode(Data(contentsOf: url))
        }
    }

    func testPythonFileDecodesAndRoundTrips() throws {
        let file = try example
        XCTAssertEqual(file.clip.lines.count, 12)
        XCTAssertGreaterThan(file.audio.count, 10_000)
        let again = try ClipFile.decode(file.encoded())
        XCTAssertEqual(again.clip, file.clip)
        XCTAssertEqual(again.audio, file.audio)
    }

    func testDamagedOrHostileFilesAreRefused() throws {
        XCTAssertThrowsError(try ClipFile.decode(Data("nonsense".utf8)))
        var file = try example
        file.clip.id = "../../escape"
        XCTAssertThrowsError(try ClipFile.decode(file.encoded()))
        file = try example
        file.clip.audioExt = "m4a/../../x"
        XCTAssertThrowsError(try ClipFile.decode(file.encoded()))
    }

    func testEveryExampleWordHasAMeaning() throws {
        let clip = try example.clip
        for word in clip.lines.flatMap(\.words) { XCTAssertNotNil(WordLookup.find(word.t, in: clip.glossary), word.t) }
    }

    func testActiveLine() throws {
        let clip = try example.clip
        XCTAssertNil(clip.lineIndex(at: -1))
        for (i, line) in clip.lines.enumerated() { XCTAssertEqual(clip.lineIndex(at: line.start + 0.001), i) }
        XCTAssertEqual(clip.lineIndex(at: 999), clip.lines.count - 1)
        for i in clip.lines.indices.dropLast() { XCTAssertLessThanOrEqual(clip.loopEnd(of: i), clip.lines[i + 1].start + 0.0001) }
    }

    func testWordProgress() {
        let w = Word(t: "a", s: 1, e: 2)
        XCTAssertEqual([0.5, 1.5, 3].map { w.progress(at: $0) }, [0, 0.5, 1])
    }

    func testLookupForms() {
        let g = ["walk": Gloss(pos: "verb", meaning: "m", synonyms: [])]
        XCTAssertEqual(WordLookup.normalise("“Don’t,”"), "don't")
        XCTAssertNotNil(WordLookup.find("Walked,", in: g))
        XCTAssertNil(WordLookup.find("—", in: g))
        XCTAssertEqual(WordLookup.googleURL("café & co,")?.absoluteString, "https://www.google.com/search?q=caf%C3%A9%20%26%20co%20meaning")
    }

    func testLRC() {
        let lines = SubtitleParser.parse("[ti:x]\r\n[00:01.50]Hello there\r\n[00:03.00]<00:03.00>Second <00:03.50>line\r\n[00:05.00]\r\n", ext: "lrc", duration: 9)
        XCTAssertEqual(lines.map(\.text), ["Hello there", "Second line"])
        XCTAssertEqual(lines[0].start, 1.5)
        XCTAssertEqual(lines[0].end, 3.0, accuracy: 0.001)
        XCTAssertLessThanOrEqual(lines[1].end, 5.0)
    }

    func testSRTandVTT() {
        let srt = SubtitleParser.parse("1\n00:00:01,000 --> 00:00:02,500\n<i>Good</i>\nmorning\n\n2\n01:00:03,000 --> 01:00:04,000\nBye", ext: "srt", duration: 0)
        XCTAssertEqual(srt.map(\.text), ["Good morning", "Bye"])
        XCTAssertEqual(srt[1].start, 3603)
        let vtt = SubtitleParser.parse("WEBVTT\n\n00:01.000 --> 00:02.000 align:start\nHi", ext: "vtt", duration: 0)
        XCTAssertEqual(vtt.first?.start, 1)
    }

    @MainActor func testLibraryImportExportAndReplace() async throws {
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let library = Library(root: root)
        var file = try example
        let clip = try library.save(file)
        let exported = try library.export(clip)
        library.delete(clip)
        XCTAssertTrue(library.clips.isEmpty)
        let added = await library.importFiles([exported])
        XCTAssertEqual(added, [clip])
        file.clip.title = "Corrected"
        try library.save(file)
        XCTAssertEqual(library.clips.map(\.title), ["Corrected"])

        // Audio with a lyrics file of the same name.
        let audio = URL.temporaryDirectory.appending(path: "talk.m4a"), lrc = URL.temporaryDirectory.appending(path: "talk.lrc")
        try file.audio.write(to: audio)
        try "[00:01.00]Hello".write(to: lrc, atomically: true, encoding: .utf8)
        let pair = await library.importFiles([lrc, audio])
        XCTAssertEqual(pair.first?.title, "talk")
        XCTAssertEqual(pair.first?.lines.count, 1)
        XCTAssertNil(library.message)
    }

    /// Tests share the app's saved settings, so every test starts from the same ones.
    override func setUp() async throws {
        await MainActor.run {
            Player.shared.resetSettings()
            Player.shared.setSpeed(1)
        }
    }

    @MainActor func testSkipsAddUpAndStayInside() throws {
        let library = Library(root: URL.temporaryDirectory.appending(path: UUID().uuidString))
        defer { try? FileManager.default.removeItem(at: library.root) }
        var file = try example
        file.clip.id = UUID().uuidString
        let clip = try library.save(file)
        let player = Player.shared
        player.load(clip, from: library, autoplay: false)
        defer { player.unload() }
        player.seek(to: 0)
        player.skip(5); player.skip(5)
        XCTAssertEqual(player.time, 10, accuracy: 0.01)
        player.skip(-5)
        XCTAssertEqual(player.time, 5, accuracy: 0.01)
        player.skip(-50)
        XCTAssertEqual(player.time, 0)
        player.skip(500)
        XCTAssertLessThan(player.time, clip.duration)
        // The AirPods skip length can be 5 or 10 seconds.
        let length = player.remoteSkip
        player.seek(to: 0)
        player.remoteSkip = 10
        player.perform(.forward)
        XCTAssertEqual(player.time, 10, accuracy: 0.01)
        player.remoteSkip = 5
        player.perform(.back)
        XCTAssertEqual(player.time, 5, accuracy: 0.01)
        player.remoteSkip = length
        player.go(toLine: 3)
        XCTAssertEqual(player.activeLine, 3)
        player.toggleRepeat()
        XCTAssertEqual(player.repeatedLine, 3)
        player.skip(5)
        XCTAssertEqual(player.repeatedLine, player.activeLine)
        let before = player.speed
        player.setSpeed(9); XCTAssertEqual(player.speed, 2)
        player.setSpeed(0.1); XCTAssertEqual(player.speed, 0.4)
        player.setSpeed(before)
    }

    /// Plays real audio with one line on repeat and checks that it jumps back.
    @MainActor func testRepeatLinePlaysAgain() async throws {
        let library = Library(root: URL.temporaryDirectory.appending(path: UUID().uuidString))
        defer { try? FileManager.default.removeItem(at: library.root) }
        var file = try example
        file.clip.id = UUID().uuidString
        let clip = try library.save(file)
        let player = Player.shared
        player.load(clip, from: library, autoplay: false)
        defer { player.unload() }
        player.go(toLine: 2)
        player.toggleRepeat()
        let jumps = player.seekCount
        player.play()
        let deadline = Date.now.addingTimeInterval(12)
        while player.seekCount < jumps + 2, .now < deadline { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertGreaterThanOrEqual(player.seekCount, jumps + 2, "The line did not repeat twice")
        XCTAssertEqual(player.activeLine, 2)
    }

    /// Plays real audio: each line is heard, then plays silently for the learner, then the next line starts.
    @MainActor func testYourTurnThenNextLine() async throws {
        let library = Library(root: URL.temporaryDirectory.appending(path: UUID().uuidString))
        defer { try? FileManager.default.removeItem(at: library.root) }
        var file = try example
        file.clip.id = UUID().uuidString
        let clip = try library.save(file)
        let player = Player.shared
        let speed = player.speed
        player.load(clip, from: library, autoplay: false)
        defer { player.unload(); player.yourTurn = 0; player.setSpeed(speed) }
        player.setSpeed(1.5)
        player.yourTurn = 1
        player.go(toLine: 10)   // the last two lines, so the end of the clip is tested too
        player.play()
        var seen: [String] = []
        let deadline = Date.now.addingTimeInterval(14)
        while player.isPlaying, .now < deadline {
            let state = "\(player.activeLine ?? -1)\(player.isYourTurn ? "you" : "voice")"
            if seen.last != state { seen.append(state) }
            try await Task.sleep(for: .milliseconds(15))
        }
        XCTAssertFalse(player.isPlaying, "Playback did not stop at the end")
        // The sound returns for a moment in the pause between two lines, so compare first appearances only.
        var order: [String] = []
        for state in seen where !order.contains(state) { order.append(state) }
        XCTAssertEqual(order, ["10voice", "10you", "11voice", "11you"])
    }

    func testAccents() throws {
        XCTAssertEqual(Accent.all.count, 34)
        XCTAssertEqual(Accent.find("glasgow")?.flag, "\u{1F3F4}\u{E0067}\u{E0062}\u{E0073}\u{E0063}\u{E0074}\u{E007F}")
        XCTAssertEqual(Accent.find("Glaswegian")?.place, "Scotland · Glasgow")
        XCTAssertEqual(Accent.find("general-american")?.flag, "🇺🇸")
        XCTAssertEqual(Accent.find("Martian")?.name, "Martian")
        XCTAssertNil(Accent.find(" "))
        XCTAssertEqual(try example.clip.accentInfo?.name, "British")
    }

    func testSoundsLike() throws {
        let clip = try example.clip
        XCTAssertTrue(clip.lines.allSatisfy { $0.sounds != nil })
        XCTAssertEqual(String(soundsText("**luhn**·duhn").characters), "luhn·duhn")
        XCTAssertEqual(WordLookup.find("knackered.", in: clip.glossary)?.sounds, "**na**·kuhd")
    }

    /// A clip made before accents, chunks and "sounds like" must still open.
    func testOldClipStillOpens() throws {
        let old: [String: Any] = ["clip": ["version": 1, "id": UUID().uuidString, "title": "Old", "speaker": "", "accent": "British", "source": "",
                                           "audioExt": "m4a", "duration": 2.0, "glossary": [:],
                                           "lines": [["start": 0.0, "end": 1.0, "words": [["t": "Hi", "s": 0.0, "e": 1.0]]]]], "audio": Data([1])]
        let data = try PropertyListSerialization.data(fromPropertyList: old, format: .binary, options: 0)
        XCTAssertEqual(try ClipFile.decode(data).clip.accentInfo?.flag, "🇬🇧")
    }

    @MainActor func testPlaylistsHistoryAndChunksAreSaved() throws {
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let library = Library(root: root)
        var a = try example, b = a
        a.clip.id = UUID().uuidString; b.clip.id = UUID().uuidString; b.clip.accent = "scouse"
        try library.save(a); try library.save(b)
        library.addPlaylist("  Morning ", with: a.clip)
        let list = try XCTUnwrap(library.playlists.first)
        library.add(b.clip, to: list); library.add(b.clip, to: list)
        library.markPlayed(a.clip.id); library.markPlayed(b.clip.id)
        let words = a.clip.lines[2].words
        let chunk = Chunk(from: words[3], to: words[1], in: a.clip)   // last word tapped first
        XCTAssertEqual(chunk.text, "was absolutely knackered.")
        library.toggleSaved(chunk, for: a.clip)

        let again = Library(root: root)
        XCTAssertEqual(again.playlists.first?.name, "Morning")
        XCTAssertEqual(again.playlists.first?.clipIDs, [a.clip.id, b.clip.id])
        XCTAssertEqual(again.recentlyPlayed.map(\.id), [b.clip.id, a.clip.id])
        XCTAssertEqual(Set(again.accents.map(\.accent.id)), ["british", "scouse"])
        XCTAssertTrue(again.isSaved(chunk, for: a.clip))
        again.delete(a.clip)
        XCTAssertEqual(again.playlists.first?.clipIDs, [b.clip.id])
        XCTAssertTrue(again.chunks.isEmpty)
    }

    /// Plays real audio: the chunk repeats, jumps stay inside it, and playback continues after it is closed.
    @MainActor func testChunkRepeatsUntilClosed() async throws {
        let library = Library(root: URL.temporaryDirectory.appending(path: UUID().uuidString))
        defer { try? FileManager.default.removeItem(at: library.root) }
        var file = try example
        file.clip.id = UUID().uuidString
        let clip = try library.save(file)
        let player = Player.shared
        player.load(clip, from: library, autoplay: false)
        defer { player.unload() }
        let chunk = Chunk(from: clip.lines[2].words[2], to: clip.lines[2].words[3], in: clip)
        let range = chunk.playRange(duration: clip.duration)
        player.practise(chunk)
        XCTAssertTrue(player.isPlaying)
        player.skip(10)
        XCTAssertTrue(range.contains(player.time))
        player.skip(-10)
        XCTAssertEqual(player.time, range.lowerBound, accuracy: 0.001)
        let deadline = Date.now.addingTimeInterval(8)
        while player.chunkPlays < 2, .now < deadline {
            XCTAssertTrue((range.lowerBound - 0.05...range.upperBound + 0.1).contains(player.time), "\(player.time)")
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertGreaterThanOrEqual(player.chunkPlays, 2)
        player.closeChunk()
        try await Task.sleep(for: .seconds(2))
        XCTAssertGreaterThan(player.time, range.upperBound)
    }

    /// With "Your turn" on, the chunk plays aloud, then silently, and only then counts as one time.
    @MainActor func testChunkWithYourTurn() async throws {
        let library = Library(root: URL.temporaryDirectory.appending(path: UUID().uuidString))
        defer { try? FileManager.default.removeItem(at: library.root) }
        var file = try example
        file.clip.id = UUID().uuidString
        let clip = try library.save(file)
        let player = Player.shared
        player.yourTurn = 1
        player.load(clip, from: library, autoplay: false)
        defer { player.unload(); player.yourTurn = 0 }
        player.practise(Chunk(from: clip.lines[2].words[2], to: clip.lines[2].words[3], in: clip))
        var sawTurnBeforeCount = false
        let deadline = Date.now.addingTimeInterval(8)
        while player.chunkPlays < 1, .now < deadline {
            if player.isYourTurn { sawTurnBeforeCount = true }
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertTrue(sawTurnBeforeCount)
        XCTAssertEqual(player.chunkPlays, 1)
        XCTAssertFalse(player.isYourTurn)
    }

    @MainActor func testPlaylistContinuesToTheNextClip() async throws {
        let library = Library(root: URL.temporaryDirectory.appending(path: UUID().uuidString))
        defer { try? FileManager.default.removeItem(at: library.root) }
        var a = try example, b = a
        a.clip.id = UUID().uuidString; b.clip.id = UUID().uuidString
        try library.save(a); try library.save(b)
        let player = Player.shared
        player.load(b.clip, from: library, autoplay: false, queue: [b.clip.id, a.clip.id])
        defer { player.unload() }
        player.seek(to: b.clip.duration - 0.6)
        player.play()
        let deadline = Date.now.addingTimeInterval(6)
        while player.clip?.id != a.clip.id, .now < deadline { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertEqual(player.clip?.id, a.clip.id)
        XCTAssertTrue(player.isPlaying)
        XCTAssertLessThan(player.time, 1)
    }
}
