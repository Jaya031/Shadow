import SwiftUI

/// Places words like text: left to right, then a new row.
struct FlowLayout: Layout {
    var spacing: CGFloat
    var rowSpacing: CGFloat
    /// Takes only the width of the text, for a chat bubble.
    var hugs = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let placed = arrange(subviews, width: width)
        return CGSize(width: width.isFinite && !hugs ? width : placed.size.width, height: placed.size.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, point) in zip(subviews, arrange(subviews, width: bounds.width).points) {
            view.place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: .unspecified)
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> (points: [CGPoint], size: CGSize) {
        var points: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let s = view.sizeThatFits(.unspecified)
            if x > 0, x + s.width > width + 0.5 { x = 0; y += row + rowSpacing; row = 0 }   // iOS can round the width down a little
            points.append(CGPoint(x: x, y: y))
            x += s.width + spacing
            row = max(row, s.height)
            widest = max(widest, x - spacing)
        }
        return (points, CGSize(width: widest, height: y + row))
    }
}

enum LyricFont: String, CaseIterable, Identifiable {
    case standard, rounded, serif
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
    var design: Font.Design { self == .rounded ? .rounded : self == .serif ? .serif : .default }
}

struct LyricsView: View {
    let clip: Clip
    /// Selection of a chunk: a tap on a word picks it.
    let picking: Bool
    let firstPick: Word?
    let onPick: (Word) -> Void
    let onHold: (Word) -> Void
    @Environment(Player.self) private var player
    @AppStorage("lyricSize") private var lyricSize = 32.0
    @AppStorage("lyricFont") private var lyricFont = LyricFont.standard
    @AppStorage("lyricBlur") private var lyricBlur = true
    @AppStorage("wordFill") private var wordFill = true
    @AppStorage("showSounds") private var showSounds = false
    @State private var browsing = false
    @State private var resumeTask: Task<Void, Never>?

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: lyricSize * 0.85) {
                    ForEach(clip.lines.indices, id: \.self) { i in
                        LineView(line: clip.lines[i], distance: i - (player.activeLine ?? 0), active: i == player.activeLine,
                                 repeated: i == player.repeatedLine, sharp: browsing || picking || !lyricBlur, wordFill: wordFill, sounds: showSounds ? clip.lines[i].sounds : nil,
                                 font: .system(size: lyricSize, weight: .bold, design: lyricFont.design), size: lyricSize,
                                 chunk: player.chunk, firstPick: firstPick, picking: picking,
                                 onTap: { word in
                                     if !picking { tap(i, proxy) } else if let word { onPick(word) }
                                 }, onHold: onHold)
                            .id(i)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 40)
                .padding(.bottom, 360)
            }
            .animation(.easeInOut(duration: 0.3), value: showSounds)
            .scrollIndicators(.hidden)
            .mask {
                LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.06),
                                       .init(color: .black, location: 0.86), .init(color: .clear, location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
            .onScrollPhaseChange { _, phase in
                if phase == .interacting { startBrowsing() } else if phase == .idle, browsing { resumeSoon(proxy) }
            }
            .onChange(of: player.activeLine) { if !browsing, !picking { follow(proxy) } }
            .onChange(of: showSounds) { follow(proxy) }
            .onAppear { proxy.scrollTo(player.activeLine ?? 0, anchor: Self.anchor) }
        }
    }

    /// The active line rests about a quarter of the way down, as in Apple Music.
    private static let anchor = UnitPoint(x: 0, y: 0.22)

    private func follow(_ proxy: ScrollViewProxy) {
        withAnimation(.spring(response: 0.65, dampingFraction: 0.86)) { proxy.scrollTo(player.activeLine ?? 0, anchor: Self.anchor) }
    }

    private func tap(_ i: Int, _ proxy: ScrollViewProxy) {
        resumeTask?.cancel()
        withAnimation(.easeOut(duration: 0.25)) { browsing = false }
        player.go(toLine: i)
        follow(proxy)
        if !player.isPlaying { player.play() }
    }

    private func startBrowsing() {
        resumeTask?.cancel()
        withAnimation(.easeOut(duration: 0.25)) { browsing = true }
    }

    private func resumeSoon(_ proxy: ScrollViewProxy) {
        resumeTask?.cancel()
        resumeTask = Task {
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.4)) { browsing = false }
            if player.isPlaying, !picking { follow(proxy) }
        }
    }
}

struct LineView: View {
    let line: Line
    let distance: Int
    let active: Bool
    let repeated: Bool
    let sharp: Bool
    let wordFill: Bool
    let sounds: String?
    let font: Font
    let size: Double
    let chunk: Chunk?
    let firstPick: Word?
    let picking: Bool
    let onTap: (Word?) -> Void
    let onHold: (Word) -> Void
    @Environment(Player.self) private var player

    var body: some View {
        VStack(alignment: .leading, spacing: size * 0.22) {
            words
            if let sounds {
                Text(soundsText(sounds)).font(.system(size: size * 0.58, weight: .regular, design: .rounded))
                    .foregroundStyle(.white.opacity(active ? 0.92 : 0.5))
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(.opacity)
                    .accessibilityLabel("Sounds like \(sounds.replacingOccurrences(of: "**", with: ""))")
            }
        }
        .padding(.leading, repeated ? 14 : 0)
        .overlay(alignment: .leading) {
            if repeated { Capsule().fill(.white).frame(width: 4).accessibilityLabel("This line repeats") }
        }
        .opacity(active || sharp ? 1 : 0.8)
        .blur(radius: active || sharp ? 0 : min(4, Double(abs(distance)) * 0.9))
        .scaleEffect(active ? 1 : 0.96, anchor: .leading)
        .animation(.spring(response: 0.5, dampingFraction: 0.85), value: active)
        .animation(.spring(response: 0.5, dampingFraction: 0.85), value: distance)
        .animation(.easeOut(duration: 0.2), value: repeated)
        .contentShape(.rect)
        .onTapGesture { onTap(nil) }
    }

    private var words: some View {
        // Only the active line redraws on every frame. The others stay still.
        TimelineView(.animation(paused: !active || !player.isPlaying || !wordFill)) { _ in
            let _ = player.seekCount
            let now = active ? player.time : -1
            FlowLayout(spacing: size * 0.25, rowSpacing: size * 0.12) {
                ForEach(line.words.indices, id: \.self) { i in
                    WordView(word: line.words[i], fill: wordFill ? line.words[i].progress(at: now) : (active ? 1 : 0), font: font,
                             marked: chunk?.contains(line.words[i]) == true || firstPick == line.words[i],
                             faded: chunk != nil && !picking && chunk?.contains(line.words[i]) == false,
                             onTap: { onTap(line.words[i]) }, onHold: onHold)
                }
            }
        }
    }
}

struct WordView: View {
    let word: Word
    let fill: Double
    let font: Font
    let marked: Bool
    let faded: Bool
    /// Brightness before the word is spoken.
    var rest = 0.42
    let onTap: () -> Void
    let onHold: (Word) -> Void
    @State private var pressed = false

    var body: some View {
        let text = Text(word.t).font(font).fixedSize()
        text
            .foregroundStyle(.white.opacity(rest))
            .overlay {
                if fill > 0 {
                    text.foregroundStyle(.white).mask {
                        // A soft edge moves from left to right across the word.
                        LinearGradient(stops: [.init(color: .black, location: max(0, fill * 1.25 - 0.25)),
                                               .init(color: .clear, location: min(1, fill * 1.25))],
                                       startPoint: .leading, endPoint: .trailing)
                            .opacity(fill >= 1 ? 0 : 1)
                            .overlay { if fill >= 1 { Color.black } }
                    }
                    .accessibilityHidden(true)
                }
            }
            .offset(y: -1.5 * fill)
            .background {
                RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.white.opacity(pressed || marked ? 0.22 : 0)).padding(-5)
            }
            .opacity(faded ? 0.45 : 1)
            .scaleEffect(pressed ? 1.06 : 1)
            .animation(.easeOut(duration: 0.18), value: pressed)
            // Short words such as "I" are narrow, so the touch area is larger than the text.
            .contentShape([.interaction, .accessibility], Rectangle().inset(by: -6))
            .onTapGesture(perform: onTap)
            .onLongPressGesture(minimumDuration: 0.35) { onHold(word) } onPressingChanged: { pressed = $0 }
            .accessibilityLabel(word.t)
            .accessibilityHint("Tap to play this line. Touch and hold for the meaning.")
            .accessibilityAction(named: "Look up") { onHold(word) }
    }
}
