import SwiftUI

struct HomeView: View {
    @Environment(Library.self) private var library
    @Environment(Router.self) private var router

    var body: some View {
        NavigationStack {
            ScrollView {
                if library.clips.isEmpty {
                    EmptyLibrary().padding(.top, 120)
                } else {
                    VStack(alignment: .leading, spacing: 34) {
                        let recent = Array(library.recentlyPlayed.prefix(12))
                        if !recent.isEmpty {
                            Shelf("Recently Played") { ForEach(recent) { ClipCard(clip: $0) } }
                        }
                        let scenes = library.clips.filter(\.canRolePlay)
                        if !scenes.isEmpty {
                            Shelf("Role-Play") { ForEach(scenes) { SceneCard(clip: $0) } }
                        }
                        Shelf("Playlists") {
                            ForEach(library.playlists) { PlaylistCard(playlist: $0) }
                            NewPlaylistCard()
                        }
                        let accents = library.accents
                        if !accents.isEmpty {
                            Shelf("Browse by Accent") { ForEach(accents, id: \.accent.id) { AccentCard(accent: $0.accent, count: $0.count) } }
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Recently Added").font(.title2.bold())
                            ForEach(library.clips.prefix(8)) { ClipRow(clip: $0).padding(.vertical, 6) }
                        }
                        .padding(.horizontal, 20)
                    }
                    .padding(.vertical, 12)
                }
            }
            .navigationTitle("Home")
            .navigationDestination(for: UUID.self) { PlaylistView(id: $0) }
            .navigationDestination(for: Accent.self) { AccentClipsView(accent: $0) }
            .toolbar { MainToolbar() }
        }
    }
}

struct MainToolbar: ToolbarContent {
    @Environment(Router.self) private var router
    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) { Button("Import clips", systemImage: "plus") { router.importing = true } }
        ToolbarSpacer(.fixed, placement: .topBarTrailing)
        ToolbarItem(placement: .topBarTrailing) { Button("Settings", systemImage: "gearshape") { router.showSettings = true } }
    }
}

struct EmptyLibrary: View {
    @Environment(Router.self) private var router
    var body: some View {
        ContentUnavailableView {
            Label("No clips", systemImage: "waveform")
        } description: {
            Text("Import a .shadowclip file, or an audio file together with its .lrc, .srt or .vtt file.")
        } actions: {
            Button("Import clips") { router.importing = true }.buttonStyle(.borderedProminent)
        }
    }
}

/// A title with a row of cards that scrolls sideways.
struct Shelf<Content: View>: View {
    let title: String
    let content: Content
    init(_ title: String, @ViewBuilder content: () -> Content) { self.title = title; self.content = content() }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.title2.bold()).padding(.horizontal, 20)
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 14) { content }.scrollTargetLayout()
            }
            .scrollIndicators(.hidden)
            .contentMargins(.horizontal, 20, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
        }
    }
}

struct ClipCard: View {
    let clip: Clip
    @Environment(Library.self) private var library
    @Environment(Player.self) private var player
    @Environment(Router.self) private var router

    var body: some View {
        Button {
            player.load(clip, from: library)
            router.showPlayer = true
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                ArtworkTile(clip: clip, image: library.artwork(clip), size: 158)
                    .overlay(alignment: .bottomTrailing) { if let accent = clip.accentInfo { Text(accent.flag).font(.title).padding(9) } }
                    .padding(.bottom, 5)
                Text(clip.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text(clip.accentInfo?.name ?? clip.speaker).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            .frame(width: 158, alignment: .leading).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .contextMenu { ClipMenu(clip: clip) }
    }
}

/// Opens a clip directly as a role-play.
struct SceneCard: View {
    let clip: Clip
    @Environment(Library.self) private var library
    @Environment(Player.self) private var player
    @Environment(Router.self) private var router

    var body: some View {
        Button {
            router.openRolePlay(clip, player: player, library: library)
        } label: {
            Banner(clip: clip, image: library.artwork(clip), radius: 24)
                .overlay { LinearGradient(colors: [.clear, .black.opacity(0.25), .black.opacity(0.85)], startPoint: .top, endPoint: .bottom).clipShape(.rect(cornerRadius: 24, style: .continuous)) }
                .overlay(alignment: .bottomLeading) {
                    HStack(alignment: .bottom, spacing: 10) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(clip.title).font(.headline).lineLimit(1)
                            Text(clip.cast.map(\.name).formatted(.list(type: .and))).font(.subheadline).foregroundStyle(.white.opacity(0.85)).lineLimit(1)
                            if let label = clip.scene?.label, !label.isEmpty { Text(label).font(.caption).foregroundStyle(.white.opacity(0.75)).lineLimit(1) }
                        }
                        Spacer(minLength: 0)
                        HStack(spacing: -8) { ForEach(clip.cast.prefix(4)) { RoleBadge(clip: clip, role: $0, size: 34) } }
                    }
                    .foregroundStyle(.white).padding(14)
                }
                .frame(width: 312).contentShape(.rect(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Role-play \(clip.title)")
        .contextMenu { ClipMenu(clip: clip) }
    }
}

struct PlaylistCard: View {
    let playlist: Playlist
    @Environment(Library.self) private var library

    var body: some View {
        NavigationLink(value: playlist.id) {
            VStack(alignment: .leading, spacing: 3) {
                PlaylistCover(playlist: playlist, size: 158).padding(.bottom, 5)
                Text(playlist.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text(clipCount(library.clips(in: playlist).count)).font(.subheadline).foregroundStyle(.secondary)
            }
            .frame(width: 158, alignment: .leading)
        }
        .buttonStyle(.plain)
    }
}

struct NewPlaylistCard: View {
    @Environment(Router.self) private var router
    var body: some View {
        Button { router.newPlaylist() } label: {
            VStack(alignment: .leading, spacing: 8) {
                RoundedRectangle(cornerRadius: 24, style: .continuous).fill(.white.opacity(0.08)).frame(width: 158, height: 158)
                    .overlay { Image(systemName: "plus").font(.system(size: 40, weight: .medium)).foregroundStyle(.cyan) }
                Text("New Playlist").font(.subheadline.weight(.semibold))
            }
        }
        .buttonStyle(.plain)
    }
}

/// Four small covers, or one large cover if the playlist is short.
struct PlaylistCover: View {
    let playlist: Playlist
    let size: CGFloat
    @Environment(Library.self) private var library

    var body: some View {
        let clips = library.clips(in: playlist)
        Group {
            if clips.count >= 4 {
                let half = size / 2
                Grid(horizontalSpacing: 0, verticalSpacing: 0) {
                    GridRow { tile(clips[0], half); tile(clips[1], half) }
                    GridRow { tile(clips[2], half); tile(clips[3], half) }
                }
            } else if let first = clips.first {
                tile(first, size)
            } else {
                Rectangle().fill(.white.opacity(0.1)).overlay { Image(systemName: "music.note.list").font(.system(size: size * 0.28)).foregroundStyle(.secondary) }
            }
        }
        .frame(width: size, height: size)
        .clipShape(.rect(cornerRadius: size * 0.1 + 8, style: .continuous))
        .accessibilityHidden(true)
    }

    private func tile(_ clip: Clip, _ side: CGFloat) -> some View {
        ArtworkTile(clip: clip, image: library.artwork(clip), size: side, rounded: false)
    }
}

struct AccentCard: View {
    let accent: Accent
    let count: Int
    var body: some View {
        NavigationLink(value: accent) {
            VStack(alignment: .leading, spacing: 2) {
                Text(accent.flag).font(.system(size: 42))
                Spacer(minLength: 0)
                Text(accent.name).font(.subheadline.weight(.semibold)).lineLimit(2)
                Text(clipCount(count)).font(.caption).foregroundStyle(.secondary)
            }
            .padding(14)
            .frame(width: 158, height: 126, alignment: .leading)
            .background(.white.opacity(0.09), in: .rect(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

func clipCount(_ n: Int) -> String { n == 1 ? "1 clip" : "\(n) clips" }
