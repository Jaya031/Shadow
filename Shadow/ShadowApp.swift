import SwiftUI

@main
struct ShadowApp: App {
    @State private var library = Self.makeLibrary()
    @State private var player = Player.shared
    @Environment(\.scenePhase) private var phase

    /// Screen tests use their own folder and settings, so they never touch real clips. Not in the release app.
    private static func makeLibrary() -> Library {
        #if DEBUG
        let environment = ProcessInfo.processInfo.environment
        if let name = environment["SHADOW_TEST_FOLDER"] {
            let root = URL.temporaryDirectory.appending(path: name)
            if environment["SHADOW_TEST_FRESH"] != nil {
                try? FileManager.default.removeItem(at: root)
                if let id = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: id) }
            }
            return Library(root: root)
        }
        #endif
        return Library()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(library)
                .environment(player)
                .preferredColorScheme(.dark)
                .task {
                    await library.addExampleOnce()
                    await library.importDropped()
                    player.restoreLast(from: library)
                }
                .onOpenURL { url in
                    Task {
                        let added = await library.importFiles([url])
                        if let first = added.first { player.load(first, from: library, autoplay: false) }
                    }
                }
                .onChange(of: phase) { _, new in
                    if new == .active { Task { await library.importDropped() } }
                }
        }
    }
}
