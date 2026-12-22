import AppIntents

// Siri phrases. AirPods have no spare press for speed, so "Siri, slower in Shadow" does it without the screen.

struct SlowerIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Play Slower"
    @MainActor func perform() async throws -> some IntentResult { Player.shared.perform(.slower); return .result() }
}
struct FasterIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Play Faster"
    @MainActor func perform() async throws -> some IntentResult { Player.shared.perform(.faster); return .result() }
}
struct NormalSpeedIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Normal Speed"
    @MainActor func perform() async throws -> some IntentResult { Player.shared.setSpeed(1); return .result() }
}
struct RepeatLineIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Repeat Line"
    @MainActor func perform() async throws -> some IntentResult { Player.shared.toggleRepeat(); return .result() }
}

struct ShadowShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: SlowerIntent(), phrases: ["Slower in \(.applicationName)", "Slow down \(.applicationName)"],
                    shortTitle: "Slower", systemImageName: "tortoise.fill")
        AppShortcut(intent: FasterIntent(), phrases: ["Faster in \(.applicationName)", "Speed up \(.applicationName)"],
                    shortTitle: "Faster", systemImageName: "hare.fill")
        AppShortcut(intent: NormalSpeedIntent(), phrases: ["Normal speed in \(.applicationName)"],
                    shortTitle: "Normal speed", systemImageName: "gauge.with.dots.needle.50percent")
        AppShortcut(intent: RepeatLineIntent(), phrases: ["Repeat line in \(.applicationName)", "Repeat this line in \(.applicationName)"],
                    shortTitle: "Repeat line", systemImageName: "repeat.1")
    }
}
