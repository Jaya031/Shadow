import AVFoundation
import MediaPlayer
import XCTest
@testable import Shadow

/// White-box tests: every branch and boundary in the logic files.
final class LogicStructureTests: XCTestCase {
    func testWordProgressBranches() {
        let w = word("a", 1, 2), zero = word("a", 1, 1)
        XCTAssertEqual([0.999, 1, 1.25, 2, 2.001].map { w.progress(at: $0) }, [0, 0, 0.25, 1, 1])
        XCTAssertEqual([0.999, 1].map { zero.progress(at: $0) }, [0, 1])
    }

    func testLineIndexBoundaries() {
        XCTAssertNil(makeClip([], duration: 1).lineIndex(at: 0))
        let c = makeClip([(1, 2), (2, 3), (5, 6)], duration: 7)
        XCTAssertNil(c.lineIndex(at: 0.999))
        XCTAssertEqual([1, 1.999, 2, 4.9, 5, 100].map { c.lineIndex(at: $0) }, [0, 0, 1, 1, 2, 2])
    }

    func testLoopEndBranches() {
        let c = makeClip([(0, 1), (1.1, 2), (4, 5.9)], duration: 6)
        XCTAssertEqual(c.loopEnd(of: 0), 1.1)            // stops at the next line
        XCTAssertEqual(c.loopEnd(of: 1), 2.25)           // full tail
        XCTAssertEqual(c.loopEnd(of: 2), 6)              // stops at the end of the audio
        XCTAssertEqual(makeClip([(0, 3), (2, 4)], duration: 9).loopEnd(of: 0), 3)   // overlapping lines
    }

    func testChunkRangeBranches() {
        let c = makeClip([(0, 1), (1, 2), (2, 3)], duration: 3)
        let w = c.lines.flatMap(\.words)
        XCTAssertEqual(Chunk(from: w[0], to: w[0], in: c).playRange(duration: 3).lowerBound, 0)
        XCTAssertEqual(Chunk(from: w[2], to: w[1], in: c).playRange(duration: 3).upperBound, 3)
        XCTAssertEqual(Chunk(from: w[1], to: w[1], in: c).playRange(duration: 3).lowerBound, 0.94, accuracy: 0.0001)
        XCTAssertEqual(Chunk(from: w[1], to: w[1], in: c).playRange(duration: 3).upperBound, 2.1, accuracy: 0.0001)
        let tiny = Chunk(from: word("x", 5, 5), to: word("x", 5, 5), in: c).playRange(duration: 3)
        XCTAssertGreaterThanOrEqual(tiny.upperBound - tiny.lowerBound, 0.0999)
        let chunk = Chunk(from: w[1], to: w[2], in: c)
        XCTAssertEqual(w.map(chunk.contains), [false, true, true])
    }

    func testTimeText() {
        XCTAssertEqual([-1, 0, 59.9, 60, 3600, .nan, .infinity].map(timeText), ["0:00", "0:00", "0:59", "1:00", "60:00", "0:00", "0:00"])
    }

    func testClamp() {
        XCTAssertEqual([-1, 0, 5, 9.95, 10, 99].map { Player.clamp($0, duration: 10) }, [0, 0, 5, 9.95, 9.95, 9.95])
        XCTAssertEqual(Player.clamp(1, duration: 0), 0)
    }

    func testClipLabels() {
        var c = makeClip([], duration: 1)
        XCTAssertEqual(c.subtitle, ""); XCTAssertFalse(c.hasSounds)
        c.speaker = "Ann"; XCTAssertEqual(c.subtitle, "Ann")
        c.accent = "rp"; XCTAssertTrue(c.subtitle.hasSuffix("RP · Ann"))
        c.speaker = ""; XCTAssertTrue(c.subtitle.hasSuffix("RP"))
    }

    func testEveryLabelAndErrorHasText() {
        XCTAssertEqual(Set(PressAction.allCases.map(\.label)).count, PressAction.allCases.count)
        XCTAssertEqual(Set(EndAction.allCases.map(\.label)).count, 3)
        XCTAssertEqual(LyricFont.allCases.map(\.label), ["Standard", "Rounded", "Serif"])
        for e in [ImportError.damaged("x"), .noAudio, .unreadable("y")] { XCTAssertFalse(e.localizedDescription.isEmpty) }
        for a in Accent.all { XCTAssertFalse(a.flag.isEmpty || a.about.isEmpty || a.listenFor.isEmpty || a.country.isEmpty, a.id) }
        XCTAssertEqual(clipCount(1), "1 clip"); XCTAssertEqual(clipCount(0), "0 clips")
    }

    // MARK: Damaged files. Each one must be refused, because the player would crash or hang on it.

    private func refuses(_ what: String, _ edit: (inout ClipFile) -> Void, line: UInt = #line) throws {
        var file = ClipFile(clip: makeClip([(0, 1), (1, 2)], duration: 3), audio: Data([1]), artwork: nil)
        XCTAssertNoThrow(try ClipFile.decode(file.encoded()))
        edit(&file)
        XCTAssertThrowsError(try ClipFile.decode(file.encoded()), what, line: line)
    }

    func testRefusesInvalidDuration() throws {
        for d in [0, -1, Double.nan, .infinity, 1e300] { try refuses("duration \(d)") { $0.clip.duration = d } }
    }
    func testRefusesInvalidTimes() throws {
        try refuses("NaN word") { $0.clip.lines[0].words[0].s = .nan }
        try refuses("infinite word") { $0.clip.lines[0].words[0].e = .infinity }
        try refuses("NaN line") { $0.clip.lines[1].start = .nan }
        try refuses("line ends before it starts") { $0.clip.lines[0].end = -1 }
        try refuses("line after the audio") { $0.clip.lines[1].start = 50; $0.clip.lines[1].end = 51 }
    }
    func testRefusesUnsortedLinesAndEmptyAudio() throws {
        try refuses("lines in the wrong order") { $0.clip.lines.reverse() }
        try refuses("no audio") { $0.audio = Data() }
    }

    // MARK: Subtitle parser

    private func parse(_ s: String, _ ext: String, _ d: Double = 100) -> [Line] { SubtitleParser.parse(s, ext: ext, duration: d) }

    func testLRCVariants() {
        XCTAssertEqual(parse("[00:01.00][00:05.00]Chorus", "LRC").map(\.start), [1, 5])
        XCTAssertEqual(parse("[00:05.00]B\n[00:01.00]A", "lrc").map(\.text), ["A", "B"])
        XCTAssertEqual(parse("[00:01:50]Colon", "lrc").first?.start, 1.5)
        XCTAssertEqual(parse("\u{FEFF}[00:01.00]BOM", "lrc").count, 1)
        XCTAssertTrue(parse("", "lrc").isEmpty)
        XCTAssertTrue(parse("no stamps here", "lrc").isEmpty)
        XCTAssertLessThan(parse("[00:01.00]Two words\n[00:50.00]End", "lrc")[0].end, 4)      // a long gap stays a gap
    }

    func testCueVariants() {
        XCTAssertEqual(parse("1\n00:00:01,000 --> 00:00:02,000\nA\n \n2\n00:00:03,000 --> 00:00:04,000\nB", "srt").map(\.text), ["A", "B"])
        XCTAssertEqual(parse("1\n00:00:01,000 --> 00:00:02,000\nA\n\n\n\n2\n00:00:03,000 --> 00:00:04,000\nB", "srt").count, 2)
        XCTAssertEqual(parse("WEBVTT\n\nNOTE hi\n\n00:01.000 --> 00:02.000\nTom &amp; Jo &lt;3", "vtt").first?.text, "Tom & Jo <3")
        XCTAssertEqual(parse("1\n00:00:01,000 --> 00:00:02,000\n{\\an8}Top", "srt").first?.text, "Top")
        XCTAssertTrue(parse("1\n00:00:02,000 --> 00:00:01,000\nBackwards", "srt").isEmpty)
        XCTAssertTrue(parse("1\n00:00:01,000 --> 00:00:02,000\n", "srt").isEmpty)
    }

    func testLinesAfterTheAudioAreLeftOut() {
        XCTAssertEqual(parse("[00:01.00]In\n[00:30.00]Out", "lrc", 10).map(\.text), ["In"])
        XCTAssertEqual(parse("1\n00:00:01,000 --> 00:00:02,000\nIn\n\n2\n00:00:30,000 --> 00:00:31,000\nOut", "srt", 10).map(\.text), ["In"])
    }

    func testSpreadKeepsOrderAndFillsTheTime() {
        let w = SubtitleParser.spread("a longerword b", from: 1, to: 3)
        XCTAssertEqual(w.first?.s, 1); XCTAssertEqual(w.last!.e, 3, accuracy: 1e-9)
        XCTAssertTrue(zip(w, w.dropFirst()).allSatisfy { $0.e == $1.s && $0.e > $0.s })
        XCTAssertGreaterThan(w[1].e - w[1].s, w[0].e - w[0].s)
        XCTAssertTrue(SubtitleParser.spread("  ", from: 0, to: 1).isEmpty)
    }

    // MARK: Word look-up

    func testLookupFormsOfAWord() {
        let g = Dictionary(uniqueKeysWithValues: ["run", "stop", "carry", "make", "box", "dog", "try"].map { ($0, Gloss(pos: "", meaning: $0, synonyms: [])) })
        for (form, base) in ["running": "run", "stopped": "stop", "carried": "carry", "carries": "carry", "making": "make", "boxes": "box",
                             "Dog’s": "dog", "dogs": "dog", "tried!": "try", "RUN": "run"] {
            XCTAssertEqual(WordLookup.find(form, in: g)?.meaning, base, form)
        }
        for other in ["", "...", "sing", "bed", "bus"] { XCTAssertNil(WordLookup.find(other, in: g), other) }
    }

    /// The same table is in tools/test_shadowclip.py. Both sides must give the same key.
    func testNormaliseMatchesThePythonTool() {
        for (raw, key) in ["“Don’t,”": "don't", "—": "", "CAFÉ": "café", "'tis": "tis", "rock’n’roll": "rock'n'roll", "_x_": "x", "3rd.": "3rd", "well-known": "well-known"] {
            XCTAssertEqual(WordLookup.normalise(raw), key, raw)
        }
    }

    func testSoundsText() {
        let s = soundsText("a **b**·c")
        XCTAssertEqual(String(s.characters), "a b·c")
        XCTAssertEqual(s.runs.filter { $0.inlinePresentationIntent == .stronglyEmphasized }.count, 1)
        XCTAssertEqual(String(soundsText("odd ** mark").characters), "odd ** mark")
    }

    func testPalette() {
        let c = makeClip([], duration: 1)
        XCTAssertEqual(Palette.colours(for: c, image: nil).count, 4)
        XCTAssertEqual(Palette.colours(for: c, image: nil), Palette.colours(for: c, image: nil))
        let red = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).image { UIColor.red.setFill(); $0.fill(CGRect(x: 0, y: 0, width: 8, height: 8)) }
        XCTAssertEqual(Palette.colours(for: c, image: red).count, 4)
        XCTAssertNotEqual(Palette.colours(for: c, image: red), Palette.colours(for: c, image: nil))
        XCTAssertEqual(Palette.colours(for: c, image: UIImage()), Palette.colours(for: c, image: nil))
    }
}

/// White-box tests of the library: import, files on disk, lists.
final class LibraryStructureTests: PlayerTestCase {
    private func write(_ name: String, _ data: Data) throws -> URL {
        let dir = library.root.appending(path: "in-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appending(path: name)
        try data.write(to: url)
        return url
    }

    func testImportProblemsAreReported() async throws {
        _ = await library.importFiles([try write("a.lrc", Data("[00:01.00]x".utf8))])
        XCTAssertTrue(library.message?.contains("no audio") == true); library.message = nil
        _ = await library.importFiles([try write("bad.shadowclip", Data("x".utf8))])
        XCTAssertTrue(library.message?.contains("bad.shadowclip") == true); library.message = nil
        _ = await library.importFiles([try write("bad.mp3", Data("x".utf8))])
        XCTAssertTrue(library.message?.contains("bad.mp3") == true); library.message = nil
        _ = await library.importFiles([try write("notes.txt", Data("x".utf8))])
        XCTAssertNotNil(library.message, "A file type that the app cannot use must give a message")
        XCTAssertTrue(library.clips.isEmpty)
    }

    func testClipWithUnplayableAudioIsRefused() async throws {
        var file = try Self.exampleFile()
        file.audio = Data(repeating: 7, count: 5000)
        let added = await library.importFiles([try write("noise.shadowclip", file.encoded())])
        XCTAssertTrue(added.isEmpty)
        XCTAssertNotNil(library.message)
    }

    func testOneBadFileDoesNotStopTheOthers() async throws {
        let good = try write("good.shadowclip", Self.exampleFile().encoded()), bad = try write("bad.shadowclip", Data())
        let added = await library.importFiles([bad, good])
        XCTAssertEqual(added.count, 1); XCTAssertNotNil(library.message)
    }

    func testLyricsPairing() async throws {
        let audio = try Self.exampleFile().audio
        let one = await library.importFiles([try write("a.m4a", audio), try write("other.srt", Data("1\n00:00:01,000 --> 00:00:02,000\nHi".utf8))])
        XCTAssertEqual(one.first?.lines.count, 1)     // one audio and one lyrics file belong together
        let two = await library.importFiles([try write("a.m4a", audio), try write("b.M4A", audio), try write("b.lrc", Data("[00:01.00]Hi".utf8))])
        XCTAssertEqual(two.map(\.lines.count), [0, 1])
    }

    func testLyricsEncodings() async throws {
        let audio = try Self.exampleFile().audio, text = "[00:01.00]Don’t café"
        for (name, e) in [("utf8", String.Encoding.utf8), ("utf16", .utf16), ("windows", .windowsCP1252)] {
            let added = await library.importFiles([try write("\(name).m4a", audio), try write("\(name).lrc", text.data(using: e)!)])
            XCTAssertEqual(added.first?.lines.first?.text, "Don’t café", name)
        }
    }

    func testExportNames() throws {
        for title in ["a/b:c", "", String(repeating: "🏴󠁧󠁢󠁳󠁣󠁴󠁿", count: 90), String(repeating: "x", count: 400), "..", "é\n?"] {
            let clip = try add(title) { $0.artwork = Data([1, 2]) }
            let url = try library.export(clip)
            let back = try ClipFile.decode(Data(contentsOf: url))
            XCTAssertEqual(back.clip, clip); XCTAssertEqual(back.artwork, Data([1, 2]))
            try FileManager.default.removeItem(at: url)
        }
    }

    func testExportWithoutAudioFails() throws {
        let clip = try add()
        try FileManager.default.removeItem(at: library.audioURL(clip))
        XCTAssertThrowsError(try library.export(clip))
    }

    func testUpdateKeepsAudioAndOrder() throws {
        let a = try add("A"); try add("B")
        var changed = a; changed.title = "A2"; changed.accent = "scouse"
        try library.update(changed)
        XCTAssertEqual(library.clips.map(\.title), ["B", "A2"])
        XCTAssertTrue(FileManager.default.fileExists(atPath: library.audioURL(a).path))
    }

    func testPlaylistEdits() throws {
        let a = try add("A"), b = try add("B")
        library.addPlaylist("  "); XCTAssertEqual(library.playlists[0].name, "New Playlist")
        let id = library.playlists[0].id
        library.add(a, to: library.playlists[0]); library.add(b, to: library.playlists[0])
        library.change(id) { $0.clipIDs.reverse() }
        XCTAssertEqual(library.clips(in: library.playlist(id)!), [b, a])
        library.change(UUID()) { $0.name = "wrong" }
        library.deletePlaylist(id); XCTAssertNil(library.playlist(id)); XCTAssertEqual(library.clips.count, 2)
    }

    func testSavedChunkCanBeRemoved() throws {
        let clip = try add(), w = clip.lines[0].words, c = Chunk(from: w[0], to: w[0], in: clip)
        library.toggleSaved(c, for: clip); XCTAssertTrue(library.isSaved(c, for: clip))
        library.toggleSaved(c, for: clip); XCTAssertFalse(library.isSaved(c, for: clip))
    }

    func testDamagedFilesOnDiskAreSkipped() throws {
        try add()
        let bad = library.root.appending(path: "bad"); try FileManager.default.createDirectory(at: bad, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: bad.appending(path: "clip.plist"))
        try Data("x".utf8).write(to: library.root.appending(path: "lists.json"))
        let again = Library(root: library.root)
        XCTAssertEqual(again.clips.count, 1); XCTAssertTrue(again.playlists.isEmpty)
    }

    func testDroppedFilesAreImportedAndRemoved() async throws {
        let docs = URL.documentsDirectory, good = docs.appending(path: "t-good.shadowclip"), bad = docs.appending(path: "t-bad.shadowclip")
        defer { [good, bad].forEach { try? FileManager.default.removeItem(at: $0) } }
        try Self.exampleFile().encoded().write(to: good); try Data("x".utf8).write(to: bad)
        await library.importDropped()
        XCTAssertEqual(library.clips.count, 1); XCTAssertNotNil(library.message)
        XCTAssertFalse(FileManager.default.fileExists(atPath: good.path)); XCTAssertTrue(FileManager.default.fileExists(atPath: bad.path))
    }

    func testExampleComesOnlyOnce() async throws {
        let d = UserDefaults.standard, before = d.object(forKey: "exampleAdded"); defer { d.set(before, forKey: "exampleAdded") }
        d.removeObject(forKey: "exampleAdded")
        await library.addExampleOnce(); XCTAssertEqual(library.clips.count, 2)
        library.clips.forEach(library.delete); await library.addExampleOnce(); XCTAssertTrue(library.clips.isEmpty)
    }

    func testAccentShelfOrder() throws {
        try add("1") { $0.clip.accent = "welsh" }; try add("2") { $0.clip.accent = "irish" }; try add("3") { $0.clip.accent = "irish" }; try add("4") { $0.clip.accent = "" }
        XCTAssertEqual(library.accents.map(\.accent.id), ["irish", "welsh"]); XCTAssertEqual(library.accents.map(\.count), [2, 1])
    }
}

/// White-box tests of the player: every branch that does not need real hardware.
final class PlayerStructureTests: PlayerTestCase {
    private func post(_ name: Notification.Name, _ info: [String: Any]) { NotificationCenter.default.post(name: name, object: nil, userInfo: info) }
    private func interruption(_ type: AVAudioSession.InterruptionType, resume: Bool = false) {
        post(AVAudioSession.interruptionNotification, [AVAudioSessionInterruptionTypeKey: type.rawValue,
                                                       AVAudioSessionInterruptionOptionKey: resume ? AVAudioSession.InterruptionOptions.shouldResume.rawValue : 0])
    }

    func testNothingHappensWithoutAClip() {
        player.play(); player.rewind(); player.seek(to: 3); player.toggleRepeat(); player.go(toLine: 0); player.skip(5)
        PressAction.allCases.forEach(player.perform)
        XCTAssertFalse(player.isPlaying); XCTAssertNil(player.repeatedLine); XCTAssertEqual(player.time, 0)
    }

    func testPhoneCallPausesAndResumes() async throws {
        player.load(try add(), from: library)
        interruption(.began); try await until("pause", 2) { !player.isPlaying }
        interruption(.ended, resume: true); try await until("resume", 2) { player.isPlaying }
        interruption(.began); try await until("pause", 2) { !player.isPlaying }
        interruption(.ended, resume: false); try await pause(0.2); XCTAssertFalse(player.isPlaying)
    }

    func testPhoneCallDoesNotStartAPausedClip() async throws {
        player.load(try add(), from: library, autoplay: false)
        interruption(.began); interruption(.ended, resume: true)
        try await pause(0.2); XCTAssertFalse(player.isPlaying)
    }

    func testAirPodsRemovedPauses() async throws {
        player.load(try add(), from: library)
        post(AVAudioSession.routeChangeNotification, [AVAudioSessionRouteChangeReasonKey: AVAudioSession.RouteChangeReason.newDeviceAvailable.rawValue])
        try await pause(0.1); XCTAssertTrue(player.isPlaying)
        post(AVAudioSession.routeChangeNotification, [AVAudioSessionRouteChangeReasonKey: AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue])
        try await until("pause", 2) { !player.isPlaying }
    }

    func testLockScreenCommandsFollowTheSettings() {
        let c = MPRemoteCommandCenter.shared()
        XCTAssertTrue(c.nextTrackCommand.isEnabled && c.previousTrackCommand.isEnabled && c.togglePlayPauseCommand.isEnabled)
        XCTAssertFalse(c.skipForwardCommand.isEnabled || c.skipBackwardCommand.isEnabled)
        player.skipButtonsOnLockScreen = true; player.remoteSkip = 10
        XCTAssertTrue(c.skipForwardCommand.isEnabled && c.skipBackwardCommand.isEnabled)
        XCTAssertEqual(c.skipForwardCommand.preferredIntervals, [10]); XCTAssertEqual(c.skipBackwardCommand.preferredIntervals, [10])
    }

    func testNowPlayingInformation() throws {
        let clip = try add("Title") { $0.artwork = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).pngData { _ in } }
        player.load(clip, from: library, autoplay: false)
        let info = try XCTUnwrap(MPNowPlayingInfoCenter.default().nowPlayingInfo)
        XCTAssertEqual(info[MPMediaItemPropertyTitle] as? String, "Title")
        XCTAssertEqual((info[MPNowPlayingInfoPropertyPlaybackRate] as? NSNumber)?.doubleValue, 0)
        XCTAssertNotNil((info[MPMediaItemPropertyArtwork] as? MPMediaItemArtwork)?.image(at: CGSize(width: 4, height: 4)))
        var new = clip; new.title = "New"; player.refresh(new)
        XCTAssertEqual(MPNowPlayingInfoCenter.default().nowPlayingInfo?[MPMediaItemPropertyTitle] as? String, "New")
        var other = clip; other.id = UUID().uuidString; other.title = "Other"; player.refresh(other)
        XCTAssertEqual(player.clip?.title, "New")
    }

    func testPositionIsRememberedAndRestored() throws {
        let a = try add("A"), b = try add("B")
        player.load(a, from: library, autoplay: false); player.seek(to: 7)
        player.load(b, from: library, autoplay: false); XCTAssertEqual(player.time, 0)
        player.load(a, from: library, autoplay: false); XCTAssertEqual(player.time, 7, accuracy: 0.01)
        player.pause(); player.unload(); player.restoreLast(from: library)
        XCTAssertEqual(player.clip, a); XCTAssertFalse(player.isPlaying)
        player.unload(); library.delete(a); player.restoreLast(from: library); XCTAssertNil(player.clip)
    }

    func testFromStartAlsoWorksForTheLoadedClip() throws {
        let a = try add()
        player.load(a, from: library, autoplay: false); player.seek(to: 7)
        player.load(a, from: library, autoplay: false, fromStart: true, queue: [a.id])
        XCTAssertEqual(player.time, 0, "Play on a playlist must start its first clip from the start")
    }

    func testRepeatStaysOnBeforeTheFirstLine() throws {
        let clip = try add { f in f.clip.lines.removeFirst() }          // speech starts later than 0 s
        player.load(clip, from: library, autoplay: false)
        player.seek(to: clip.lines[0].start + 0.1); player.toggleRepeat(); XCTAssertEqual(player.repeatedLine, 0)
        player.skip(-10)
        XCTAssertEqual(player.repeatedLine, 0, "A skip must not switch the repeat off")
    }

    func testRewindBranches() throws {
        let clip = try add { f in f.clip.lines.removeFirst() }
        player.load(clip, from: library, autoplay: false)
        player.rewind(); XCTAssertEqual(player.time, 0); XCTAssertTrue(player.isPlaying)
        player.pause(); player.seek(to: clip.lines[3].start + 0.4); player.rewind()
        XCTAssertEqual(player.time, clip.lines[3].start, accuracy: 0.001)
    }

    func testChunkAndRepeatReplaceEachOther() throws {
        let clip = try add(), w = clip.lines[4].words
        player.load(clip, from: library, autoplay: false)
        player.toggleRepeat(); player.practise(Chunk(from: w[0], to: w[1], in: clip))
        XCTAssertNil(player.repeatedLine); XCTAssertNotNil(player.chunk)
        XCTAssertEqual(player.activeLine, 4, "The lead-in must not show the previous line")
        player.toggleRepeat(); XCTAssertNil(player.chunk); XCTAssertEqual(player.repeatedLine, 4)
        player.toggleRepeat(); XCTAssertNil(player.repeatedLine)
    }

    func testAudioOnlyClip() throws {
        player.load(try add { $0.clip.lines = [] }, from: library, autoplay: false)
        player.toggleRepeat(); XCTAssertNil(player.repeatedLine)
        player.perform(.nextLine); XCTAssertEqual(player.time, 0); XCTAssertNil(player.activeLine)
    }

    func testChunkAtTheVeryEndRepeats() async throws {
        let clip = try add { f in f.clip.lines[11].words[3].e = f.clip.duration; f.clip.lines[11].end = f.clip.duration }
        player.load(clip, from: library, autoplay: false)
        let w = clip.lines[11].words
        player.practise(Chunk(from: w[3], to: w[3], in: clip))
        try await until("two repeats at the end of the audio") { player.chunkPlays >= 2 }
    }

    func testSettingsAreSaved() {
        player.setSpeed(0.75); player.remoteSkip = 10; player.voiceLevel = 0.3; player.doublePress = .restart; player.endAction = .nextClip; player.lineRepeats = 3
        let d = UserDefaults.standard
        XCTAssertEqual(d.double(forKey: "speed"), 0.75); XCTAssertEqual(d.double(forKey: "remoteSkip"), 10); XCTAssertEqual(d.double(forKey: "voiceLevel"), 0.3)
        XCTAssertEqual(d.string(forKey: "doublePress"), "restart"); XCTAssertEqual(d.string(forKey: "endAction"), "nextClip"); XCTAssertEqual(d.integer(forKey: "lineRepeats"), 3)
    }

    func testSiriIntents() async throws {
        player.load(try add(), from: library, autoplay: false)
        _ = try await SlowerIntent().perform(); XCTAssertEqual(player.speed, 0.9)
        _ = try await FasterIntent().perform(); _ = try await FasterIntent().perform(); XCTAssertEqual(player.speed, 1.1)
        _ = try await NormalSpeedIntent().perform(); XCTAssertEqual(player.speed, 1)
        _ = try await RepeatLineIntent().perform(); XCTAssertNotNil(player.repeatedLine)
        _ = try await NextLineIntent().perform(); XCTAssertEqual(player.activeLine, 1)
        _ = try await StartAgainIntent().perform(); XCTAssertEqual(player.time, 0, accuracy: 0.6)
        _ = try await PreviousLineIntent().perform()
        XCTAssertEqual(ShadowShortcuts.appShortcuts.count, 7)
    }
}
