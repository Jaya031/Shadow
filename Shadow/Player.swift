import AVFoundation
import MediaPlayer
import Observation
import UIKit

/// What an AirPods press can do.
enum PressAction: String, CaseIterable, Identifiable {
    case forward, back, restart, nextLine, previousLine, repeatLine, clipStart, sounds, slower, faster, normalSpeed
    var id: String { rawValue }
    var label: String {
        switch self {
        case .forward: "Skip forward"
        case .back: "Skip back"
        case .restart: "Rewind the chunk or line"
        case .nextLine: "Next line"
        case .previousLine: "Previous line"
        case .repeatLine: "Repeat line on or off"
        case .clipStart: "Start the clip again"
        case .sounds: "Pronunciation on or off"
        case .slower: "Slower"
        case .faster: "Faster"
        case .normalSpeed: "Normal speed"
        }
    }
}

/// What an AirPods press does in a role-play. It has its own settings, because a scene moves turn by turn.
enum SceneAction: String, CaseIterable, Identifiable {
    case nextTurn, previousTurn, hear, restart, otherPart, hideWords, wait, tone, sounds, slower, faster, normalSpeed
    var id: String { rawValue }
    var label: String {
        switch self {
        case .nextTurn: "Next turn"
        case .previousTurn: "Back one turn"
        case .hear: "Hear this line"
        case .restart: "Start the scene again"
        case .otherPart: "Play the other person"
        case .hideWords: "Hide my words on or off"
        case .wait: "Wait for me on or off"
        case .tone: "Tone and meaning on or off"
        case .sounds: "Pronunciation on or off"
        case .slower: "Slower"
        case .faster: "Faster"
        case .normalSpeed: "Normal speed"
        }
    }
}

enum EndAction: String, CaseIterable, Identifiable {
    case stop, repeatClip, nextClip
    var id: String { rawValue }
    var label: String {
        switch self {
        case .stop: "Stop"
        case .repeatClip: "Repeat this clip"
        case .nextClip: "Play the next clip"
        }
    }
}

/// How the learner's own lines are played in a role-play.
enum PlayStyle: String, CaseIterable, Identifiable {
    case listenFirst, together, alone
    var id: String { rawValue }
    var label: String {
        switch self {
        case .listenFirst: "Listen first"
        case .together: "Together"
        case .alone: "On my own"
        }
    }
    var detail: String {
        switch self {
        case .listenFirst: "The actor says your line, then you say it."
        case .together: "You speak at the same time as the actor, who is quiet."
        case .alone: "The actor is silent on your lines. Only you speak."
        }
    }
    var icon: String {
        switch self {
        case .listenFirst: "ear"
        case .together: "person.2.wave.2"
        case .alone: "mouth"
        }
    }
}

/// A scene where the learner says one person's lines.
struct RolePlay: Equatable {
    enum Phase { case ready, theirs, listen, mine, waiting, finished }
    var mine: String
    var turns: [Turn]
    var turn = 0
    var phase = Phase.theirs
    var rounds = 0
    func isMine(_ i: Int) -> Bool { turns[i].who == mine }
}

@MainActor @Observable
final class Player {
    static let shared = Player()
    static let speeds: [Double] = [0.5, 0.6, 0.7, 0.75, 0.8, 0.85, 0.9, 1, 1.1, 1.25, 1.5]

    private(set) var clip: Clip?
    private(set) var pictures: [UIImage] = []
    var artwork: UIImage? { pictures.first }
    private(set) var isPlaying = false
    private(set) var activeLine: Int?
    private(set) var repeatedLine: Int?
    private(set) var speed: Double
    /// Changes on every jump, so paused views redraw.
    private(set) var seekCount = 0
    private(set) var lastRemoteCommand = "None yet"

    var doublePress: PressAction { didSet { store.set(doublePress.rawValue, forKey: "doublePress") } }
    var triplePress: PressAction { didSet { store.set(triplePress.rawValue, forKey: "triplePress") } }
    var sceneDoublePress: SceneAction { didSet { store.set(sceneDoublePress.rawValue, forKey: "sceneDoublePress") } }
    var sceneTriplePress: SceneAction { didSet { store.set(sceneTriplePress.rawValue, forKey: "sceneTriplePress") } }
    /// "Your turn": after each line the same line plays again without sound, so the learner can speak it.
    /// 0 is off. 1 gives the same time as the speaker, 1.5 gives half as much again.
    var yourTurn: Double { didSet { store.set(yourTurn, forKey: "yourTurn"); restartPractice() } }
    /// How many times each line is heard before the next line starts.
    var lineRepeats: Int { didSet { store.set(lineRepeats, forKey: "lineRepeats"); restartPractice() } }
    var endAction: EndAction { didSet { store.set(endAction.rawValue, forKey: "endAction") } }
    private(set) var isYourTurn = false

    /// The selected part that repeats. Every jump stays inside it until it is closed.
    private(set) var chunk: Chunk?
    private(set) var chunkPlays = 0

    private(set) var rolePlay: RolePlay?
    var playStyle: PlayStyle {
        didSet {
            store.set(playStyle.rawValue, forKey: "playStyle")
            if let r = rolePlay, playStyle != oldValue, r.phase == .mine || r.phase == .listen { begin(r.turn, at: clip?.turnStart(r.turns[r.turn])) }
        }
    }
    /// The scene stops after each of the learner's lines and waits for a tap or an AirPods press.
    var waitForMe: Bool { didSet { store.set(waitForMe, forKey: "waitForMe") } }
    /// Time for the learner's own silent lines. 1.25 gives a quarter more time than the actor took.
    var myPace: Double { didSet { store.set(myPace, forKey: "myPace"); applyRate() } }

    /// Volume of the speaker, from 0 to 1, as in Apple Music Sing. Lower it to hear your own voice.
    var voiceLevel: Double { didSet { store.set(voiceLevel, forKey: "voiceLevel"); applyVoice() } }

    /// Length of an AirPods or lock screen skip: 5 or 10 seconds.
    var remoteSkip: Double { didSet { store.set(remoteSkip, forKey: "remoteSkip"); applyLockScreenStyle() } }
    var skipButtonsOnLockScreen: Bool {
        didSet { store.set(skipButtonsOnLockScreen, forKey: "skipButtons"); applyLockScreenStyle() }
    }

    @ObservationIgnored private let av = AVPlayer()
    @ObservationIgnored private let store = UserDefaults.standard
    @ObservationIgnored private var pendingSeek: Double?
    @ObservationIgnored private var seekToken = 0
    @ObservationIgnored private var lastSaved = 0.0
    @ObservationIgnored private weak var library: Library?
    /// Clip IDs of the playlist that is playing. Empty when one clip was opened alone.
    @ObservationIgnored private var queue: [String] = []
    /// The line being practised. Equal to `lines.count` after the last line is finished.
    @ObservationIgnored private var practiceLine: Int?
    @ObservationIgnored private var timesHeard = 0

    private init() {
        let saved = store.double(forKey: "speed")
        speed = saved == 0 ? 1 : saved
        doublePress = PressAction(rawValue: store.string(forKey: "doublePress") ?? "") ?? .forward
        triplePress = PressAction(rawValue: store.string(forKey: "triplePress") ?? "") ?? .back
        sceneDoublePress = SceneAction(rawValue: store.string(forKey: "sceneDoublePress") ?? "") ?? .nextTurn
        sceneTriplePress = SceneAction(rawValue: store.string(forKey: "sceneTriplePress") ?? "") ?? .previousTurn
        voiceLevel = store.object(forKey: "voiceLevel") as? Double ?? 1
        playStyle = PlayStyle(rawValue: store.string(forKey: "playStyle") ?? "") ?? .alone
        waitForMe = store.bool(forKey: "waitForMe")
        myPace = store.object(forKey: "myPace") as? Double ?? 1.25
        yourTurn = store.double(forKey: "yourTurn")
        lineRepeats = max(1, store.integer(forKey: "lineRepeats"))
        endAction = EndAction(rawValue: store.string(forKey: "endAction") ?? "") ?? .stop
        remoteSkip = store.double(forKey: "remoteSkip") == 10 ? 10 : 5
        skipButtonsOnLockScreen = store.bool(forKey: "skipButtons")
        av.actionAtItemEnd = .pause
        av.volume = Float(voiceLevel)
        av.isMuted = Self.isTest
        av.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 30), queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        observeSystem()
        registerRemoteCommands()
    }

    var duration: Double { clip?.duration ?? 0 }

    /// Current position. During a jump this is the target, so quick repeated presses add up.
    var time: Double {
        if let pendingSeek { return pendingSeek }
        let t = av.currentTime().seconds
        return t.isFinite ? min(max(0, t), max(duration, 0)) : 0
    }

    // MARK: Loading

    func load(_ clip: Clip, from library: Library, autoplay: Bool = true, fromStart: Bool = false, queue: [String] = []) {
        endRolePlay()
        self.queue = queue
        self.library = library
        if self.clip?.id == clip.id, self.clip == clip {
            if fromStart { chunk = nil; seek(to: 0) }
            if autoplay { play() }
            return
        }
        savePosition()
        av.pause()
        isPlaying = false
        self.clip = clip
        pictures = library.pictures(clip)
        repeatedLine = nil
        activeLine = nil
        pendingSeek = nil
        chunk = nil
        restartPractice()
        let asset = AVURLAsset(url: library.audioURL(clip), options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        let item = AVPlayerItem(asset: asset)
        item.audioTimePitchAlgorithm = .timeDomain   // keeps the voice pitch the same at every speed
        av.replaceCurrentItem(with: item)
        store.set(clip.id, forKey: "lastClip")
        let position = store.double(forKey: "position.\(clip.id)")
        if !fromStart, position > 0, position < clip.duration - 1 { seek(to: position) } else { refreshActiveLine() }   // "Next line" must work before the first clock tick
        updateNowPlaying()
        if autoplay { play() }
    }

    /// Automatic tests play at normal speed, so the player is muted from the start. Somebody may be working on the same Mac.
    #if DEBUG
    static let isTest = ["SHADOW_TEST_FOLDER", "XCTestConfigurationFilePath"].contains { ProcessInfo.processInfo.environment[$0] != nil }
    #else
    static let isTest = false
    #endif

    func restoreLast(from library: Library) {
        guard clip == nil, let id = store.string(forKey: "lastClip"), let last = library.clips.first(where: { $0.id == id }) else { return }
        load(last, from: library, autoplay: false)
    }

    func unload() {
        endRolePlay()
        av.pause()
        av.replaceCurrentItem(with: nil)
        isPlaying = false
        clip = nil
        pictures = []
        activeLine = nil
        repeatedLine = nil
        pendingSeek = nil
        chunk = nil
        restartPractice()
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    // MARK: Controls

    func play() {
        guard clip != nil else { return }
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
        } catch {
            return   // for example, during a phone call
        }
        if let r = rolePlay {
            if r.phase == .finished { return startScene() }
            if r.phase == .ready { begin(0, at: nil) } else if r.phase == .waiting { nextTurn() }
            if rolePlay?.phase == .finished { return }   // the last line was the learner's
        } else if time >= duration - 0.1 { seek(to: 0) }
        av.defaultRate = currentRate
        av.play()
        isPlaying = true
        if let clip { library?.markPlayed(clip.id) }
        updateNowPlaying()
    }

    /// Takes changed details of the loaded clip without stopping the audio.
    func refresh(_ changed: Clip) {
        guard clip?.id == changed.id else { return }
        clip = changed
        pictures = library?.pictures(changed) ?? []
        updateNowPlaying()
    }

    func pause() {
        readyTask?.cancel()   // the "get ready" countdown must not start the scene behind an open sheet
        av.pause()
        isPlaying = false
        savePosition()
        updateNowPlaying()
    }

    func toggle() { isPlaying ? pause() : play() }

    func skip(_ seconds: Double) {
        guard let clip else { return }
        if rolePlay != nil { return seconds > 0 ? skipTurn() : rewindTurn() }
        seek(to: time + seconds)
        // A repeated line must follow the jump. If it did not, the loop would pull the listener back.
        if repeatedLine != nil { repeatedLine = clip.lineIndex(at: time) ?? 0 }
    }

    /// A jump made by the listener. Practice starts again from the line at the new position.
    func seek(to target: Double) {
        guard let clip else { return }
        if let r = rolePlay {
            begin(r.turns.lastIndex { clip.turnStart($0) <= target } ?? 0, at: target)
            return
        }
        restartPractice()
        var t = Self.clamp(target, duration: duration)
        if let range = chunk?.playRange(duration: duration) { t = min(max(range.lowerBound, t), range.upperBound - 0.05) }
        practiceLine = clip.lineIndex(at: t)
        jump(to: t)
    }

    private func jump(to target: Double) {
        guard clip != nil else { return }
        let t = Self.clamp(target, duration: duration)
        seekToken += 1
        let token = seekToken
        pendingSeek = t
        seekCount += 1
        refreshActiveLine()
        av.seek(to: CMTime(seconds: t, preferredTimescale: 44_100), toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, self.seekToken == token else { return }
                self.pendingSeek = nil
                self.updateNowPlaying()
            }
        }
        updateNowPlaying()
    }

    nonisolated static func clamp(_ t: Double, duration: Double) -> Double { min(max(0, t), max(0, duration - 0.05)) }

    func go(toLine index: Int) {
        guard let clip, clip.lines.indices.contains(index) else { return }
        if repeatedLine != nil { repeatedLine = index }
        seek(to: clip.lines[index].start)
    }

    func setSpeed(_ value: Double) {
        speed = (min(2, max(0.4, value)) * 100).rounded() / 100
        store.set(speed, forKey: "speed")
        applyRate()
        updateNowPlaying()
    }

    func toggleRepeat() {
        guard let clip, !clip.lines.isEmpty, rolePlay == nil else { return }
        // A chunk starts a moment before its first word, so its own start gives the correct line.
        let position = chunk?.start ?? time
        chunk = nil
        repeatedLine = repeatedLine == nil ? (clip.lineIndex(at: position) ?? 0) : nil
        restartPractice()
        practiceLine = repeatedLine
    }

    /// Starts to repeat a selected part.
    func practise(_ part: Chunk) {
        repeatedLine = nil
        chunk = part
        chunkPlays = 0
        rewind()
    }

    /// Back to the start of the chunk, or of the current line if there is no chunk.
    func rewind() {
        guard let clip else { return }
        if rolePlay != nil { return rewindTurn() }
        if let chunk { seek(to: chunk.playRange(duration: duration).lowerBound) }
        else if let i = activeLine { seek(to: clip.lines[i].start) }
        else { seek(to: 0) }
        if !isPlaying { play() }
    }

    func closeChunk() {
        chunk = nil
        restartPractice()
        practiceLine = clip?.lineIndex(at: time)
    }

    /// Called when the chunk ends: the learner's silent turn, or the next repeat.
    private func finishChunkPass(_ range: ClosedRange<Double>) {
        if yourTurn > 0, !isYourTurn {
            setYourTurn(true)
        } else {
            setYourTurn(false)
            chunkPlays += 1
        }
        jump(to: range.lowerBound)
    }

    func resetSettings() {
        voiceLevel = 1
        playStyle = .alone; waitForMe = false; myPace = 1.25
        yourTurn = 0; lineRepeats = 1; endAction = .stop
        doublePress = .forward; triplePress = .back; sceneDoublePress = .nextTurn; sceneTriplePress = .previousTurn; remoteSkip = 5; skipButtonsOnLockScreen = false
        setSpeed(1)
    }

    // MARK: Practice (repeat a line, "your turn")

    private var isPractising: Bool { repeatedLine != nil || yourTurn > 0 || lineRepeats > 1 }
    private var currentRate: Float { Float(isYourTurn ? speed / max(1, yourTurn) : isSilentPart ? speed / max(1, myPace) : speed) }

    private func applyRate() {
        av.defaultRate = currentRate
        if isPlaying { av.rate = currentRate }
    }

    private func restartPractice() {
        practiceLine = nil
        timesHeard = 0
        setYourTurn(false)
    }

    /// The silent pass keeps the audio session running, so this also works with the screen locked.
    private func setYourTurn(_ on: Bool) {
        isYourTurn = on
        applyVoice()
    }

    /// Volume and rate are decided in one place, so that the modes cannot disagree.
    private func applyVoice() {
        av.isMuted = isSilent || Self.isTest
        av.volume = Float(voiceLevel * (rolePlay?.phase == .mine && playStyle == .together ? 0.35 : 1))
        applyRate()
    }

    /// What the learner hears now. Used by the tests.
    var isSilent: Bool { isYourTurn || isSilentPart }
    var volume: Double { Double(av.volume) }
    var rate: Double { Double(currentRate) }

    // MARK: Role-play

    private var isSilentPart: Bool { rolePlay?.phase == .mine && playStyle != .together }

    func startRolePlay(as role: String) {
        guard let clip, clip.canRolePlay, clip.cast.contains(where: { $0.id == role }) else { return }
        chunk = nil
        repeatedLine = nil
        restartPractice()
        store.set(role, forKey: "role.\(clip.id)")
        rolePlay = RolePlay(mine: role, turns: clip.turns, rounds: rolePlay?.mine == role ? rolePlay!.rounds : 0)
        startScene()
    }

    static let readyTime = 2.5

    /// From the first turn. If the learner speaks first and alone, there is a moment to get ready.
    func startScene() {
        guard let clip, let r = rolePlay else { return }
        guard r.isMine(0), playStyle != .listenFirst else { return go(toTurn: 0) }
        av.pause()
        isPlaying = false
        begin(0, at: clip.turnStart(r.turns[0]), phase: .ready)
        readyTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.readyTime))
            if !Task.isCancelled, self?.rolePlay?.phase == .ready { self?.play() }
        }
    }
    @ObservationIgnored private var readyTask: Task<Void, Never>?

    /// The part chosen last time.
    func lastRole(in clip: Clip) -> Role? { clip.role(store.string(forKey: "role.\(clip.id)")) ?? clip.cast.first }

    func endRolePlay() {
        guard rolePlay != nil else { return }
        readyTask?.cancel()
        pause()
        rolePlay = nil
        applyVoice()
    }

    func go(toTurn i: Int) {
        guard let clip, let r = rolePlay, r.turns.indices.contains(i) else { return }
        begin(i, at: clip.turnStart(r.turns[i]))
        play()
    }

    /// Plays the actor's version of a turn. If it is the learner's turn, they say it afterwards.
    func hear(turn i: Int) {
        guard let clip, let r = rolePlay, r.turns.indices.contains(i) else { return }
        begin(i, at: clip.turnStart(r.turns[i]), phase: r.isMine(i) ? .listen : .theirs)
        play()
    }

    func skipTurn() {
        guard let r = rolePlay, r.phase != .finished else { return }
        if r.turn + 1 < r.turns.count { go(toTurn: r.turn + 1) } else { finishScene() }
    }

    /// Back to the start of this turn, or to the turn before if this one has only just started.
    func rewindTurn() {
        guard let clip, let r = rolePlay else { return }
        let fresh = r.phase != .waiting && r.phase != .finished && time - clip.turnStart(r.turns[r.turn]) < 1
        go(toTurn: max(0, r.turn - (fresh ? 1 : 0)))
    }

    /// Makes a turn the current one. Without a position the audio continues, so a quick answer has no break.
    private func begin(_ i: Int, at position: Double?, phase: RolePlay.Phase? = nil) {
        guard var r = rolePlay else { return }
        readyTask?.cancel()
        r.turn = i
        r.phase = phase ?? (!r.isMine(i) ? .theirs : playStyle == .listenFirst ? .listen : .mine)
        rolePlay = r
        applyVoice()
        if let position { jump(to: position) } else { refreshActiveLine() }
    }

    private func finishTurn() {
        guard let clip, let r = rolePlay else { return }
        switch r.phase {
        case .listen: begin(r.turn, at: clip.turnStart(r.turns[r.turn]), phase: .mine)
        case .mine where waitForMe:
            av.pause()
            isPlaying = false
            rolePlay?.phase = .waiting
            updateNowPlaying()
        case .mine, .theirs: nextTurn()
        case .ready, .waiting, .finished: break
        }
    }

    private func nextTurn() {
        guard let clip, let r = rolePlay else { return }
        guard r.turn + 1 < r.turns.count else { return finishScene() }
        let start = clip.turnStart(r.turns[r.turn + 1])
        begin(r.turn + 1, at: start - time > 0.6 ? start : nil)   // a long pause in the recording is skipped
    }

    private func finishScene() {
        av.pause()
        isPlaying = false
        rolePlay?.phase = .finished
        rolePlay?.rounds += 1
        applyVoice()
        updateNowPlaying()
    }

    /// Called when a practised line ends. Returns true if playback jumped back to its start.
    private func finishPass(of i: Int, in clip: Clip) -> Bool {
        if yourTurn > 0, !isYourTurn {
            setYourTurn(true)
            jump(to: clip.lines[i].start)
            return true
        }
        setYourTurn(false)
        timesHeard += 1
        if repeatedLine != nil || timesHeard < lineRepeats {
            jump(to: clip.lines[i].start)
            return true
        }
        timesHeard = 0
        practiceLine = i + 1
        return false
    }

    func perform(_ action: PressAction) {
        switch action {
        case .forward: skip(remoteSkip)
        case .back: skip(-remoteSkip)
        case .restart: rewind()
        case .nextLine: go(toLine: (activeLine ?? repeatedLine ?? -1) + 1)   // a repeated line counts even before its first word
        case .previousLine: go(toLine: max(0, (activeLine ?? 0) - 1))
        case .repeatLine: toggleRepeat()
        case .clipStart: seek(to: 0)
        case .sounds: flip("showSounds", default: false)
        case .slower: setSpeed(speed - 0.1)
        case .faster: setSpeed(speed + 0.1)
        case .normalSpeed: setSpeed(1)
        }
    }

    func performInScene(_ action: SceneAction) {
        guard let clip, let r = rolePlay else { return }
        switch action {
        case .nextTurn: skipTurn()
        case .previousTurn: rewindTurn()
        case .hear: hear(turn: r.turn)
        case .restart: startScene()
        case .otherPart:
            let i = clip.cast.firstIndex { $0.id == r.mine } ?? 0
            startRolePlay(as: clip.cast[(i + 1) % clip.cast.count].id)
        case .hideWords: flip("hideMyLines", default: false)
        case .wait: waitForMe.toggle()
        case .tone: flip("showNotes", default: true)
        case .sounds: perform(.sounds)
        case .slower: perform(.slower)
        case .faster: perform(.faster)
        case .normalSpeed: perform(.normalSpeed)
        }
    }

    /// Changes a setting that the screens read with `@AppStorage`.
    private func flip(_ key: String, default value: Bool) { store.set(!(store.object(forKey: key) as? Bool ?? value), forKey: key) }

    // MARK: Clock

    private func tick() {
        guard let clip, pendingSeek == nil else { return }
        if let r = rolePlay {
            if isPlaying, time >= clip.loopEnd(of: r.turns[r.turn].lines.upperBound) - 0.02 { finishTurn() } else { refreshActiveLine() }
            return
        }
        if let range = chunk?.playRange(duration: duration) {
            if isPlaying, time >= range.upperBound - 0.02 {
                finishChunkPass(range)
                return
            }
        } else if isPlaying, isPractising {
            if practiceLine == nil { practiceLine = clip.lineIndex(at: time) }
            if let i = practiceLine, clip.lines.indices.contains(i), time >= clip.loopEnd(of: i) - 0.02, finishPass(of: i, in: clip) { return }
        }
        refreshActiveLine()
        if isPlaying, abs(time - lastSaved) > 5 { savePosition() }
    }

    private func refreshActiveLine() {
        var index = clip?.lineIndex(at: time + 0.05)
        if let r = rolePlay {
            let lines = r.turns[r.turn].lines
            index = min(max(index ?? 0, lines.lowerBound), lines.upperBound)
        }
        // While a line is practised, do not show the next line a moment too early.
        if let chunk, let first = clip?.lineIndex(at: chunk.start), let last = clip?.lineIndex(at: chunk.end - 0.01) {
            index = min(max(index ?? first, first), max(first, last))
        }
        else if rolePlay == nil, isPractising, let i = practiceLine, let shown = index { index = min(shown, i) }
        if index != activeLine { activeLine = index }
    }

    private func savePosition() {
        guard let clip, rolePlay == nil else { return }   // a scene always starts at its first turn
        lastSaved = time
        store.set(lastSaved, forKey: "position.\(clip.id)")
    }

    private func reachedEnd() {
        guard let clip else { return }
        if rolePlay != nil {
            finishTurn()
            if isPlaying { av.play() }
            return
        }
        if let range = chunk?.playRange(duration: duration) {
            finishChunkPass(range)
            av.play()
            return
        }
        if isPractising, let i = practiceLine, clip.lines.indices.contains(i), finishPass(of: i, in: clip) {
            av.play()
            return
        }
        if endAction == .repeatClip, queue.isEmpty {   // a playlist always continues
            seek(to: 0)
            av.play()
            return
        }
        isPlaying = false
        savePosition()
        updateNowPlaying()
        guard let library else { return }
        let order = !queue.isEmpty ? queue : endAction == .nextClip ? library.clips.map(\.id) : []
        if let i = order.firstIndex(of: clip.id), let next = order.dropFirst(i + 1).lazy.compactMap({ id in library.clips.first { $0.id == id } }).first {
            load(next, from: library, fromStart: true, queue: queue)
        }
    }

    // MARK: System events

    private func observeSystem() {
        let nc = NotificationCenter.default
        nc.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: nil, queue: .main) { [weak self] note in
            let item = note.object as? AVPlayerItem
            MainActor.assumeIsolated {
                guard let self, item === self.av.currentItem else { return }
                self.reachedEnd()
            }
        }
        nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let type = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init)
            let options = AVAudioSession.InterruptionOptions(rawValue: note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0)
            MainActor.assumeIsolated {
                guard let self else { return }
                if type == .began {
                    self.wasPlaying = self.isPlaying
                    if self.isPlaying { self.pause() }
                } else if type == .ended, self.wasPlaying, options.contains(.shouldResume) {
                    self.play()
                }
            }
        }
        nc.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] note in
            let reason = (note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt).flatMap(AVAudioSession.RouteChangeReason.init)
            MainActor.assumeIsolated {
                // AirPods taken out or disconnected: pause, so the phone speaker does not start.
                if reason == .oldDeviceUnavailable, self?.isPlaying == true { self?.pause() }
            }
        }
    }
    @ObservationIgnored private var wasPlaying = false

    // MARK: AirPods, lock screen, Control Centre

    /// The commands that iOS sends for AirPods, Lock Screen and Control Centre.
    enum Remote: String, CaseIterable {
        case play = "Play", pause = "Pause", toggle = "Play or pause (single press)"
        // iOS turns an AirPods double press into "next track" and a triple press into "previous track".
        case next = "Next track (double press)", previous = "Previous track (triple press)"
        case skipForward = "Skip forward", skipBack = "Skip back"
    }

    func receive(_ command: Remote) {
        lastRemoteCommand = "\(command.rawValue) at \(Date.now.formatted(date: .omitted, time: .standard))"
        switch command {
        case .play: play()
        case .pause: pause()
        case .toggle: toggle()
        case .next: if rolePlay != nil { performInScene(sceneDoublePress) } else { perform(doublePress) }
        case .previous: if rolePlay != nil { performInScene(sceneTriplePress) } else { perform(triplePress) }
        case .skipForward: skip(remoteSkip)
        case .skipBack: skip(-remoteSkip)
        }
    }

    private func registerRemoteCommands() {
        let c = MPRemoteCommandCenter.shared()
        let all: [(MPRemoteCommand, Remote)] = [
            (c.playCommand, .play), (c.pauseCommand, .pause), (c.togglePlayPauseCommand, .toggle),
            (c.nextTrackCommand, .next), (c.previousTrackCommand, .previous),
            (c.skipForwardCommand, .skipForward), (c.skipBackwardCommand, .skipBack),
        ]
        for (command, remote) in all {
            command.isEnabled = true
            command.addTarget { [weak self] _ in
                DispatchQueue.main.async { self?.receive(remote) }
                return .success
            }
        }
        c.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let t = (event as? MPChangePlaybackPositionCommandEvent)?.positionTime else { return .commandFailed }
            DispatchQueue.main.async { self?.seek(to: t) }
            return .success
        }
        c.changePlaybackRateCommand.supportedPlaybackRates = Self.speeds.map { NSNumber(value: $0) }
        c.changePlaybackRateCommand.addTarget { [weak self] event in
            guard let r = (event as? MPChangePlaybackRateCommandEvent)?.playbackRate else { return .commandFailed }
            DispatchQueue.main.async { self?.setSpeed(Double(r)) }
            return .success
        }
        applyLockScreenStyle()
    }

    private func applyLockScreenStyle() {
        let c = MPRemoteCommandCenter.shared()
        c.skipForwardCommand.preferredIntervals = [NSNumber(value: remoteSkip)]
        c.skipBackwardCommand.preferredIntervals = [NSNumber(value: remoteSkip)]
        c.skipForwardCommand.isEnabled = skipButtonsOnLockScreen
        c.skipBackwardCommand.isEnabled = skipButtonsOnLockScreen
    }

    private func updateNowPlaying() {
        guard let clip else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: clip.title,
            MPMediaItemPropertyArtist: clip.subtitle,
            MPMediaItemPropertyPlaybackDuration: clip.duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: time,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? Double(currentRate) : 0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: speed,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
        ]
        if let artwork { info[MPMediaItemPropertyArtwork] = Self.mediaArtwork(artwork.squareCut(focus: clip.focusPoint)) }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    /// Nonisolated on purpose: iOS calls the closure on a background thread.
    nonisolated private static func mediaArtwork(_ image: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }
}
