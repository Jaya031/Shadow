import AVFoundation
import MediaPlayer
import Observation
import UIKit

/// What an AirPods press can do.
enum PressAction: String, CaseIterable, Identifiable {
    case forward, back, restart, nextLine, previousLine, repeatLine, slower, faster
    var id: String { rawValue }
    var label: String {
        switch self {
        case .forward: "Skip forward"
        case .back: "Skip back"
        case .restart: "Rewind the chunk or line"
        case .nextLine: "Next line"
        case .previousLine: "Previous line"
        case .repeatLine: "Repeat line on or off"
        case .slower: "Slower"
        case .faster: "Faster"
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

@MainActor @Observable
final class Player {
    static let shared = Player()
    static let speeds: [Double] = [0.5, 0.6, 0.7, 0.75, 0.8, 0.85, 0.9, 1, 1.1, 1.25, 1.5]

    private(set) var clip: Clip?
    private(set) var artwork: UIImage?
    private(set) var isPlaying = false
    private(set) var activeLine: Int?
    private(set) var repeatedLine: Int?
    private(set) var speed: Double
    /// Changes on every jump, so paused views redraw.
    private(set) var seekCount = 0
    private(set) var lastRemoteCommand = "None yet"

    var doublePress: PressAction { didSet { store.set(doublePress.rawValue, forKey: "doublePress") } }
    var triplePress: PressAction { didSet { store.set(triplePress.rawValue, forKey: "triplePress") } }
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

    /// Volume of the speaker, from 0 to 1, as in Apple Music Sing. Lower it to hear your own voice.
    var voiceLevel: Double { didSet { store.set(voiceLevel, forKey: "voiceLevel"); av.volume = Float(voiceLevel) } }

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
        voiceLevel = store.object(forKey: "voiceLevel") as? Double ?? 1
        yourTurn = store.double(forKey: "yourTurn")
        lineRepeats = max(1, store.integer(forKey: "lineRepeats"))
        endAction = EndAction(rawValue: store.string(forKey: "endAction") ?? "") ?? .stop
        remoteSkip = store.double(forKey: "remoteSkip") == 10 ? 10 : 5
        skipButtonsOnLockScreen = store.bool(forKey: "skipButtons")
        av.actionAtItemEnd = .pause
        av.volume = Float(voiceLevel)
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
        artwork = library.artwork(clip)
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
        if !fromStart, position > 0, position < clip.duration - 1 { seek(to: position) }
        updateNowPlaying()
        if autoplay { play() }
    }

    func restoreLast(from library: Library) {
        guard clip == nil, let id = store.string(forKey: "lastClip"), let last = library.clips.first(where: { $0.id == id }) else { return }
        load(last, from: library, autoplay: false)
    }

    func unload() {
        av.pause()
        av.replaceCurrentItem(with: nil)
        isPlaying = false
        clip = nil
        artwork = nil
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
        if time >= duration - 0.1 { seek(to: 0) }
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
        updateNowPlaying()
    }

    func pause() {
        av.pause()
        isPlaying = false
        savePosition()
        updateNowPlaying()
    }

    func toggle() { isPlaying ? pause() : play() }

    func skip(_ seconds: Double) {
        guard let clip else { return }
        seek(to: time + seconds)
        // A repeated line must follow the jump. If it did not, the loop would pull the listener back.
        if repeatedLine != nil { repeatedLine = clip.lineIndex(at: time) ?? 0 }
    }

    /// A jump made by the listener. Practice starts again from the line at the new position.
    func seek(to target: Double) {
        guard let clip else { return }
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
        guard let clip, !clip.lines.isEmpty else { return }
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
        yourTurn = 0; lineRepeats = 1; endAction = .stop
        doublePress = .forward; triplePress = .back; remoteSkip = 5; skipButtonsOnLockScreen = false
        setSpeed(1)
    }

    // MARK: Practice (repeat a line, "your turn")

    private var isPractising: Bool { repeatedLine != nil || yourTurn > 0 || lineRepeats > 1 }
    private var currentRate: Float { Float(isYourTurn ? speed / max(1, yourTurn) : speed) }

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
        av.isMuted = on
        guard on != isYourTurn else { return }
        isYourTurn = on
        applyRate()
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
        case .nextLine: go(toLine: (activeLine ?? -1) + 1)
        case .previousLine: go(toLine: max(0, (activeLine ?? 0) - 1))
        case .repeatLine: toggleRepeat()
        case .slower: setSpeed(speed - 0.1)
        case .faster: setSpeed(speed + 0.1)
        }
    }

    // MARK: Clock

    private func tick() {
        guard let clip, pendingSeek == nil else { return }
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
        // While a line is practised, do not show the next line a moment too early.
        if let chunk, let first = clip?.lineIndex(at: chunk.start), let last = clip?.lineIndex(at: chunk.end - 0.01) {
            index = min(max(index ?? first, first), max(first, last))
        }
        else if isPractising, let i = practiceLine, let shown = index { index = min(shown, i) }
        if index != activeLine { activeLine = index }
    }

    private func savePosition() {
        guard let clip else { return }
        lastSaved = time
        store.set(lastSaved, forKey: "position.\(clip.id)")
    }

    private func reachedEnd() {
        guard let clip else { return }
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
        case .next: perform(doublePress)
        case .previous: perform(triplePress)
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
        if let artwork { info[MPMediaItemPropertyArtwork] = Self.mediaArtwork(artwork) }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    /// Nonisolated on purpose: iOS calls the closure on a background thread.
    nonisolated private static func mediaArtwork(_ image: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }
}
