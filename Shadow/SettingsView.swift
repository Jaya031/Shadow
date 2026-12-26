import SwiftUI

struct SettingsView: View {
    /// Opened from a role-play: its settings come first.
    var scene = false
    @Environment(Player.self) private var player
    @Environment(\.dismiss) private var dismiss
    @AppStorage("lyricSize") private var lyricSize = 32.0
    @AppStorage("lyricFont") private var lyricFont = LyricFont.standard
    @AppStorage("lyricBlur") private var lyricBlur = true
    @AppStorage("wordFill") private var wordFill = true
    @AppStorage("movingBackground") private var movingBackground = true
    @AppStorage("pauseOnLookup") private var pauseOnLookup = true
    @AppStorage("keepAwake") private var keepAwake = true
    @AppStorage("showSounds") private var showSounds = false
    @AppStorage("hideMyLines") private var hideMyLines = false
    @AppStorage("showNotes") private var showNotes = true
    @State private var confirmReset = false

    var body: some View {
        @Bindable var player = player
        NavigationStack {
            Form {
                if scene { rolePlay; practice } else { practice; rolePlay }

                Section {
                    Toggle("Skip buttons", isOn: $player.skipButtonsOnLockScreen)
                } header: { Text("Lock Screen") } footer: {
                    Text("Shows \(Int(player.remoteSkip))-second buttons in place of the arrows. If an AirPods press then stops working, turn this off.")
                }

                Section("Lyrics") {
                    LabeledContent("Text size") {
                        Slider(value: $lyricSize, in: 22...44, step: 2) { Text("Text size") }.frame(width: 190)
                    }
                    Picker("Font", selection: $lyricFont) { ForEach(LyricFont.allCases) { Text($0.label).tag($0) } }
                    Text("The rain never stopped").font(.system(size: lyricSize, weight: .bold, design: lyricFont.design))
                        .lineLimit(1).minimumScaleFactor(0.5).accessibilityHidden(true)
                    Toggle("Show “sounds like” under each line", isOn: $showSounds)
                    Toggle("Fill words with the voice", isOn: $wordFill)
                    Toggle("Blur other lines", isOn: $lyricBlur)
                    Toggle("Moving background", isOn: $movingBackground)
                }

                Section("General") {
                    Toggle("Pause when I look up a word", isOn: $pauseOnLookup)
                    Toggle("Keep the screen on while playing", isOn: $keepAwake)
                }

                Section {
                    Text("“Next line in Shadow”\n“Go back in Shadow”\n“Repeat line in Shadow”\n“Start again in Shadow”\n“Slower in Shadow”\n“Faster in Shadow”\n“Normal speed in Shadow”")
                } header: { Text("Siri shortcuts") } footer: { Text("They work in the player and in a role-play. You can also find them in the Shortcuts app.") }

                Section {
                    Button("Reset all settings", role: .destructive) { confirmReset = true }
                        .confirmationDialog("Reset all settings?", isPresented: $confirmReset, titleVisibility: .visible) {
                            Button("Reset", role: .destructive, action: reset)
                        } message: { Text("Your clips stay in the app.") }
                }
            }
            .navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .tint(.cyan)
    }

    @ViewBuilder private var practice: some View {
        @Bindable var player = player
        Section {
            Picker("Your turn", selection: $player.yourTurn) {
                Text("Off").tag(0.0)
                Text("Same time as the speaker").tag(1.0)
                Text("1.5 times as long").tag(1.5)
                Text("Twice as long").tag(2.0)
            }
            Stepper(value: $player.lineRepeats, in: 1...5) {
                LabeledContent("Hear each line", value: player.lineRepeats == 1 ? "Once" : "\(player.lineRepeats) times")
            }
            Picker("When a clip ends", selection: $player.endAction) { ForEach(EndAction.allCases) { Text($0.label).tag($0) } }
        } header: { Text("Player") } footer: {
            Text("“Your turn” plays each line again without sound, so you can say it while the words move. A playlist always continues to its next clip.")
        }

        Section {
            LabeledContent("Skip length") {
                Picker("Skip length", selection: $player.remoteSkip) { Text("5 s").tag(5.0); Text("10 s").tag(10.0) }
                    .pickerStyle(.segmented).labelsHidden().frame(width: 140)
            }
            Picker("Double press", selection: $player.doublePress) { ForEach(PressAction.allCases) { Text($0.label).tag($0) } }
            Picker("Triple press", selection: $player.triplePress) { ForEach(PressAction.allCases) { Text($0.label).tag($0) } }
            LabeledContent("Last command", value: player.lastRemoteCommand)
        } header: { Text("AirPods shortcuts in the player") } footer: {
            Text("A single press plays or pauses. Press your AirPods, then read “Last command” to see what the iPhone sent.")
        }
    }

    @ViewBuilder private var rolePlay: some View {
        @Bindable var player = player
        Section {
            Picker("On my lines", selection: $player.playStyle) { ForEach(PlayStyle.allCases) { Text($0.label).tag($0) } }
            Picker("Time for my lines", selection: $player.myPace) {
                Text("Same as the actor").tag(1.0)
                Text("A little more").tag(1.25)
                Text("1.5 times as long").tag(1.5)
                Text("Twice as long").tag(2.0)
            }
            Toggle("Wait for me after my lines", isOn: $player.waitForMe)
            Toggle("Hide my words", isOn: $hideMyLines)
            Toggle("Show tone and meaning", isOn: $showNotes)
            if scene { Toggle("Show pronunciation", isOn: $showSounds) }
        } header: { Text("Role-play") } footer: { Text(player.playStyle.detail) }

        Section {
            Picker("Double press", selection: $player.sceneDoublePress) { ForEach(SceneAction.allCases) { Text($0.label).tag($0) } }
            Picker("Triple press", selection: $player.sceneTriplePress) { ForEach(SceneAction.allCases) { Text($0.label).tag($0) } }
        } header: { Text("AirPods shortcuts in a role-play") } footer: {
            Text("A single press plays, pauses or continues after your line.")
        }
    }

    private func reset() {
        player.resetSettings()
        lyricSize = 32; lyricFont = .standard; lyricBlur = true; wordFill = true; showSounds = false; hideMyLines = false; showNotes = true
        movingBackground = true; pauseOnLookup = true; keepAwake = true
    }
}
