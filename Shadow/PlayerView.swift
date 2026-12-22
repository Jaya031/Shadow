import AVKit
import SwiftUI

struct PlayerView: View {
    @AppStorage("movingBackground") private var movingBackground = true
    @AppStorage("pauseOnLookup") private var pauseOnLookup = true
    @AppStorage("keepAwake") private var keepAwake = true
    @State private var showSettings = false
    @State private var shownAccent: Accent?
    @State private var picking = false
    @State private var firstPick: Word?
    @State private var showVoice = false
    @Environment(Library.self) private var library
    @Environment(Player.self) private var player
    @Environment(\.dismiss) private var dismiss
    @State private var held: HeldWord?
    @State private var resumeAfterLookup = false
    @State private var haptic = 0
    @State private var drag: CGFloat = 0

    struct HeldWord: Identifiable { let id = UUID(); let word: Word }

    var body: some View {
        if let clip = player.clip { content(clip) }
    }

    private func content(_ clip: Clip) -> some View {
        ZStack {
            MovingBackground(colours: Palette.colours(for: clip, image: player.artwork), moving: player.isPlaying && movingBackground)
            VStack(spacing: 0) {
                header(clip)
                if clip.lines.isEmpty {
                    ContentUnavailableView("No lyrics", systemImage: "text.quote", description: Text("This clip has audio only."))
                } else {
                    LyricsView(clip: clip, picking: picking, firstPick: firstPick, onPick: { pick($0, clip) }, onHold: hold).id(clip.id)
                        .overlay(alignment: .bottom) {
                            VStack(spacing: 8) {
                                if player.isYourTurn {
                                    Label("Your turn", systemImage: "mouth.fill").font(.subheadline.weight(.semibold)).foregroundStyle(.black)
                                        .padding(.horizontal, 14).padding(.vertical, 7).background(.white, in: .capsule)
                                        .transition(.scale(scale: 0.8).combined(with: .opacity))
                                }
                                if picking || player.chunk != nil {
                                    ChunkBar(clip: clip, picking: picking, hasFirst: firstPick != nil) { picking = false; firstPick = nil }
                                        .transition(.move(edge: .bottom).combined(with: .opacity))
                                }
                            }
                            .padding(.horizontal, 20).padding(.bottom, 4)
                        }
                        .overlay(alignment: .bottomTrailing) {
                            if showVoice { VoiceSlider().padding(.trailing, 24).padding(.bottom, picking || player.chunk != nil ? 66 : 8).transition(.scale(scale: 0.6, anchor: .bottom).combined(with: .opacity)) }
                        }
                }
                PlayerControls(showVoice: $showVoice, picking: picking) {
                    firstPick = nil
                    picking.toggle()
                }
            }
        }
        .animation(.easeOut(duration: 0.2), value: player.isYourTurn)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: picking)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: player.chunk)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: showVoice)
        .onChange(of: clip.id) { picking = false; firstPick = nil }
        .offset(y: drag)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = keepAwake && player.isPlaying }
        .onChange(of: player.isPlaying) { _, playing in UIApplication.shared.isIdleTimerDisabled = keepAwake && playing }
        .onChange(of: keepAwake) { _, on in UIApplication.shared.isIdleTimerDisabled = on && player.isPlaying }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .sheet(item: $shownAccent) { AccentSheet(accent: $0, offersSettings: true) }
        .sensoryFeedback(.impact(weight: .medium), trigger: haptic)
        .sheet(item: $held, onDismiss: { if resumeAfterLookup { player.play() } }) { item in
            LookupSheet(word: item.word.t, glossary: clip.glossary)
        }
    }

    /// First tap: the first word. Second tap: the last word, and practice starts.
    private func pick(_ word: Word, _ clip: Clip) {
        haptic += 1
        guard let first = firstPick else {
            firstPick = word
            return
        }
        picking = false
        firstPick = nil
        player.practise(Chunk(from: first, to: word, in: clip))
    }

    private func hold(_ word: Word) {
        haptic += 1
        resumeAfterLookup = player.isPlaying && pauseOnLookup
        if pauseOnLookup { player.pause() }
        held = HeldWord(word: word)
    }

    private func header(_ clip: Clip) -> some View {
        VStack(spacing: 10) {
            // Swipe down closes the player. The bar is also a button, for VoiceOver and for people who cannot swipe.
            Button { dismiss() } label: { Capsule().fill(.white.opacity(0.4)).frame(width: 38, height: 5).frame(width: 120, height: 24).contentShape(.rect) }
                .padding(.vertical, -9.5)
                .accessibilityLabel("Close player")
            HStack(spacing: 12) {
                ArtworkTile(clip: clip, image: player.artwork, size: 52)
                VStack(alignment: .leading, spacing: 2) {
                    Text(clip.title).font(.headline).lineLimit(1)
                    if let accent = clip.accentInfo {
                        Button { shownAccent = accent } label: {
                            HStack(spacing: 4) {
                                Text("\(accent.flag) \(accent.name)").lineLimit(1)
                                Image(systemName: "info.circle").font(.caption)
                            }
                            .font(.subheadline).foregroundStyle(.white.opacity(0.8)).contentShape(.rect)
                        }
                        .accessibilityLabel("Accent: \(accent.name). Show details")
                    } else {
                        // No accent, so no accent sheet: this opens the settings directly.
                        Button { showSettings = true } label: {
                            Label(clip.speaker.isEmpty ? "Settings" : clip.speaker, systemImage: "gearshape").lineLimit(1)
                                .font(.subheadline).foregroundStyle(.white.opacity(0.8)).contentShape(.rect)
                        }
                        .accessibilityLabel("Settings")
                    }
                }
                Spacer(minLength: 8)
                SpeedControl()
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 8)
        .padding(.bottom, 6)
        .foregroundStyle(.white)
        .contentShape(.rect)
        // High priority: a swipe that starts on a header button must close the player, not press the button.
        .highPriorityGesture(DragGesture(minimumDistance: 12, coordinateSpace: .global)
            .onChanged { drag = max(0, $0.translation.height) }
            .onEnded { value in
                if value.translation.height > 120 || value.predictedEndTranslation.height > 320 { dismiss() }
                else { withAnimation(.spring) { drag = 0 } }
            })
    }
}

struct PlayerControls: View {
    @Binding var showVoice: Bool
    let picking: Bool
    let startPicking: () -> Void
    @AppStorage("showSounds") private var showSounds = false
    @Environment(Player.self) private var player
    @Environment(Library.self) private var library

    var body: some View {
        VStack(spacing: 14) {
            Scrubber()
            HStack(spacing: 0) {
                skipButton(-10)
                skipButton(-5)
                Button { player.toggle() } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill").font(.system(size: 46))
                        .contentTransition(.symbolEffect(.replace)).frame(maxWidth: .infinity, minHeight: 60)
                }
                .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
                skipButton(5)
                skipButton(10)
            }
            HStack {
                Button { player.toggleRepeat() } label: { toggleIcon("repeat.1", on: player.repeatedLine != nil) }
                .disabled(player.clip?.lines.isEmpty ?? true)
                .accessibilityLabel("Repeat this line")
                .accessibilityValue(player.repeatedLine != nil ? "On" : "Off")
                Spacer()
                Button { showSounds.toggle() } label: { toggleIcon("character.phonetic", on: showSounds && player.clip?.hasSounds == true) }
                    .disabled(player.clip?.hasSounds != true)
                    .opacity(player.clip?.hasSounds == true ? 1 : 0.35)
                    .accessibilityLabel("Show how each line sounds")
                    .accessibilityValue(showSounds ? "On" : "Off")
                Spacer()
                chunkButton
                Spacer()
                Button { showVoice.toggle() } label: { toggleIcon("music.microphone", on: showVoice || player.voiceLevel < 1) }
                    .accessibilityLabel("Volume of the speaker")
                    .accessibilityValue("\(Int(player.voiceLevel * 100)) percent")
                Spacer()
                RoutePicker().frame(width: 44, height: 44).accessibilityLabel("Audio output")
            }
        }
        .buttonStyle(PressStyle())
        .foregroundStyle(.white)
        .padding(.horizontal, 28)
        .padding(.top, 6)
        .padding(.bottom, 10)
    }

    /// Opens the selection at once, or a menu if this clip has saved chunks.
    @ViewBuilder private var chunkButton: some View {
        let icon = toggleIcon("scissors", on: picking || player.chunk != nil)
        let saved = player.clip.map { library.chunks[$0.id] ?? [] } ?? []
        Group {
            if saved.isEmpty || picking {
                Button(action: startPicking) { icon }
            } else {
                Menu {
                    Button("Select a new chunk", systemImage: "scissors", action: startPicking)
                    Section("Saved chunks") {
                        ForEach(saved) { part in Button(part.text) { player.practise(part) } }
                    }
                } label: { icon }
            }
        }
        .disabled(player.clip?.lines.isEmpty ?? true)
        .accessibilityLabel("Practise a chunk")
    }

    private func toggleIcon(_ name: String, on: Bool) -> some View {
        Image(systemName: name).font(.system(size: 19, weight: .semibold)).frame(width: 44, height: 44)
            .foregroundStyle(on ? .black : .white)
            .background(.white.opacity(on ? 0.95 : 0), in: .rect(cornerRadius: 11, style: .continuous))
    }

    private func skipButton(_ seconds: Int) -> some View {
        Button { player.skip(Double(seconds)) } label: {
            Image(systemName: "\(seconds < 0 ? "gobackward" : "goforward").\(abs(seconds))")
                .font(.system(size: 31)).frame(maxWidth: .infinity, minHeight: 60)
        }
        .accessibilityLabel("\(seconds < 0 ? "Back" : "Forward") \(abs(seconds)) seconds")
    }
}

/// Guides the selection, then controls the chunk that repeats.
struct ChunkBar: View {
    let clip: Clip
    let picking: Bool
    let hasFirst: Bool
    let cancel: () -> Void
    @Environment(Player.self) private var player
    @Environment(Library.self) private var library

    var body: some View {
        HStack(spacing: 4) {
            if picking {
                Text(hasFirst ? "Now tap the last word" : "Tap the first word of your chunk").font(.subheadline.weight(.semibold)).padding(.leading, 10)
                Spacer()
                icon("xmark", "Cancel", cancel)
            } else if let chunk = player.chunk {
                Button { player.rewind() } label: {
                    Label("Rewind", systemImage: "arrow.counterclockwise").font(.subheadline.weight(.bold)).foregroundStyle(.black)
                        .padding(.horizontal, 14).frame(height: 40).background(.white, in: .capsule)
                }
                .accessibilityLabel("Rewind the chunk")
                Text(player.chunkPlays == 1 ? "1 time" : "\(player.chunkPlays) times").font(.subheadline.monospacedDigit()).padding(.leading, 8)
                    .accessibilityLabel("Practised \(player.chunkPlays) times")
                Spacer()
                let saved = library.isSaved(chunk, for: clip)
                icon(saved ? "bookmark.fill" : "bookmark", saved ? "Remove saved chunk" : "Save chunk") { library.toggleSaved(chunk, for: clip) }
                icon("xmark", "Close the chunk") { player.closeChunk() }
            }
        }
        .padding(6)
        .foregroundStyle(.white)
        .buttonStyle(PressStyle())
        .glassEffect(.regular, in: .capsule)
    }

    private func icon(_ name: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: name).font(.body.weight(.semibold)).frame(width: 40, height: 40) }.accessibilityLabel(label)
    }
}

/// Vertical slider for the speaker's voice.
struct VoiceSlider: View {
    @Environment(Player.self) private var player
    private let height: CGFloat = 180

    var body: some View {
        ZStack(alignment: .bottom) {
            Rectangle().fill(.white.opacity(0.18))
            Rectangle().fill(.white).frame(height: height * player.voiceLevel)
            Image(systemName: player.voiceLevel == 0 ? "person.wave.2" : "person.wave.2.fill").font(.title3)
                .foregroundStyle(player.voiceLevel > 0.2 ? .black : .white).padding(.bottom, 14)
        }
        .frame(width: 58, height: height)
        .clipShape(.rect(cornerRadius: 24, style: .continuous))
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
        .contentShape(.rect)
        .gesture(DragGesture(minimumDistance: 0).onChanged { player.voiceLevel = min(1, max(0, 1 - $0.location.y / height)) })
        .accessibilityElement()
        .accessibilityLabel("Volume of the speaker")
        .accessibilityValue("\(Int(player.voiceLevel * 100)) percent")
        .accessibilityAdjustableAction { player.voiceLevel = min(1, max(0, player.voiceLevel + ($0 == .increment ? 0.1 : -0.1))) }
    }
}

struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.contentShape(.rect).scaleEffect(configuration.isPressed ? 0.86 : 1)
            .opacity(configuration.isPressed ? 0.6 : 1).animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

struct SpeedControl: View {
    @Environment(Player.self) private var player
    @State private var choosing = false

    var body: some View {
        HStack(spacing: 0) {
            Button { player.setSpeed(player.speed - 0.05) } label: { Image(systemName: "minus").frame(width: 40, height: 44).contentShape(.rect) }
                .accessibilityLabel("Slower")
            // A button with a popover, not a Menu: a Menu keeps the touch, and then a swipe down cannot close the player.
            Button { choosing = true } label: {
                Text(Self.label(player.speed)).font(.body.weight(.semibold).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.6).frame(width: 50, height: 44).contentShape(.rect)
            }
            .popover(isPresented: $choosing) { list.presentationCompactAdaptation(.popover) }
            .accessibilityLabel("Speed \(Self.label(player.speed))")
            Button { player.setSpeed(player.speed + 0.05) } label: { Image(systemName: "plus").frame(width: 40, height: 44).contentShape(.rect) }
                .accessibilityLabel("Faster")
        }
        .font(.body.weight(.semibold))
        .glassEffect(.regular, in: .capsule)
    }

    private var list: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(Player.speeds, id: \.self) { speed in
                    Button { player.setSpeed(speed); choosing = false } label: {
                        HStack {
                            Text(Self.label(speed)).monospacedDigit()
                            Spacer()
                            if speed == player.speed { Image(systemName: "checkmark").accessibilityHidden(true) }
                        }
                        .padding(.horizontal, 20).frame(height: 44).contentShape(.rect)
                    }
                    .accessibilityAddTraits(speed == player.speed ? .isSelected : [])
                }
            }
            .padding(.vertical, 8)
        }
        .scrollBounceBehavior(.basedOnSize)
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .frame(width: 170, height: 500)
    }

    static func label(_ speed: Double) -> String { "\(speed.formatted(.number.precision(.fractionLength(0...2))))×" }
}

struct Scrubber: View {
    @Environment(Player.self) private var player
    @State private var dragging: Double?

    var body: some View {
        TimelineView(.periodic(from: .now, by: player.isPlaying ? 0.1 : 60)) { _ in
            let _ = player.seekCount
            let now = dragging ?? player.time
            let total = max(player.duration, 0.01)
            VStack(spacing: 5) {
                GeometryReader { geo in
                    Capsule().fill(.white.opacity(0.25))
                        .overlay(alignment: .leading) { Rectangle().fill(.white.opacity(dragging == nil ? 0.8 : 1)).frame(width: geo.size.width * min(1, now / total)) }
                        .clipShape(.capsule)
                        .frame(height: dragging == nil ? 7 : 13)
                        .frame(maxHeight: .infinity)
                        .contentShape(.rect)
                        .gesture(DragGesture(minimumDistance: 0)
                            .onChanged { dragging = min(1, max(0, $0.location.x / geo.size.width)) * total }
                            .onEnded { _ in if let dragging { player.seek(to: dragging) }; dragging = nil })
                        .animation(.easeOut(duration: 0.15), value: dragging == nil)
                }
                .frame(height: 24)
                HStack {
                    Text(timeText(now))
                    Spacer()
                    Text("-" + timeText(total - now))
                }
                .font(.caption.weight(.medium).monospacedDigit()).foregroundStyle(.white.opacity(0.65))
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Position")
            .accessibilityValue("\(timeText(now)) of \(timeText(total))")
            .accessibilityAdjustableAction { player.skip($0 == .increment ? 5 : -5) }
        }
    }
}

struct RoutePicker: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.tintColor = .white
        view.activeTintColor = .white
        return view
    }
    func updateUIView(_ view: AVRoutePickerView, context: Context) {}
}
