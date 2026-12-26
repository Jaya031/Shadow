import SwiftUI

/// A scene as a chat: the other person on the left, the learner on the right.
struct RolePlayView: View {
    @Environment(Player.self) private var player
    @Environment(Router.self) private var router
    @AppStorage("movingBackground") private var movingBackground = true
    @AppStorage("keepAwake") private var keepAwake = true
    @State private var showInfo = false
    /// A new part from the information sheet. The scene starts when the sheet is gone.
    @State private var newPart: String?
    @State private var held: PlayerView.HeldWord?
    @State private var haptic = 0
    @State private var drag: CGFloat = 0

    var body: some View {
        if let clip = player.clip {
            ZStack {
                MovingBackground(colours: Palette.colours(for: clip, image: player.artwork), moving: player.isPlaying && movingBackground)
                Color.black.opacity(0.45).ignoresSafeArea()
                VStack(spacing: 0) {
                    header(clip)
                    if let play = player.rolePlay {
                        ChatView(clip: clip, play: play) { word in
                            haptic += 1
                            player.pause()
                            held = .init(word: word)
                        }
                        RolePlayControls(clip: clip, play: play)
                    } else {
                        CastView(clip: clip)
                    }
                }
            }
            .foregroundStyle(.white)
            .opensFaces()
            .offset(y: drag)
            .sheet(isPresented: $showInfo, onDismiss: {
                if let newPart { player.startRolePlay(as: newPart) }
                newPart = nil
            }) {
                ClipInfoSheet(clip: clip, offersSettings: true, scene: true, choosePart: player.rolePlay == nil ? nil : { newPart = $0; showInfo = false })
            }
            .sheet(item: $held) { LookupSheet(word: $0.word.t, glossary: clip.glossary) }
            .sensoryFeedback(.impact(weight: .medium), trigger: haptic)
            .sensoryFeedback(trigger: player.rolePlay?.phase) { _, new in new == .mine ? .impact(weight: .heavy) : nil }   // so you can feel that it is your turn
            .onAppear(perform: stayAwake)
            .onChange(of: player.rolePlay?.phase) { stayAwake() }
            .onDisappear {
                player.endRolePlay()
                UIApplication.shared.isIdleTimerDisabled = false
            }
        }
    }

    /// The screen also stays on while the scene waits for the learner.
    private func stayAwake() {
        UIApplication.shared.isIdleTimerDisabled = keepAwake && player.rolePlay != nil && player.rolePlay?.phase != .finished
    }

    private func header(_ clip: Clip) -> some View {
        VStack(spacing: 10) {
            Button { router.exitRolePlay() } label: { Capsule().fill(.white.opacity(0.4)).frame(width: 38, height: 5).frame(width: 120, height: 24).contentShape(.rect) }
                .padding(.vertical, -9.5)
                .accessibilityLabel("Close role-play")
            HStack(spacing: 12) {
                Button { player.pause(); showInfo = true } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(clip.title).font(.headline).lineLimit(1)
                        HStack(spacing: 4) {
                            Text(subtitle(clip)).lineLimit(1)
                            Image(systemName: "info.circle").font(.caption)
                        }
                        .font(.subheadline).foregroundStyle(.white.opacity(0.8))
                    }
                    .contentShape(.rect)
                }
                .accessibilityLabel("About this scene")
                Spacer(minLength: 8)
                SpeedButton()
                Button { router.exitRolePlay() } label: {
                    Image(systemName: "xmark").font(.body.weight(.semibold)).frame(width: 44, height: 44).glassEffect(.regular, in: .circle).contentShape(.circle)
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel("Exit role-play")
            }
        }
        .padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 8)
        .contentShape(.rect)
        .highPriorityGesture(DragGesture(minimumDistance: 12, coordinateSpace: .global)
            .onChanged { drag = max(0, $0.translation.height) }
            .onEnded { value in
                if value.translation.height > 120 || value.predictedEndTranslation.height > 320 { router.exitRolePlay() }
                else { withAnimation(.spring) { drag = 0 } }
            })
    }

    private func subtitle(_ clip: Clip) -> String {
        guard let play = player.rolePlay else { return "Role-play" }
        return "You are \(clip.role(play.mine)?.name ?? "") · \(play.turn + 1) of \(play.turns.count)"
    }
}

/// First page: what happens, who to be, and how to practise.
struct CastView: View {
    let clip: Clip
    @Environment(Player.self) private var player
    @State private var chosen: String?

    var body: some View {
        @Bindable var player = player
        let mine = clip.role(chosen) ?? player.lastRole(in: clip)
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                PictureStrip(clip: clip, images: player.pictures)
                if let scene = clip.scene {
                    VStack(alignment: .leading, spacing: 8) {
                        if !scene.label.isEmpty { Text(scene.label).font(.subheadline.weight(.semibold)).foregroundStyle(.white.opacity(0.7)) }
                        if let title = scene.title { Text("“\(title)”").font(.title2.bold()) }
                        if let text = scene.situation { Text(text).font(.body).foregroundStyle(.white.opacity(0.9)) }
                    }
                }
                VStack(alignment: .leading, spacing: 12) {
                    Text("Who do you want to be?").font(.title3.bold())
                    ForEach(clip.cast) { role in
                        let on = role.id == mine?.id
                        Button { chosen = role.id } label: {
                            HStack(alignment: .top, spacing: 14) {
                                RoleBadge(clip: clip, role: role, size: 46)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(role.name).font(.headline)
                                    Text(lineCount(role)).font(.subheadline).foregroundStyle(.white.opacity(0.7))
                                    if on, let speaks = role.speaks { Label(speaks, systemImage: "theatermasks").font(.subheadline).padding(.top, 3) }
                                }
                                Spacer(minLength: 0)
                                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title2)
                            }
                            .multilineTextAlignment(.leading)
                            .padding(14)
                            .background(.white.opacity(on ? 0.22 : 0.08), in: .rect(cornerRadius: 20, style: .continuous))
                            .contentShape(.rect)
                        }
                        .accessibilityLabel("Play \(role.name)").accessibilityHint(role.photo == nil ? "" : "Hold the picture to see it larger")
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                VStack(alignment: .leading, spacing: 12) {
                    Text("On my lines").font(.title3.bold())
                    Picker("On my lines", selection: $player.playStyle) { ForEach(PlayStyle.allCases) { Text($0.label).tag($0) } }
                        .pickerStyle(.segmented)
                    Text(player.playStyle.detail).font(.subheadline).foregroundStyle(.white.opacity(0.8))
                    Toggle(isOn: $player.waitForMe) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Wait for me")
                            Text("After each of your lines, the scene stops until you tap or press your AirPods.").font(.footnote).foregroundStyle(.white.opacity(0.7))
                        }
                    }
                    .tint(.cyan)
                }
            }
            .padding(.horizontal, 24).padding(.top, 14).padding(.bottom, 24)
            .animation(.easeOut(duration: 0.2), value: chosen)
        }
        .scrollBounceBehavior(.basedOnSize)
        .buttonStyle(.plain)
        .safeAreaInset(edge: .bottom) {
            Button { if let mine { player.startRolePlay(as: mine.id) } } label: {
                Text("Start as \(mine?.name ?? "")").font(.headline).foregroundStyle(.black).frame(maxWidth: .infinity, minHeight: 52).background(.white, in: .capsule)
            }
            .buttonStyle(PressStyle())
            .padding(.horizontal, 24).padding(.top, 22).padding(.bottom, 10)
            .background { LinearGradient(colors: [.clear, .black.opacity(0.85), .black], startPoint: .top, endPoint: .bottom).ignoresSafeArea() }
        }
    }

    private func lineCount(_ role: Role) -> String {
        let n = clip.turns.count { $0.who == role.id }
        return n == 1 ? "Speaks 1 time" : "Speaks \(n) times"
    }
}

/// The face of a person in a circle, or a coloured circle with the first letter of the name.
struct RoleBadge: View {
    let clip: Clip
    let role: Role?
    var size: CGFloat = 32
    @Environment(FacePeek.self) private var peek: FacePeek?
    private static let colours: [Color] = [.blue, .pink, .orange, .green, .purple, .teal]
    private static let faces = NSCache<NSData, UIImage>()   // the chat draws often, so each face is decoded once

    private var face: UIImage? {
        guard let photo = role?.photo else { return nil }
        if let known = Self.faces.object(forKey: photo as NSData) { return known }
        guard let image = UIImage(data: photo) else { return nil }
        Self.faces.setObject(image, forKey: photo as NSData)
        return image
    }

    var body: some View {
        let i = clip.roles?.firstIndex { $0.id == role?.id } ?? 0
        let colour = Self.colours[i % Self.colours.count]
        Group {
            if let face { Image(uiImage: face).resizable().scaledToFill() }
            else { Text(role?.name.prefix(1).uppercased() ?? "?").font(.system(size: size * 0.45, weight: .bold, design: .rounded)).foregroundStyle(.white) }
        }
        .frame(width: size, height: size).background(colour.gradient, in: .circle).clipShape(.circle)
        .overlay { if face != nil { Circle().strokeBorder(.white.opacity(0.85), lineWidth: max(1, size * 0.035)) } }
        .overlay {
            if let face, let peek {
                GeometryReader { geo in
                    Color.clear.contentShape(.circle)
                        .onLongPressGesture(minimumDuration: 0.25) { peek.face = .init(image: face, name: role?.name ?? "", from: geo.frame(in: .global)) }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

struct ChatView: View {
    let clip: Clip
    let play: RolePlay
    let onHold: (Word) -> Void
    @Environment(Player.self) private var player
    @AppStorage("hideMyLines") private var hideMine = false
    @AppStorage("showNotes") private var showNotes = true
    @AppStorage("showSounds") private var showSounds = false
    @State private var peeked: Set<Int> = []
    @State private var browsing = false

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 16) {
                    ForEach(play.turns.indices, id: \.self) { i in
                        let mine = play.isMine(i)
                        TurnBubble(clip: clip, turn: play.turns[i], mine: mine, state: state(i),
                                   hidden: hideMine && mine && !peeked.contains(i) && !(state(i) == .past), sounds: showSounds,
                                   // The learner needs the tone before the line starts, so their next turn shows it too.
                                   notes: showNotes && (i == play.turn || (mine && i == play.turn + 1)),
                                   onTap: { line in
                                       if hideMine, mine, state(i) != .past, !peeked.contains(i) { peeked.insert(i) } else { browsing = false; jump(line) }
                                   }, onHold: onHold)
                    }
                }
                .padding(.horizontal, 14).padding(.top, 24).padding(.bottom, 220)
            }
            .scrollIndicators(.hidden)
            .mask {
                LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.04), .init(color: .black, location: 0.94), .init(color: .clear, location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
            .onScrollPhaseChange { _, phase in if phase == .interacting { browsing = true } }
            .onChange(of: player.activeLine) { if !browsing { follow(proxy) } }
            .onChange(of: play.turn) { browsing = false; follow(proxy) }
            .onChange(of: play.rounds) { peeked = [] }
            .onChange(of: showSounds) { follow(proxy) }
            .onAppear { proxy.scrollTo("line \(player.activeLine ?? 0)", anchor: Self.anchor) }
        }
        .animation(.easeInOut(duration: 0.3), value: play.turn)
        .animation(.easeInOut(duration: 0.25), value: showNotes)
        .animation(.easeInOut(duration: 0.25), value: hideMine)
    }

    private static let anchor = UnitPoint(x: 0.5, y: 0.3)

    private func follow(_ proxy: ScrollViewProxy) {
        withAnimation(.spring(response: 0.6, dampingFraction: 0.88)) { proxy.scrollTo("line \(player.activeLine ?? 0)", anchor: Self.anchor) }
    }

    private func jump(_ line: Int) {
        player.go(toLine: line)
        if !player.isPlaying { player.play() }
    }

    private func state(_ i: Int) -> TurnBubble.Stage {
        play.phase == .finished || i < play.turn ? .past : i == play.turn ? .now : .next
    }
}

struct TurnBubble: View {
    enum Stage { case past, now, next }
    let clip: Clip
    let turn: Turn
    let mine: Bool
    let state: Stage
    let hidden: Bool
    let sounds: Bool
    let notes: Bool
    let onTap: (Int) -> Void
    let onHold: (Word) -> Void
    @Environment(Player.self) private var player
    @AppStorage("lyricSize") private var lyricSize = 32.0
    @AppStorage("lyricFont") private var lyricFont = LyricFont.standard

    var body: some View {
        let size = lyricSize * 0.66
        let role = clip.role(turn.who)
        VStack(alignment: mine ? .trailing : .leading, spacing: 5) {
            HStack(alignment: .bottom, spacing: 8) {
                if mine { Spacer(minLength: 34) } else { RoleBadge(clip: clip, role: role) }
                VStack(alignment: mine ? .trailing : .leading, spacing: 5) {
                    Text(mine ? "You · \(role?.name ?? "")" : role?.name ?? "").font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.7)).padding(.horizontal, 8)
                    VStack(alignment: .leading, spacing: size * 0.4) {
                        // With "sounds like" each line stands alone. Without it the turn reads as one message.
                        if sounds, !hidden { ForEach(Array(turn.lines), id: \.self) { row([$0], size) } } else { row(Array(turn.lines), size) }
                    }
                    .padding(.horizontal, 15).padding(.vertical, 11)
                    .background(mine ? AnyShapeStyle(Color(red: 0.04, green: 0.42, blue: 0.95)) : AnyShapeStyle(.white.opacity(0.17)),
                                in: .rect(topLeadingRadius: 21, bottomLeadingRadius: mine ? 21 : 6, bottomTrailingRadius: mine ? 6 : 21, topTrailingRadius: 21, style: .continuous))
                }
                if !mine { Spacer(minLength: 34) }
            }
            if notes { note.padding(mine ? .leading : .trailing, 34).padding(.leading, mine ? 0 : 40) }
        }
        .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
        .opacity(state == .now ? 1 : 0.75)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(mine ? "Your line" : "Line of \(role?.name ?? "")")
    }

    private struct Spoken: Identifiable { let id: String; let line: Int; let word: Word }

    private func row(_ lines: [Int], _ size: Double) -> some View {
        // The first word of each line has the ID that the chat scrolls to.
        let words = lines.flatMap { i in clip.lines[i].words.enumerated().map { Spoken(id: $0 == 0 ? "line \(i)" : "line \(i) word \($0)", line: i, word: $1) } }
        return VStack(alignment: .leading, spacing: 3) {
            TimelineView(.animation(paused: state != .now || !player.isPlaying)) { _ in
                let _ = player.seekCount
                let now = state == .now ? player.time : state == .past ? .infinity : -1
                FlowLayout(spacing: size * 0.27, rowSpacing: size * 0.18, hugs: true) {
                    ForEach(words) { w in
                        WordView(word: hidden ? w.word.masked : w.word, fill: w.word.progress(at: now),
                                 font: .system(size: size, weight: .semibold, design: lyricFont.design), marked: false, faded: false, rest: state == .now ? 0.6 : 0.85,
                                 onTap: { onTap(w.line) }, onHold: { _ in onHold(w.word) })
                            .id(w.id)
                    }
                }
            }
            if sounds, !hidden, let i = lines.first, let text = clip.lines[i].sounds {
                Text(soundsText(text)).font(.system(size: size * 0.72, design: .rounded)).foregroundStyle(.white.opacity(0.88)).fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel("Sounds like \(text.replacingOccurrences(of: "**", with: ""))")
            }
        }
        .contentShape(.rect)
        .onTapGesture { if let i = lines.first { onTap(i) } }
    }

    /// The tone and the hidden meaning of the line that is spoken now.
    @ViewBuilder private var note: some View {
        let i = state == .now ? min(max(player.activeLine ?? turn.lines.lowerBound, turn.lines.lowerBound), turn.lines.upperBound) : state == .past ? turn.lines.upperBound : turn.lines.lowerBound
        let line = clip.lines[i]
        if line.tone != nil || line.means != nil {
            VStack(alignment: .leading, spacing: 3) {
                if let tone = line.tone { Label(tone, systemImage: "theatermasks.fill").font(.footnote.weight(.semibold)) }
                if let means = line.means { Label(means, systemImage: "lightbulb").font(.footnote) }
            }
            .foregroundStyle(.white.opacity(0.92)).fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 8).transition(.opacity)
        }
    }
}

extension Word {
    /// "gentleman." becomes "g________.", the memory aid that actors use.
    var masked: Word {
        var seen = false
        let text = String(t.map { c in
            guard c.isLetter || c.isNumber else { return c }
            defer { seen = true }
            return seen ? "_" : c
        })
        return Word(t: text, s: s, e: e)
    }
}

struct RolePlayControls: View {
    let clip: Clip
    let play: RolePlay
    @Environment(Player.self) private var player
    @AppStorage("hideMyLines") private var hideMine = false
    @AppStorage("showNotes") private var showNotes = true
    @AppStorage("showSounds") private var showSounds = false

    var body: some View {
        VStack(spacing: 12) {
            if play.phase == .finished { finished } else { status; transport }
            options
        }
        .buttonStyle(PressStyle())
        .padding(.horizontal, 22).padding(.top, 8).padding(.bottom, 8)
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: play.phase)
    }

    /// Whose turn it is. While the scene waits, this is the button that continues.
    @ViewBuilder private var status: some View {
        let name = clip.role(play.turns[play.turn].who)?.name ?? "The speaker"
        switch play.phase {
        case .ready: Button { player.play() } label: { pill("Get ready. You speak first", "hourglass", on: false) }
        case .waiting:
            Button { player.play() } label: { pill("I said it. Continue", "checkmark", on: true) }
        case .mine: pill(player.playStyle == .together ? "Speak with \(name)" : "Your turn: speak", "mouth.fill", on: true)
        case .listen: pill("Listen to your line", "ear", on: false)
        default: pill("\(name) speaks", "speaker.wave.2.fill", on: false)
        }
    }

    private func pill(_ text: String, _ icon: String, on: Bool) -> some View {
        Label(text, systemImage: icon).font(.headline).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(on ? .black : .white)
            .padding(.horizontal, 20).frame(height: 46)
            .background(.white.opacity(on ? 1 : 0.16), in: .capsule)
            .accessibilityElement(children: .combine)
    }

    private var transport: some View {
        HStack(spacing: 0) {
            icon("arrow.counterclockwise", 25, "Start the scene again") { player.startScene() }
            icon("backward.end.fill", 27, "Back one turn") { player.rewindTurn() }
            icon(player.isPlaying ? "pause.fill" : "play.fill", 42, player.isPlaying ? "Pause" : "Play") { player.toggle() }
            icon("forward.end.fill", 27, "Next turn") { player.skipTurn() }
            icon("ear", 27, "Hear this line") { player.hear(turn: play.turn) }
        }
    }

    private func icon(_ name: String, _ size: CGFloat, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: name).font(.system(size: size)).contentTransition(.symbolEffect(.replace)).frame(maxWidth: .infinity, minHeight: 54) }
            .accessibilityLabel(label)
    }

    private var finished: some View {
        VStack(spacing: 12) {
            Text(play.rounds == 1 ? "Scene finished" : "Scene finished \(play.rounds) times").font(.title3.bold())
            HStack(spacing: 10) {
                Button { player.startScene() } label: { pill("Again", "arrow.counterclockwise", on: true) }
                ForEach(clip.cast.filter { $0.id != play.mine }.prefix(2)) { role in
                    Button { player.startRolePlay(as: role.id) } label: { pill("Be \(role.name)", "arrow.left.arrow.right", on: false) }
                }
            }
        }
        .padding(.vertical, 10)
    }

    private var options: some View {
        HStack(alignment: .top, spacing: 0) {
            Menu {
                Picker("On my lines", selection: Binding(get: { player.playStyle }, set: { player.playStyle = $0 })) {
                    ForEach(PlayStyle.allCases) { Label($0.label, systemImage: $0.icon).tag($0) }
                }
                Picker("My part", selection: Binding(get: { play.mine }, set: { player.startRolePlay(as: $0) })) {
                    ForEach(clip.cast) { Text($0.name).tag($0.id) }
                }
            } label: { option(player.playStyle.label, player.playStyle.icon, on: false) }
                .accessibilityLabel("On my lines: \(player.playStyle.label)")
            toggle("Wait", "hand.raised", player.waitForMe, "Wait for me after my lines") { player.waitForMe.toggle() }
            toggle("Hide", "eye.slash", hideMine, "Hide my words") { hideMine.toggle() }
            toggle("Tone", "theatermasks", showNotes, "Show tone and meaning") { showNotes.toggle() }
            if clip.hasSounds { toggle("Sounds", "character.phonetic", showSounds, "Show how each line sounds") { showSounds.toggle() } }
        }
    }

    private func toggle(_ text: String, _ name: String, _ on: Bool, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { option(text, name, on: on) }.accessibilityLabel(label).accessibilityValue(on ? "On" : "Off")
    }

    private func option(_ text: String, _ name: String, on: Bool) -> some View {
        VStack(spacing: 3) {
            Image(systemName: name).font(.system(size: 17, weight: .semibold)).frame(width: 44, height: 32)
                .foregroundStyle(on ? .black : .white).background(.white.opacity(on ? 0.95 : 0.12), in: .rect(cornerRadius: 10, style: .continuous))
            Text(text).font(.caption2.weight(.medium)).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(.white.opacity(0.85))
        }
        .frame(maxWidth: .infinity).contentShape(.rect)
    }
}

/// The episode, the people, the tone and the hidden meaning of each line, and then the accent.
struct ClipInfoSheet: View {
    let clip: Clip
    var offersSettings = false
    /// Opened from a role-play, so the role-play settings come first.
    var scene = false
    var choosePart: ((String) -> Void)?
    @Environment(Player.self) private var player

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                if offersSettings { SettingsButton(scene: scene) }
                PictureStrip(clip: clip, images: player.pictures)
                if let scene = clip.scene { about(scene) }
                if !clip.cast.isEmpty { people }
                if clip.lines.contains(where: { $0.tone != nil || $0.means != nil }) { script }
                if let accent = clip.accentInfo { AccentDetails(accent: accent) }
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(24).padding(.top, 8)
        }
        .opensFaces()
        .presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
    }

    private func about(_ scene: SceneInfo) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                if !scene.label.isEmpty { Text(scene.label).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary) }
                if let title = scene.title { Text("“\(title)”").font(.title.bold()) }
                if let place = scene.place { Label(place, systemImage: "mappin.and.ellipse").font(.subheadline).foregroundStyle(.secondary) }
            }
            part("What happened before", scene.before)
            part("What happens now", scene.situation)
            part("The tone", scene.tone)
        }
    }

    private var people: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("The people").font(.title2.bold())
            ForEach(clip.cast) { role in
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 12) {
                        RoleBadge(clip: clip, role: role, size: 40)
                        VStack(alignment: .leading) {
                            Text(role.name).font(.headline)
                            if let about = role.about { Text(about).font(.subheadline).foregroundStyle(.secondary) }
                        }
                    }
                    part("Feels", role.feels)
                    part("Wants", role.wants)
                    part("How to speak like \(role.name)", role.speaks)
                    if let choosePart {
                        if player.rolePlay?.mine == role.id { Label("This is your part", systemImage: "checkmark").font(.subheadline.weight(.semibold)).foregroundStyle(.cyan) }
                        else { Button { choosePart(role.id) } label: { Text("Be \(role.name)").font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 28) }.buttonStyle(.glass) }
                    }
                }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading).background(.white.opacity(0.07), in: .rect(cornerRadius: 20, style: .continuous))
            }
        }
    }

    private var script: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("What they really mean").font(.title2.bold())
            ForEach(clip.lines.indices, id: \.self) { i in
                let line = clip.lines[i]
                if line.tone != nil || line.means != nil {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(clip.role(line.who).map { "\($0.name): " } ?? "")\(line.text)").font(.body.weight(.semibold))
                        if let tone = line.tone { Label(tone, systemImage: "theatermasks").font(.subheadline) }
                        if let means = line.means { Label(means, systemImage: "lightbulb").font(.subheadline).foregroundStyle(.secondary) }
                    }
                }
            }
            Text("The notes on tone and meaning are one reading of the scene. They do not come from its writers.").font(.footnote).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private func part(_ title: String, _ text: String?) -> some View {
        if let text {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                Text(text).font(.body)
            }
        }
    }
}
