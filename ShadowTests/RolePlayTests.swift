import XCTest
@testable import Shadow

/// Role-play: the engine, the file format, and the rules for turns.
final class RolePlayTests: PlayerTestCase {
    /// Four short turns in the example audio: a, b, a, b. A pause of 3 s is before the third turn.
    private func scene(_ edit: (inout Clip) -> Void = { _ in }) throws -> Clip {
        try add("Scene") { file in
            func line(_ who: String?, _ s: Double, _ e: Double) -> Line { Line(start: s, end: e, words: [word("w", s, e)], who: who) }
            file.clip.roles = [Role(id: "a", name: "Ann"), Role(id: "b", name: "Ben"), Role(id: "silent", name: "Sid")]
            file.clip.lines = [line("a", 0.3, 0.7), line("a", 0.75, 1.1), line("b", 1.15, 1.8), line("a", 5, 5.6), line("b", 5.7, 6.2)]
            edit(&file.clip)
        }
    }
    private func start(_ role: String, _ clip: Clip) { player.load(clip, from: library, autoplay: false); player.startRolePlay(as: role) }
    private var play: RolePlay? { player.rolePlay }

    // MARK: Structure

    func testTurnsAndCast() throws {
        let clip = try scene()
        XCTAssertEqual(clip.turns.map(\.lines), [0...1, 2...2, 3...3, 4...4])
        XCTAssertEqual(clip.cast.map(\.id), ["a", "b"], "A role without a line is not offered")
        XCTAssertTrue(clip.canRolePlay)
        XCTAssertEqual(clip.turnStart(clip.turns[0]), 0.15, accuracy: 0.001)
        XCTAssertEqual(clip.turnStart(clip.turns[1]), 1.1, accuracy: 0.001, "Never inside the line before it")
        XCTAssertFalse(try Self.exampleFile().clip.canRolePlay)
        XCTAssertEqual(makeClip([], duration: 1).turns, [])
        let overlap = try scene { $0.lines[2].start = 1.0 }
        XCTAssertEqual(overlap.turnStart(overlap.turns[1]), 1.0, "People can speak at the same time")
    }

    func testFileKeepsTheSceneAndOldFilesStillOpen() throws {
        var file = try Self.exampleFile()
        XCTAssertNil(file.clip.scene)
        file.clip.scene = SceneInfo(show: "Show", season: 1, episode: 2, title: "T")
        file.clip.roles = [Role(id: "a", name: "Ann", photo: Data([1, 2, 3]), feels: "f")]; file.clip.focus = [0.2, 0.7]
        file.clip.lines[0].who = "a"; file.clip.lines[0].tone = "dry"; file.clip.lines[0].means = "m"
        XCTAssertEqual(try ClipFile.decode(file.encoded()).clip, file.clip)
        XCTAssertEqual(file.clip.scene?.label, "Show · Season 1, Episode 2")
        XCTAssertEqual(SceneInfo(title: "T").label, ""); XCTAssertEqual(SceneInfo(show: "S").label, "S"); XCTAssertEqual(SceneInfo(episode: 3).label, "Episode 3")
    }

    func testMaskedWords() {
        XCTAssertEqual(word("gentleman.", 1, 2).masked, word("g________.", 1, 2))
        XCTAssertEqual(word("“don't", 0, 1).masked.t, "“d__'_"); XCTAssertEqual(word("I", 0, 1).masked.t, "I"); XCTAssertEqual(word("—", 0, 1).masked.t, "—")
    }

    func testBundledSceneIsComplete() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "ExampleScene", withExtension: "shadowclip"))
        let clip = try ClipFile.decode(Data(contentsOf: url)).clip
        XCTAssertEqual(clip.cast.map(\.name), ["Tom", "Emma"]); XCTAssertEqual(clip.turns.count, 8)
        XCTAssertTrue(clip.lines.allSatisfy { $0.who != nil && $0.tone != nil && $0.means != nil && $0.sounds != nil })
        XCTAssertTrue(clip.cast.allSatisfy { $0.photo.flatMap(UIImage.init(data:)) != nil }, "Each person has a face")
    }

    // MARK: Function

    func testAWholeSceneAloneSkipsTheLongPause() async throws {
        let clip = try scene(); player.myPace = 1
        start("b", clip)
        XCTAssertEqual(play?.phase, .theirs); XCTAssertEqual(player.activeLine, 0)
        let began = Date.now
        try await until("my turn") { play?.phase == .mine }
        XCTAssertEqual(play?.turn, 1)
        try await until("Ann again", 3) { play?.turn == 2 }
        XCTAssertGreaterThan(player.time, 4.7, "The pause of 3 s is skipped"); XCTAssertEqual(play?.phase, .theirs)
        try await until("the end") { play?.phase == .finished }
        XCTAssertLessThan(Date.now.timeIntervalSince(began), 6)
        XCTAssertFalse(player.isPlaying); XCTAssertEqual(play?.rounds, 1)
        player.toggle(); XCTAssertEqual(play?.turn, 0, "Play starts the scene again"); XCTAssertTrue(player.isPlaying)
    }

    func testWaitForMe() async throws {
        let clip = try scene(); player.waitForMe = true
        start("b", clip)
        try await until("the scene waits") { play?.phase == .waiting }
        XCTAssertFalse(player.isPlaying)
        try await pause(0.4); XCTAssertEqual(play?.phase, .waiting)
        player.receive(.toggle)   // a single AirPods press
        XCTAssertEqual(play?.turn, 2); XCTAssertTrue(player.isPlaying)
        try await until("the last line waits") { play?.phase == .waiting }
        player.receive(.play); XCTAssertEqual(play?.phase, .finished); XCTAssertFalse(player.isPlaying)
    }

    func testListenFirstPlaysMyLineTwice() async throws {
        let clip = try scene(); player.playStyle = .listenFirst
        start("a", clip)
        XCTAssertEqual(play?.phase, .listen); XCTAssertFalse(player.isSilent)
        try await until("my turn") { play?.phase == .mine }
        XCTAssertEqual(play?.turn, 0); XCTAssertLessThan(player.time, 0.6); XCTAssertTrue(player.isSilent)
        try await until("Ben") { play?.turn == 1 }
        XCTAssertFalse(player.isSilent)
    }

    func testVoiceAndPaceOfEachStyle() throws {
        let clip = try scene(); player.setSpeed(0.8); player.myPace = 2; player.voiceLevel = 0.5
        start("a", clip); player.play()
        XCTAssertTrue(player.isSilent); XCTAssertEqual(player.rate, 0.4, accuracy: 0.001)
        player.playStyle = .together
        XCTAssertEqual(play?.phase, .mine); XCTAssertFalse(player.isSilent); XCTAssertEqual(player.volume, 0.175, accuracy: 0.001); XCTAssertEqual(player.rate, 0.8, accuracy: 0.001)
        player.go(toTurn: 1)
        XCTAssertEqual(player.volume, 0.5, accuracy: 0.001); XCTAssertFalse(player.isSilent)
        player.playStyle = .alone; XCTAssertEqual(play?.phase, .theirs, "A new style does not restart the other person")
    }

    func testMovesByTurnAndAirPods() throws {
        let clip = try scene(); start("b", clip); player.pause()
        player.receive(.next); XCTAssertEqual(play?.turn, 1); XCTAssertEqual(play?.phase, .mine)
        player.skip(10); XCTAssertEqual(play?.turn, 2)
        player.receive(.previous); XCTAssertEqual(play?.turn, 1, "A turn that has just started goes to the one before")
        player.performInScene(.restart); player.performInScene(.previousTurn); XCTAssertEqual(play?.turn, 0); player.rewindTurn(); XCTAssertEqual(play?.turn, 0)
        player.go(toLine: 1); XCTAssertEqual(play?.turn, 0); XCTAssertEqual(player.time, 0.75, accuracy: 0.01)
        player.seek(to: 3); XCTAssertEqual(play?.turn, 1); player.seek(to: 5.8); XCTAssertEqual(play?.turn, 3)
        player.skipTurn(); XCTAssertEqual(play?.phase, .finished); player.skipTurn(); XCTAssertEqual(play?.rounds, 1)
        player.rewindTurn(); XCTAssertEqual(play?.turn, 3); XCTAssertEqual(play?.phase, .mine)
        player.go(toTurn: 9); player.go(toTurn: -1); XCTAssertEqual(play?.turn, 3)
        player.perform(.slower); XCTAssertEqual(player.speed, 0.9)
    }

    func testEveryRolePlayShortcut() throws {
        let store = UserDefaults.standard, keys = ["hideMyLines", "showNotes", "showSounds"], old = keys.map { store.object(forKey: $0) }
        defer { for (k, v) in zip(keys, old) { store.set(v, forKey: k) } }
        keys.forEach(store.removeObject)
        player.performInScene(.nextTurn); XCTAssertNil(play, "Without a scene nothing happens")
        let clip = try scene(); start("b", clip)
        player.performInScene(.nextTurn); XCTAssertEqual(play?.turn, 1)
        player.performInScene(.hear); XCTAssertEqual(play?.phase, .listen)
        player.performInScene(.restart); XCTAssertEqual(play?.turn, 0)
        player.performInScene(.otherPart); XCTAssertEqual(play?.mine, "a"); player.performInScene(.otherPart); XCTAssertEqual(play?.mine, "b", "It goes around")
        let wait = player.waitForMe; player.performInScene(.wait); XCTAssertNotEqual(player.waitForMe, wait)
        player.performInScene(.hideWords); XCTAssertTrue(store.bool(forKey: "hideMyLines")); player.performInScene(.hideWords); XCTAssertFalse(store.bool(forKey: "hideMyLines"))
        player.performInScene(.tone); XCTAssertEqual(store.object(forKey: "showNotes") as? Bool, false, "The notes are on at first")
        player.performInScene(.sounds); XCTAssertTrue(store.bool(forKey: "showSounds"))
        player.performInScene(.slower); XCTAssertEqual(player.speed, 0.9); player.performInScene(.faster); player.performInScene(.faster); XCTAssertEqual(player.speed, 1.1)
        player.performInScene(.normalSpeed); XCTAssertEqual(player.speed, 1)
    }

    /// The role-play and the player each have their own AirPods choices.
    func testPressesAreSeparate() throws {
        let clip = try scene(); player.doublePress = .faster; player.sceneDoublePress = .slower; player.sceneTriplePress = .normalSpeed
        start("b", clip); player.receive(.next); XCTAssertEqual(player.speed, 0.9); player.receive(.previous); XCTAssertEqual(player.speed, 1)
        player.endRolePlay(); player.receive(.next); XCTAssertEqual(player.speed, 1.1)
        XCTAssertEqual(UserDefaults.standard.string(forKey: "sceneDoublePress"), "slower")
        player.resetSettings(); XCTAssertEqual(player.sceneDoublePress, .nextTurn); XCTAssertEqual(player.sceneTriplePress, .previousTurn)
    }

    /// The information sheet pauses. The scene must not start behind it.
    func testAPauseStopsTheCountdown() async throws {
        let clip = try scene(); start("a", clip); XCTAssertEqual(play?.phase, .ready)
        player.pause(); try await pause(Player.readyTime + 0.4)
        XCTAssertFalse(player.isPlaying); XCTAssertEqual(play?.phase, .ready)
        player.toggle(); XCTAssertTrue(player.isPlaying); XCTAssertEqual(play?.phase, .mine)
    }

    func testAMomentToGetReady() async throws {
        let clip = try scene(); start("a", clip)
        XCTAssertEqual(play?.phase, .ready); XCTAssertFalse(player.isPlaying)
        try await until("the scene starts alone", 4) { player.isPlaying }; XCTAssertEqual(play?.phase, .mine)
        player.startScene(); player.toggle(); XCTAssertEqual(play?.phase, .mine, "A press starts at once"); XCTAssertTrue(player.isPlaying)
        player.startScene(); player.skipTurn(); player.pause()
        try await pause(Player.readyTime + 0.4); XCTAssertFalse(player.isPlaying, "An old countdown does not start the scene"); XCTAssertEqual(play?.turn, 1)
        player.startScene(); player.endRolePlay(); try await pause(Player.readyTime + 0.3); XCTAssertFalse(player.isPlaying)
        start("b", clip); XCTAssertEqual(play?.phase, .theirs, "No wait if the other person starts")
    }

    func testHearMyLineThenSayIt() async throws {
        let clip = try scene(); start("b", clip); player.go(toTurn: 1)
        player.hear(turn: 1); XCTAssertEqual(play?.phase, .listen); XCTAssertFalse(player.isSilent)
        try await until("my turn") { play?.phase == .mine }
        player.hear(turn: 0); XCTAssertEqual(play?.phase, .theirs); player.hear(turn: 7); XCTAssertEqual(play?.turn, 0)
    }

    func testRolePlayDoesNotMixWithOtherPractice() async throws {
        let clip = try scene(); player.yourTurn = 1; player.lineRepeats = 3
        player.load(clip, from: library, autoplay: false)
        player.practise(Chunk(from: clip.lines[0].words[0], to: clip.lines[1].words[0], in: clip))
        player.startRolePlay(as: "nobody"); XCTAssertNil(play)
        player.startRolePlay(as: "a")
        XCTAssertNil(player.chunk); player.toggleRepeat(); XCTAssertNil(player.repeatedLine)
        try await until("Ben") { play?.turn == 1 }; XCTAssertFalse(player.isYourTurn)
        player.endRolePlay()
        XCTAssertNil(play); XCTAssertFalse(player.isPlaying); XCTAssertFalse(player.isSilent)
        player.startRolePlay(as: "a"); player.load(clip, from: library, autoplay: false); XCTAssertNil(play, "A normal start of the clip ends the scene")
        player.startRolePlay(as: "b"); XCTAssertEqual(player.lastRole(in: clip)?.id, "b"); player.unload(); XCTAssertNil(play)
        player.startRolePlay(as: "a"); XCTAssertNil(play)
        let alone = try add("Alone"); player.load(alone, from: library, autoplay: false); player.startRolePlay(as: "a"); XCTAssertNil(play); XCTAssertNil(player.lastRole(in: alone))
    }

    func testSceneToTheLastMomentOfTheAudio() async throws {
        let clip = try scene { c in c.lines[4].start = c.duration - 0.5; c.lines[4].words[0].s = c.duration - 0.5; c.lines[4].end = c.duration; c.lines[4].words[0].e = c.duration }
        start("a", clip); player.go(toTurn: 3)
        try await until("the end") { play?.phase == .finished }
        XCTAssertEqual(play?.rounds, 1)
    }

    /// Any order of actions keeps the state valid.
    func testRandomActionsKeepAValidState() throws {
        let clip = try scene(); start("a", clip)
        var random = SystemRandomNumberGenerator()
        for step in 0..<400 {
            switch Int.random(in: 0..<11, using: &random) {
            case 0: player.toggle()
            case 1: player.skipTurn()
            case 2: player.rewindTurn()
            case 3: player.go(toTurn: .random(in: -1...5))
            case 4: player.hear(turn: .random(in: -1...5))
            case 5: player.playStyle = .allCases.randomElement()!
            case 6: player.waitForMe.toggle()
            case 7: player.seek(to: .random(in: -2...30))
            case 8: player.startRolePlay(as: ["a", "b"].randomElement()!)
            case 9: player.receive(.allCases.randomElement()!)
            default: player.endRolePlay(); player.startRolePlay(as: "b")
            }
            let p = try XCTUnwrap(play)
            XCTAssertTrue(p.turns.indices.contains(p.turn), "step \(step)")
            if [.mine, .listen].contains(p.phase) { XCTAssertTrue(p.isMine(p.turn), "step \(step)") }
            if p.phase == .theirs { XCTAssertFalse(p.isMine(p.turn), "step \(step)") }
            if [.ready, .waiting, .finished].contains(p.phase) { XCTAssertFalse(player.isPlaying, "step \(step)") }
            XCTAssertEqual(player.isSilent, p.phase == .mine && player.playStyle != .together, "step \(step)")
            if let line = player.activeLine { XCTAssertTrue(p.turns[p.turn].lines.contains(line), "step \(step)") }
        }
    }
}
