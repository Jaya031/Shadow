import Observation
import SwiftUI
import UniformTypeIdentifiers

/// Sheets and dialogs that any screen can open.
@MainActor @Observable
final class Router {
    var showPlayer = false
    var showRolePlay = false
    var showSettings = false
    var importing = false
    var editing: Clip?
    var deleting: Clip?
    var accent: Accent?
    var shared: SharedFile?
    var namingPlaylist = false
    var clipForNewPlaylist: Clip?

    struct SharedFile: Identifiable { let id = UUID(); let url: URL }

    func newPlaylist(with clip: Clip? = nil) {
        clipForNewPlaylist = clip
        namingPlaylist = true
    }
}

struct RootView: View {
    @Environment(Library.self) private var library
    @Environment(Player.self) private var player
    @State private var router = Router()
    @State private var newName = ""

    private static let importTypes: [UTType] = [.shadowClip, .audio, .mpeg4Movie] + Library.subtitleTypes.compactMap { UTType(filenameExtension: $0) }

    var body: some View {
        @Bindable var router = router
        // Read here, not in the bar: iOS does not always redraw the bar when only the player changes.
        let bar = MiniPlayer(clip: player.clip, playing: player.isPlaying, step: Int(player.remoteSkip))
        TabView {
            Tab("Home", systemImage: "house.fill") { HomeView() }
            Tab("Library", systemImage: "square.stack.fill") { LibraryView() }
            Tab(role: .search) { SearchView() }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .tabViewBottomAccessory { bar }
        .tint(.cyan)
        .environment(router)
        .fileImporter(isPresented: $router.importing, allowedContentTypes: Self.importTypes, allowsMultipleSelection: true) { result in
            switch result {
            case .success(let urls): Task { await library.importFiles(urls) }
            case .failure(let error): library.message = error.localizedDescription
            }
        }
        .fullScreenCover(isPresented: $router.showPlayer) { PlayerView() }
        .fullScreenCover(isPresented: $router.showRolePlay) { RolePlayView() }
        .sheet(isPresented: $router.showSettings) { SettingsView() }
        .sheet(item: $router.shared) { ShareSheet(url: $0.url).presentationDetents([.medium, .large]) }
        .sheet(item: $router.accent) { AccentSheet(accent: $0) }
        .sheet(item: $router.editing) { EditClipView(clip: $0) }
        .alert("New Playlist", isPresented: $router.namingPlaylist) {
            TextField("Name", text: $newName)
            Button("Create") { library.addPlaylist(newName, with: router.clipForNewPlaylist); newName = "" }
            Button("Cancel", role: .cancel) { newName = "" }
        }
        .alert("Import problem", isPresented: Binding(get: { library.message != nil }, set: { if !$0 { library.message = nil } })) {
            Button("OK") {}
        } message: { Text(library.message ?? "") }
        .confirmationDialog("Delete “\(router.deleting?.title ?? "")”?",
                            isPresented: Binding(get: { router.deleting != nil }, set: { if !$0 { router.deleting = nil } }),
                            titleVisibility: .visible, presenting: router.deleting) { clip in
            Button("Delete clip", role: .destructive) {
                if player.clip?.id == clip.id { player.unload() }
                library.delete(clip)
            }
        } message: { _ in Text("This removes the audio, the lyrics and the saved chunks from the app.") }
    }
}

struct MiniPlayer: View {
    let clip: Clip?
    let playing: Bool
    let step: Int
    @Environment(Player.self) private var player
    @Environment(Router.self) private var router

    var body: some View {
        HStack(spacing: 10) {
            Button { if clip != nil { router.showPlayer = true } } label: {
                HStack(spacing: 10) {
                    if let clip {
                        ArtworkTile(clip: clip, image: player.artwork, size: 32)
                        Text(clip.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                    } else {
                        Image(systemName: "waveform").frame(width: 32, height: 32)
                        Text("Not playing").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .accessibilityLabel(clip.map { "Open player, \($0.title)" } ?? "Not playing")
            Button { player.toggle() } label: { Image(systemName: playing ? "pause.fill" : "play.fill").font(.title3).frame(width: 40, height: 40) }
                .accessibilityLabel(playing ? "Pause" : "Play").disabled(clip == nil)
            Button { player.skip(player.remoteSkip) } label: { Image(systemName: "goforward.\(step)").font(.title3).frame(width: 40, height: 40) }
                .accessibilityLabel("Forward \(step) seconds").disabled(clip == nil)
        }
        .buttonStyle(.plain)
        .padding(.leading, 14).padding(.trailing, 8)
        // The tab bar accessory keeps old labels and icons, so it must redraw for every value it shows.
        // Keep this ID on the whole bar. It logs "AttributeGraph: cycle detected", but IDs on the single buttons left "Not playing" on the screen.
        .id("\(clip?.id ?? "") \(clip?.title ?? "") \(playing) \(step)")
    }
}

struct EditClipView: View {
    @State var clip: Clip
    @Environment(Library.self) private var library
    @Environment(Player.self) private var player
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Clip") {
                    TextField("Title", text: $clip.title)
                    TextField("Speaker", text: $clip.speaker)
                }
                Section("Accent") {
                    Picker("Accent", selection: Binding(get: { clip.accentInfo?.id ?? "" }, set: { clip.accent = $0 })) {
                        Text("Not set").tag("")
                        ForEach(options) { Text("\($0.flag) \($0.name)").tag($0.id) }
                    }
                    .pickerStyle(.navigationLink)
                }
            }
            .navigationTitle("Clip details").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        do { try library.update(clip); player.refresh(clip); dismiss() } catch { library.message = error.localizedDescription; dismiss() }
                    }
                    .disabled(clip.title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    /// Includes an accent that is not in the list, so a custom name is not lost.
    private var options: [Accent] {
        guard let own = clip.accentInfo, !Accent.all.contains(where: { $0.id == own.id }) else { return Accent.all }
        return [own] + Accent.all
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: [url], applicationActivities: nil) }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
