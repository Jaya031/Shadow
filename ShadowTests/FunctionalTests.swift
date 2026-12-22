import XCTest
@testable import Shadow

/// Black-box tests: one group for each requirement. The names start with the requirement number in docs/TEST-REPORT.md.
final class FunctionalTests: PlayerTestCase {
    // R1 Skip 5 s and 10 s. Boundary values at both ends of the clip.
    func testR1_SkipBoundaries() throws {
        let clip = try add(); player.load(clip, from: library, autoplay: false)
        for step in [5.0, 10] {
            for (from, by, to) in [(0, -step, 0), (step - 1, -step, 0), (step, -step, 0), (step + 0.5, -step, 0.5), (0, step, step),
                                   (clip.duration - 1, step, clip.duration - 0.05)] {
                player.seek(to: from); player.skip(by)
                XCTAssertEqual(player.time, to, accuracy: 0.01, "from \(from) by \(by)")
            }
        }
    }

    // R2 AirPods: decision table of skip length and command.
    func testR2_AirPodsDecisionTable() throws {
        player.load(try add(), from: library, autoplay: false)
        for (length, command, to) in [(5.0, Player.Remote.next, 13.0), (5, .previous, 3), (10, .next, 18), (10, .previous, 0),
                                      (5, .skipForward, 13), (5, .skipBack, 3), (10, .skipForward, 18), (10, .skipBack, 0)] {
            player.remoteSkip = length; player.seek(to: 8); player.receive(command)
            XCTAssertEqual(player.time, min(to, player.duration - 0.05), accuracy: 0.01, "\(length) \(command)")
            XCTAssertTrue(player.lastRemoteCommand.hasPrefix(command.rawValue))
        }
    }

    func testR2_SinglePressPlaysAndPauses() throws {
        player.load(try add(), from: library, autoplay: false)
        player.receive(.toggle); XCTAssertTrue(player.isPlaying)
        player.receive(.toggle); XCTAssertFalse(player.isPlaying)
        player.receive(.play); player.receive(.play); XCTAssertTrue(player.isPlaying)
        player.receive(.pause); player.receive(.pause); XCTAssertFalse(player.isPlaying)
    }

    func testR2_EveryRemappedPress() throws {
        let clip = try add(); player.load(clip, from: library, autoplay: false)
        func press(_ a: PressAction, at line: Int = 5) { player.doublePress = a; player.go(toLine: line); player.receive(.next) }
        press(.nextLine); XCTAssertEqual(player.activeLine, 6)
        press(.previousLine); XCTAssertEqual(player.activeLine, 4)
        press(.previousLine, at: 0); XCTAssertEqual(player.activeLine, 0)
        press(.nextLine, at: 11); XCTAssertEqual(player.activeLine, 11)
        press(.repeatLine); XCTAssertEqual(player.repeatedLine, 5)
        press(.repeatLine); XCTAssertNil(player.repeatedLine)
        press(.slower); XCTAssertEqual(player.speed, 0.9)
        press(.faster); XCTAssertEqual(player.speed, 1)
        press(.restart); XCTAssertEqual(player.time, clip.lines[5].start, accuracy: 0.001)
    }

    // R3 Lyrics follow the audio.
    func testR3_LyricsFollowTheAudio() async throws {
        let clip = try add(); player.load(clip, from: library, autoplay: false)
        player.setSpeed(2); player.go(toLine: 1); player.play()
        for i in 2...4 {
            try await until("line \(i)") { player.activeLine == i }
            XCTAssertEqual(player.time, clip.lines[i].start, accuracy: 0.25)
        }
    }

    // R4 Speed: real elapsed time must match the setting.
    func testR4_SpeedIsReal() async throws {
        player.load(try add(), from: library, autoplay: false)
        for speed in [0.5, 1, 2.0] {
            player.setSpeed(speed); player.seek(to: 2); player.play()
            try await until("start") { player.time > 2.1 }
            let t0 = player.time, w0 = Date.now
            try await pause(1.5)
            XCTAssertEqual((player.time - t0) / Date.now.timeIntervalSince(w0), speed, accuracy: speed * 0.08, "speed \(speed)")
            player.pause()
        }
    }
    func testR4_SpeedLimits() {
        for (set, get) in [(0.39, 0.4), (0.4, 0.4), (0.41, 0.41), (1.99, 1.99), (2, 2), (2.01, 2), (-3, 0.4)] { player.setSpeed(set); XCTAssertEqual(player.speed, get) }
    }

    // R7 "Sounds like" survives export and import.
    func testR7_SoundsAndMeaningsSurviveExport() async throws {
        let clip = try add("Trip"); let url = try library.export(clip); library.delete(clip)
        let back = await library.importFiles([url]).first
        XCTAssertEqual(back?.lines.map(\.sounds), clip.lines.map(\.sounds)); XCTAssertEqual(back?.glossary, clip.glossary)
    }

    // R8 Voice level: 0 is silent but the clip continues.
    func testR8_VoiceLevelDoesNotStopTheClip() async throws {
        player.voiceLevel = 0; player.load(try add(), from: library); player.seek(to: 1)
        try await until("time moves with no voice") { player.time > 1.5 }
    }

    // R9 Chunk: state machine closed > repeating > paused > repeating > closed.
    func testR9_ChunkStates() async throws {
        let clip = try add(), w = clip.lines[5].words
        player.setSpeed(2); player.load(clip, from: library, autoplay: false)
        let chunk = Chunk(from: w[0], to: w[2], in: clip), range = chunk.playRange(duration: clip.duration)
        player.practise(chunk); XCTAssertTrue(player.isPlaying); XCTAssertEqual(player.chunkPlays, 0)
        try await until("first repeat") { player.chunkPlays == 1 }
        player.pause(); let t = player.time; try await pause(0.4); XCTAssertEqual(player.time, t, accuracy: 0.05)
        for command in Player.Remote.allCases where command != .play && command != .toggle && command != .pause {
            player.receive(command); XCTAssertTrue(range.contains(player.time), "\(command)")
        }
        player.rewind(); XCTAssertEqual(player.time, range.lowerBound, accuracy: 0.001); XCTAssertTrue(player.isPlaying)
        try await until("second repeat") { player.chunkPlays == 2 }
        player.closeChunk(); try await until("leaves the chunk") { player.time > range.upperBound + 0.3 }
    }

    // R10 "Hear each line" and "When a clip ends".
    func testR10_HearEachLineTwice() async throws {
        let clip = try add(); player.setSpeed(2); player.lineRepeats = 2; player.load(clip, from: library, autoplay: false)
        player.go(toLine: 3); player.play()
        var starts = 0, last = player.time
        let deadline = Date.now.addingTimeInterval(8)
        while player.activeLine != 4, .now < deadline {
            if player.time < last - 0.3 { starts += 1 }
            last = player.time; try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(starts, 1); XCTAssertEqual(player.activeLine, 4)
    }

    /// Decision table: what happens at the end of a clip.
    func testR10_EndOfClipDecisionTable() async throws {
        let first = try add("Old"), second = try add("New")       // the library shows the newest first
        player.setSpeed(2)
        func finish(_ clip: Clip, _ action: EndAction, _ queue: [String] = []) async throws {
            player.unload(); player.endAction = action
            player.load(clip, from: library, autoplay: false, fromStart: true, queue: queue); player.seek(to: clip.duration - 0.5); player.play()
        }
        try await finish(second, .stop); try await until("stop") { !player.isPlaying }; XCTAssertEqual(player.clip, second)
        try await finish(second, .repeatClip); try await until("repeat") { player.time < 2 }; XCTAssertEqual(player.clip, second); XCTAssertTrue(player.isPlaying)
        try await finish(second, .nextClip); try await until("next") { player.clip == first }; XCTAssertTrue(player.isPlaying)
        try await finish(first, .nextClip); try await until("no next clip") { !player.isPlaying }; XCTAssertEqual(player.clip, first)
        for action in EndAction.allCases {       // Settings says: a playlist always continues to its next clip
            try await finish(first, action, [first.id, second.id]); try await until("playlist with \(action)") { player.clip == second }
        }
        try await finish(second, .stop, [first.id, second.id]); try await until("end of playlist") { !player.isPlaying }
    }

    func testR10_PlayAfterTheEndStartsAgain() async throws {
        let clip = try add(); player.load(clip, from: library, autoplay: false); player.seek(to: clip.duration - 0.3); player.play()
        try await until("end") { !player.isPlaying }
        player.play(); XCTAssertLessThan(player.time, 0.5)
    }

    func testR6_DeletedClipIsLeftOutOfARunningPlaylist() async throws {
        let a = try add("A"), b = try add("B"), c = try add("C")
        player.setSpeed(2); player.load(a, from: library, autoplay: false, queue: [a.id, b.id, c.id]); library.delete(b)
        player.seek(to: a.duration - 0.4); player.play(); try await until("C") { player.clip == c }
    }
}
