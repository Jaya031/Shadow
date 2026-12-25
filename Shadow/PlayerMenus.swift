import SwiftUI

/// The two dropdowns below the title. Every tool that is not a play button is in here, with a name beside its icon.
/// They are popovers because an iOS menu cannot hold a slider, and would block the swipe that closes the player.
struct PlayerMenus: View {
    let clip: Clip
    let picking: Bool
    let startPicking: () -> Void
    let startRolePlay: () -> Void
    let openSettings: () -> Void
    @Environment(Player.self) private var player
    @State private var open: Panel?
    /// Runs when the dropdown is gone, because iOS cannot open a second screen before that.
    @State private var next: (() -> Void)?

    private enum Panel { case practice, options }

    var body: some View {
        HStack(spacing: 10) {
            chip("Practice", "mouth", .practice, on: picking || player.chunk != nil || player.repeatedLine != nil)
                .popover(isPresented: shown(.practice)) { panel { PracticePanel(clip: clip, startPicking: { close(startPicking) }, startRolePlay: { close(startRolePlay) }, done: { close() }) } }
            chip("Options", "slider.horizontal.3", .options, on: false)
                .popover(isPresented: shown(.options)) { panel { OptionsPanel(clip: clip, openSettings: { close(openSettings) }) } }
        }
    }

    private func close(_ action: (() -> Void)? = nil) {
        next = action
        open = nil
    }

    private func shown(_ panel: Panel) -> Binding<Bool> {
        Binding { open == panel } set: { if !$0, open == panel { open = nil } }
    }

    private func chip(_ title: String, _ icon: String, _ panel: Panel, on: Bool) -> some View {
        Button { open = panel } label: {
            HStack(spacing: 7) {
                Image(systemName: icon)
                Text(title).lineLimit(1).minimumScaleFactor(0.7)
                Image(systemName: "chevron.down").font(.caption2.weight(.bold)).opacity(0.7)
            }
            .font(.subheadline.weight(.semibold)).foregroundStyle(on ? .black : .white)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(.white.opacity(on ? 0.95 : 0.13), in: .capsule).contentShape(.capsule)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(title)
        .accessibilityValue(on ? "On" : "")
    }

    private func panel(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0, content: content)
            .padding(.vertical, 8).frame(width: 300)
            .foregroundStyle(.primary).buttonStyle(.plain).tint(.cyan)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .presentationCompactAdaptation(.popover)
            .onDisappear {
                next?()
                next = nil
            }
    }
}

private struct PanelRow: View {
    let title: String
    let note: String
    let icon: String
    var on = false

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon).font(.title3).frame(width: 30).foregroundStyle(.cyan)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.body.weight(.semibold))
                if !note.isEmpty { Text(note).font(.footnote).foregroundStyle(.secondary) }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if on { Image(systemName: "checkmark").font(.body.weight(.semibold)).foregroundStyle(.cyan) }
        }
        .padding(.horizontal, 18).padding(.vertical, 10).frame(minHeight: 52).contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityHint(note)
    }
}

private struct PracticePanel: View {
    let clip: Clip
    let startPicking: () -> Void
    let startRolePlay: () -> Void
    let done: () -> Void
    @Environment(Player.self) private var player
    @Environment(Library.self) private var library

    var body: some View {
        if clip.lines.isEmpty {
            Text("This clip has no lyrics, so there is nothing to select.").font(.subheadline).foregroundStyle(.secondary).padding(18)
        } else {
            let repeating = player.repeatedLine != nil
            Button {
                player.toggleRepeat()
                if player.repeatedLine != nil, !player.isPlaying { player.play() }
                done()
            } label: { PanelRow(title: "Repeat this line", note: "It plays again and again", icon: "repeat.1", on: repeating) }
                .accessibilityValue(repeating ? "On" : "Off")
            Button(action: startPicking) { PanelRow(title: "Practise a chunk", note: "Choose a few words to repeat", icon: "scissors") }
            if clip.canRolePlay {
                Button(action: startRolePlay) { PanelRow(title: "Role-play", note: "Be one person in the scene", icon: "bubble.left.and.bubble.right") }
            }
            let saved = library.chunks[clip.id] ?? []
            if !saved.isEmpty {
                Divider().padding(.vertical, 6)
                Text("Saved chunks").font(.footnote.weight(.semibold)).foregroundStyle(.secondary).padding(.horizontal, 18).padding(.vertical, 4)
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(saved) { part in
                            Button { player.practise(part); done() } label: { PanelRow(title: part.text, note: "", icon: "bookmark") }
                        }
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: min(Double(saved.count) * 52, 182))
            }
        }
    }
}

private struct OptionsPanel: View {
    let clip: Clip
    let openSettings: () -> Void
    @Environment(Player.self) private var player
    @AppStorage("showSounds") private var showSounds = false

    var body: some View {
        @Bindable var player = player
        Toggle(isOn: $showSounds) {
            PanelRow(title: "Pronunciation", note: clip.hasSounds ? "How each line sounds" : "This clip has no pronunciation text", icon: "character.phonetic").padding(.trailing, -18)
        }
        .padding(.trailing, 18).disabled(!clip.hasSounds).opacity(clip.hasSounds ? 1 : 0.5)
        .accessibilityLabel("Pronunciation")
        VStack(spacing: 0) {
            PanelRow(title: "Voice volume", note: "\(Int((player.voiceLevel * 100).rounded())) percent", icon: "person.wave.2").accessibilityHidden(true)
            Slider(value: $player.voiceLevel, in: 0...1) { Text("Voice volume") }.padding(.leading, 62).padding(.trailing, 18).padding(.bottom, 8)
        }
        PanelRow(title: "Audio output", note: "AirPods or iPhone speaker", icon: "airplay.audio").accessibilityHidden(true)
            .overlay { RoutePicker().accessibilityLabel("Audio output") }   // Apple's own button, invisible on top of the row
        Divider().padding(.vertical, 6)
        Button(action: openSettings) { PanelRow(title: "All settings", note: "AirPods, lyrics, practice", icon: "gearshape") }
    }
}
