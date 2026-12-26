import SwiftUI

struct LibraryView: View {
    @Environment(Library.self) private var library
    @Environment(Router.self) private var router
    @AppStorage("clipOrder") private var order = "Recently Added"

    private var sorted: [Clip] {
        switch order {
        case "Title": library.clips.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        case "Accent": library.clips.sorted { ($0.accentInfo?.name ?? "~", $0.title) < ($1.accentInfo?.name ?? "~", $1.title) }
        default: library.clips
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Playlists") {
                    ForEach(library.playlists) { playlist in
                        NavigationLink(value: playlist.id) {
                            HStack(spacing: 14) {
                                PlaylistCover(playlist: playlist, size: 48)
                                VStack(alignment: .leading) {
                                    Text(playlist.name).font(.body.weight(.semibold)).lineLimit(1)
                                    Text(clipCount(library.clips(in: playlist).count)).font(.subheadline).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    Button("New Playlist", systemImage: "plus") { router.newPlaylist() }
                }
                Section {
                    ForEach(sorted) { ClipRow(clip: $0) }
                } header: {
                    HStack {
                        Text("Clips")
                        Spacer()
                        Menu {
                            Picker("Sort by", selection: $order) { ForEach(["Recently Added", "Title", "Accent"], id: \.self) { Text($0) } }
                        } label: { Label(order, systemImage: "arrow.up.arrow.down").font(.subheadline) }
                    }
                }
            }
            .listStyle(.plain)
            .overlay { if library.clips.isEmpty && library.playlists.isEmpty { EmptyLibrary().background(.black) } }
            .navigationTitle("Library")
            .navigationDestination(for: UUID.self) { PlaylistView(id: $0) }
            .toolbar { MainToolbar() }
        }
    }
}

struct ClipRow: View {
    let clip: Clip
    var queue: [String] = []
    @Environment(Library.self) private var library
    @Environment(Player.self) private var player
    @Environment(Router.self) private var router

    var body: some View {
        HStack(spacing: 12) {
            Button {
                player.load(clip, from: library, queue: queue)
                router.showPlayer = true
            } label: {
                HStack(spacing: 14) {
                    ArtworkTile(clip: clip, image: library.artwork(clip), size: 54)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(clip.title).font(.body.weight(.semibold)).lineLimit(1)
                            .foregroundStyle(player.clip?.id == clip.id ? Color.cyan : .primary)
                        if let accent = clip.accentInfo {
                            Text("\(accent.flag) \(accent.name)\(accent.country.isEmpty || accent.country == accent.name ? "" : " · \(accent.country)")")
                                .font(.subheadline).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
                        }
                        if let label = clip.scene?.label, !label.isEmpty { Text(label).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                        if !clip.speaker.isEmpty { Text(clip.speaker).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                    }
                    Spacer(minLength: 0)
                    Text(timeText(clip.duration)).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                }
                .contentShape(.rect)
            }
            Menu { ClipMenu(clip: clip) } label: { Image(systemName: "ellipsis").foregroundStyle(.secondary).frame(width: 32, height: 44).contentShape(.rect) }
                .accessibilityLabel("More for \(clip.title)")
        }
        .buttonStyle(.plain)
        .contextMenu { ClipMenu(clip: clip) }
    }
}

struct ClipMenu: View {
    let clip: Clip
    @Environment(Library.self) private var library
    @Environment(Player.self) private var player
    @Environment(Router.self) private var router

    var body: some View {
        if clip.canRolePlay { Button("Role-play", systemImage: "bubble.left.and.bubble.right") { router.openRolePlay(clip, player: player, library: library) } }
        Menu("Add to a playlist", systemImage: "text.badge.plus") {
            Button("New Playlist", systemImage: "plus") { router.newPlaylist(with: clip) }
            ForEach(library.playlists) { playlist in Button(playlist.name) { library.add(clip, to: playlist) } }
        }
        if let accent = clip.accentInfo { Button("About this accent", systemImage: "info.circle") { router.accent = accent } }
        Button("Edit details", systemImage: "pencil") { router.editing = clip }
        Button("Export clip with lyrics", systemImage: "square.and.arrow.up") {
            do { router.shared = Router.SharedFile(url: try library.export(clip)) } catch { library.message = error.localizedDescription }
        }
        Button("Delete", systemImage: "trash", role: .destructive) { router.deleting = clip }
    }
}

struct PlaylistView: View {
    let id: UUID
    @Environment(Library.self) private var library
    @Environment(Player.self) private var player
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var renaming = false
    @State private var name = ""
    @State private var confirmDelete = false

    var body: some View {
        if let playlist = library.playlist(id) {
            let clips = library.clips(in: playlist)
            List {
                VStack(spacing: 14) {
                    PlaylistCover(playlist: playlist, size: 210)
                    Text(playlist.name).font(.title2.bold()).multilineTextAlignment(.center)
                    HStack(spacing: 12) {
                        big("Play", "play.fill") { play(clips) }
                        big("Shuffle", "shuffle") { play(clips.shuffled()) }
                    }
                    .disabled(clips.isEmpty)
                }
                .frame(maxWidth: .infinity).listRowSeparator(.hidden)
                ForEach(clips) { ClipRow(clip: $0, queue: clips.map(\.id)) }
                    .onDelete { at in
                        let gone = Set(at.map { clips[$0].id })
                        library.change(id) { $0.clipIDs.removeAll(where: gone.contains) }
                    }
                    .onMove { from, to in
                        var ids = clips.map(\.id)
                        ids.move(fromOffsets: from, toOffset: to)
                        library.change(id) { $0.clipIDs = ids }
                    }
                Menu {
                    ForEach(library.clips.filter { !playlist.clipIDs.contains($0.id) }) { clip in Button(clip.title) { library.add(clip, to: playlist) } }
                } label: { Label("Add a clip", systemImage: "plus").frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect) }
                    .disabled(library.clips.count == clips.count)
            }
            .listStyle(.plain)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { EditButton() }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu("More", systemImage: "ellipsis") {
                        Button("Rename", systemImage: "pencil") { name = playlist.name; renaming = true }
                        Button("Delete playlist", systemImage: "trash", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .alert("Rename playlist", isPresented: $renaming) {
                TextField("Name", text: $name)
                Button("Save") { let new = name.trimmingCharacters(in: .whitespaces); if !new.isEmpty { library.change(id) { $0.name = new } } }
                Button("Cancel", role: .cancel) {}
            }
            .confirmationDialog("Delete “\(playlist.name)”?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete playlist", role: .destructive) { dismiss(); library.deletePlaylist(id) }
            } message: { Text("The clips stay in your library.") }
        }
    }

    private func play(_ clips: [Clip]) {
        guard let first = clips.first else { return }
        player.load(first, from: library, fromStart: true, queue: clips.map(\.id))
        router.showPlayer = true
    }

    private func big(_ title: String, _ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Label(title, systemImage: icon).font(.body.weight(.semibold)).frame(maxWidth: .infinity).frame(height: 32) }
            .buttonStyle(.bordered).buttonBorderShape(.capsule)
    }
}

struct AccentClipsView: View {
    let accent: Accent
    @Environment(Library.self) private var library
    @Environment(Router.self) private var router

    var body: some View {
        List {
            HStack(spacing: 16) {
                Text(accent.flag).font(.system(size: 54))
                VStack(alignment: .leading, spacing: 3) {
                    Text(accent.name).font(.title2.bold())
                    if !accent.place.isEmpty { Text(accent.place).foregroundStyle(.secondary) }
                }
                Spacer()
                Button("About this accent", systemImage: "info.circle") { router.accent = accent }.labelStyle(.iconOnly).font(.title2)
            }
            .listRowSeparator(.hidden)
            ForEach(library.clips.filter { $0.accentInfo?.id == accent.id }) { ClipRow(clip: $0) }
        }
        .listStyle(.plain).navigationBarTitleDisplayMode(.inline)
    }
}

struct SearchView: View {
    @Environment(Library.self) private var library
    @State private var text = ""

    private var results: [Clip] {
        let query = text.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return [] }
        return library.clips.filter { clip in
            let accent = clip.accentInfo
            return ([clip.title, clip.speaker, accent?.name ?? "", accent?.place ?? "", clip.scene?.label ?? "", clip.scene?.title ?? ""] + clip.cast.map(\.name) + clip.lines.map(\.text)).contains { $0.localizedStandardContains(query) }
        }
    }

    var body: some View {
        NavigationStack {
            List(results) { ClipRow(clip: $0) }
                .listStyle(.plain)
                .overlay {
                    if text.isEmpty { ContentUnavailableView("Search your clips", systemImage: "magnifyingglass", description: Text("Find a title, a speaker, an accent, or any words in the lyrics.")) }
                    else if results.isEmpty { ContentUnavailableView.search(text: text) }
                }
                .navigationTitle("Search")
                .searchable(text: $text, prompt: "Titles, accents, lyrics")
        }
    }
}
