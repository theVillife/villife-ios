import SwiftUI

enum LibrarySection: String, CaseIterable, Identifiable, Hashable {
    case favorites
    case playlists
    case history
    case downloads

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .favorites: return "Favorites"
        case .playlists: return "Playlists"
        case .history: return "History"
        case .downloads: return "Downloads"
        }
    }

    var icon: String {
        switch self {
        case .favorites: return "vl-heart"
        case .playlists: return "vl-library"
        case .history: return "vl-history"
        case .downloads: return "vl-download"
        }
    }
}

struct LibraryView: View {
    @Environment(Library.self) private var library
    @Environment(Downloads.self) private var downloads
    @Environment(Player.self) private var player
    @Binding var section: LibrarySection
    var opens = 0
    @AppStorage("followedArtists") private var followedRaw = ""
    @State private var path: [LibrarySection] = []
    @State private var artistPath: [ArtistInfo] = []
    @State private var creating = false
    @State private var name = ""

    private var mix: [Track] {
        var seen = Set<String>()
        return (library.favorites + library.history + downloads.tracks).filter { seen.insert($0.id).inserted }
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    Text("Collection")
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .padding(.horizontal)
                        .padding(.top, 8)
                    mixButton
                    favoritesCard
                    VStack(spacing: 14) {
                        ForEach(library.favorites.prefix(3)) { track in
                            TrackRow(track: track, list: library.favorites)
                        }
                    }
                    .padding(.horizontal)
                    shortcuts
                    artistsRow
                }
                .padding(.bottom, 24)
            }
            .appScreen()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: LibrarySection.self) { destination in
                LibrarySectionPage(section: destination)
            }
            .navigationDestination(for: ArtistInfo.self) { ArtistPage(artist: $0) }
            .onChange(of: opens) { _, _ in
                path = [section]
            }
            .alert("New playlist", isPresented: $creating) {
                TextField("Name", text: $name)
                Button("Cancel", role: .cancel) { name = "" }
                Button("Create") {
                    library.createPlaylist(named: name)
                    name = ""
                }
            }
        }
    }

    private var mixButton: some View {
        Button {
            player.start(queue: mix, shuffled: true)
        } label: {
            HStack(spacing: 12) {
                VIcon("vl-wave", size: 26)
                Text("Mix by collection").font(.headline.weight(.bold))
                Spacer(minLength: 0)
                VIcon("vl-play", size: 20)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .frame(height: 64)
            .background(
                LinearGradient(colors: [.blue, .purple, .pink], startPoint: .leading, endPoint: .trailing),
                in: .capsule
            )
        }
        .buttonStyle(.plain)
        .disabled(mix.isEmpty)
        .opacity(mix.isEmpty ? 0.5 : 1)
        .padding(.horizontal)
    }

    private var favoritesCard: some View {
        NavigationLink(value: LibrarySection.favorites) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(LinearGradient(colors: [.blue, .cyan], startPoint: .topLeading, endPoint: .bottomTrailing))
                    VIcon("vl-heart-fill", size: 34).foregroundStyle(.white)
                }
                .frame(width: 84, height: 84)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Favorites").font(.title3.weight(.bold))
                    Text("\(library.favorites.count) tracks")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(library.favorites.prefix(2).map(\.title).joined(separator: " · "))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                VIcon("vl-chevron-right", size: 18).foregroundStyle(.secondary)
            }
            .padding(12)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
        }
        .buttonStyle(.plain)
        .padding(.horizontal)
    }

    private var shortcuts: some View {
        VStack(spacing: 0) {
            ForEach([LibrarySection.playlists, .history, .downloads]) { item in
                NavigationLink(value: item) {
                    HStack(spacing: 14) {
                        VIcon(item.icon, size: 24).frame(width: 32)
                        Text(item.title).font(.body.weight(.medium))
                        Spacer(minLength: 0)
                        Text(count(for: item)).foregroundStyle(.secondary)
                        VIcon("vl-chevron-right", size: 16).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 18)
                    .frame(height: 58)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if item != .downloads { Divider().padding(.leading, 64) }
            }
        }
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .padding(.horizontal)
    }

    private func count(for item: LibrarySection) -> String {
        switch item {
        case .favorites: return "\(library.favorites.count)"
        case .playlists: return "\(library.playlists.count)"
        case .history: return "\(library.history.count)"
        case .downloads: return "\(downloads.items.count)"
        }
    }

    @ViewBuilder
    private var artistsRow: some View {
        let followed = FollowedArtists.parse(followedRaw)
        let known = library.artists
        let followedIDs = Set(followed.map(\.id))
        let head = followed.map { item in known.first { $0.id == item.id } ?? item }
        let artists = head + known.filter { !followedIDs.contains($0.id) }
        if !artists.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Favorite artists").font(.title2.bold()).padding(.horizontal)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 16) {
                        ForEach(artists.prefix(20)) { artist in
                            NavigationLink(value: artist) { ArtistBubble(artist: artist) }
                                .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal)
                }
            }
        }
    }
}

struct LibrarySectionPage: View {
    @Environment(Library.self) private var library
    @Environment(Downloads.self) private var downloads
    let section: LibrarySection
    @State private var creating = false
    @State private var name = ""

    var body: some View {
        Group {
            switch section {
            case .favorites: FavoritesPage()
            case .playlists: playlistsList
            case .history: historyList
            case .downloads: downloadsList
            }
        }
        .appScreen()
        .navigationTitle(section.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if section == .playlists {
                ToolbarItem(placement: .primaryAction) {
                    Button { creating = true } label: { VIcon("vl-close", size: 18).rotationEffect(.degrees(45)) }
                        .accessibilityLabel("New playlist")
                }
            }
            if section == .history && !library.history.isEmpty {
                ToolbarItem(placement: .primaryAction) {
                    Button("Clear history", systemImage: "trash", role: .destructive) { library.clearHistory() }
                }
            }
        }
        .alert("New playlist", isPresented: $creating) {
            TextField("Name", text: $name)
            Button("Cancel", role: .cancel) { name = "" }
            Button("Create") {
                library.createPlaylist(named: name)
                name = ""
            }
        }
    }

    @ViewBuilder
    private var playlistsList: some View {
        if library.playlists.isEmpty {
            ContentUnavailableView {
                Label("No playlists", systemImage: "music.note.list")
            } description: {
                Text("Create a playlist and add tracks to it from the track menu.")
            } actions: {
                Button("New playlist") { creating = true }.buttonStyle(.glass)
            }
        } else {
            List {
                ForEach(library.playlists) { playlist in
                    NavigationLink {
                        PlaylistDetailView(playlistID: playlist.id)
                    } label: {
                        HStack(spacing: 12) {
                            ArtworkView(url: playlist.tracks.first?.artworkURL, radius: 12)
                                .frame(width: 56, height: 56)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(playlist.name).lineLimit(1)
                                Text("\(playlist.tracks.count) tracks")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .onDelete { library.deletePlaylists(at: $0) }
            }
            .listStyle(.plain)
        }
    }

    @ViewBuilder
    private var downloadsList: some View {
        if downloads.items.isEmpty {
            ContentUnavailableView("No downloads", systemImage: "arrow.down.circle", description: Text("Download tracks from the track menu to play them without internet."))
        } else {
            List {
                Section {
                    PlayShuffleBar(tracks: downloads.tracks)
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                        .listRowSeparator(.hidden)
                    Text("\(downloads.items.count) tracks · \(formatBytes(downloads.totalBytes))")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .listRowSeparator(.hidden)
                }
                ForEach(downloads.tracks) { track in
                    TrackRow(track: track, list: downloads.tracks)
                }
                .onDelete { offsets in
                    let doomed = offsets.map { downloads.tracks[$0] }
                    doomed.forEach { downloads.remove($0) }
                }
            }
            .listStyle(.plain)
        }
    }

    @ViewBuilder
    private var historyList: some View {
        if library.history.isEmpty {
            ContentUnavailableView("No history", systemImage: "clock", description: Text("Tracks you play will appear here."))
        } else {
            List {
                ForEach(library.history) { track in
                    TrackRow(track: track, list: library.history)
                }
            }
            .listStyle(.plain)
        }
    }
}

struct FavoritesPage: View {
    @Environment(Library.self) private var library
    @Environment(Downloads.self) private var downloads
    @Environment(Player.self) private var player

    @State private var showMenu = false

    private var allSaved: Bool { library.favorites.allSatisfy { downloads.contains($0.id) } }

    var body: some View {
        if library.favorites.isEmpty {
            ContentUnavailableView("No favorites", systemImage: "heart", description: Text("Tap the heart in the player to save a track here."))
        } else {
            List {
                ListHeroRow {
                    ZStack(alignment: .bottomLeading) {
                        ArtworkHero(url: library.favorites.first?.artworkURL, height: 400, blur: 36)
                            .overlay(alignment: .top) {
                                ArtworkView(url: library.favorites.first?.artworkURL, radius: 24)
                                    .frame(width: 180, height: 180)
                                    .shadow(color: .black.opacity(0.4), radius: 24, y: 12)
                                    .padding(.top, 110)
                            }
                        HStack(alignment: .bottom) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Favorites")
                                    .font(.system(size: 40, weight: .heavy, design: .rounded))
                                    .foregroundStyle(.white)
                                Text("\(library.favorites.count) tracks · \(formatLongDuration(library.favorites.reduce(0) { $0 + $1.duration }))")
                                    .font(.subheadline)
                                    .foregroundStyle(.white.opacity(0.8))
                            }
                            Spacer(minLength: 0)
                            RoundAction(icon: allSaved ? "vl-download-done" : "vl-download", label: "Download all") {
                                downloads.downloadAll(library.favorites)
                            }
                            RoundAction(icon: "vl-play", prominent: true, size: 64, label: "Play") {
                                player.start(queue: library.favorites)
                            }
                        }
                        .padding(18)
                    }
                }
                ForEach(library.favorites) { track in
                    TrackRow(track: track, list: library.favorites)
                }
                .onDelete { library.removeFavorites(at: $0) }
            }
            .listStyle(.plain)
            .ignoresSafeArea(edges: .top)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { showMenu = true } label: { VIcon("vl-more", size: 22) }
                        .accessibilityLabel("More")
                }
            }
            .sheet(isPresented: $showMenu) {
                PlaylistMenuSheet(title: String(localized: "Favorites"), tracks: library.favorites)
            }
        }
    }
}

struct ArtistPage: View {
    @Environment(Player.self) private var player
    @Environment(Connectivity.self) private var connectivity
    let artist: ArtistInfo
    @AppStorage("followedArtists") private var followedRaw = ""
    @State private var online: [Track] = []

    private var tracks: [Track] {
        var seen = Set<String>()
        return (artist.tracks + online).filter { seen.insert($0.id).inserted }
    }

    private var isFollowed: Bool {
        FollowedArtists.parse(followedRaw).contains { $0.id == artist.id }
    }

    private func toggleFollow() {
        var list = FollowedArtists.parse(followedRaw)
        if let position = list.firstIndex(where: { $0.id == artist.id }) {
            list.remove(at: position)
        } else {
            list.insert(ArtistInfo(id: artist.id, name: artist.name, artwork: artist.artwork, tracks: []), at: 0)
        }
        followedRaw = FollowedArtists.encode(list)
    }

    var body: some View {
        List {
            ListHeroRow {
                ZStack(alignment: .bottomLeading) {
                    ArtworkHero(url: artist.artworkURL, height: 420)
                    VStack(alignment: .leading, spacing: 14) {
                        Text(artist.name)
                            .font(.system(size: 44, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(2)
                            .minimumScaleFactor(0.5)
                        Text("\(tracks.count) tracks")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.8))
                        HStack(spacing: 10) {
                            Button {
                                player.start(queue: tracks, shuffled: true)
                            } label: {
                                HStack(spacing: 8) {
                                    VIcon("vl-wave", size: 22)
                                    Text("Mix by artist")
                                        .font(.subheadline.weight(.bold))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.8)
                                }
                                .foregroundStyle(.white)
                                .padding(.horizontal, 16)
                                .frame(height: 52)
                                .background(
                                    LinearGradient(colors: [.blue, .purple, .pink], startPoint: .leading, endPoint: .trailing),
                                    in: .capsule
                                )
                            }
                            .buttonStyle(.plain)
                            .disabled(tracks.isEmpty)
                            .opacity(tracks.isEmpty ? 0.5 : 1)
                            RoundAction(icon: isFollowed ? "vl-heart-fill" : "vl-heart", label: "Favorite") {
                                toggleFollow()
                            }
                            Spacer(minLength: 0)
                            RoundAction(icon: "vl-play", prominent: true, size: 64, label: "Play") {
                                player.start(queue: tracks)
                            }
                        }
                    }
                    .padding(18)
                }
            }
            Section {
                ForEach(tracks) { track in
                    TrackRow(track: track, list: tracks)
                }
            } header: {
                Text("Popular tracks").font(.title2.bold()).textCase(nil).foregroundStyle(.primary)
            }
        }
        .listStyle(.plain)
        .appScreen()
        .ignoresSafeArea(edges: .top)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard connectivity.isOnline else { return }
            online = await OnlineArtistTracks.load(for: artist)
        }
    }
}

struct PlaylistDetailView: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    let playlistID: UUID
    @State private var renaming = false
    @State private var name = ""
    @State private var confirmDelete = false

    private var playlist: Playlist? { library.playlists.first { $0.id == playlistID } }

    var body: some View {
        Group {
            if let playlist {
                List {
                    ListHeroRow {
                        ZStack(alignment: .bottomLeading) {
                            ArtworkHero(url: playlist.tracks.first?.artworkURL, height: 320)
                            VStack(alignment: .leading, spacing: 12) {
                                Text(playlist.name)
                                    .font(.system(size: 36, weight: .heavy, design: .rounded))
                                    .foregroundStyle(.white)
                                    .lineLimit(2)
                                Text("\(playlist.tracks.count) tracks · \(formatLongDuration(playlist.totalDuration))")
                                    .font(.subheadline)
                                    .foregroundStyle(.white.opacity(0.8))
                                PlayShuffleBar(tracks: playlist.tracks)
                            }
                            .padding(18)
                        }
                    }
                    if playlist.tracks.isEmpty {
                        Text("This playlist is empty.")
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                            .listRowSeparator(.hidden)
                    }
                    ForEach(playlist.tracks) { track in
                        TrackRow(track: track, list: playlist.tracks)
                    }
                    .onDelete { library.remove(at: $0, from: playlistID) }
                    .onMove { library.move(from: $0, to: $1, in: playlistID) }
                }
                .listStyle(.plain)
                .appScreen()
                .ignoresSafeArea(edges: .top)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .primaryAction) {
                        Menu {
                            Button("Rename", systemImage: "pencil") {
                                name = playlist.name
                                renaming = true
                            }
                            Button("Delete playlist", systemImage: "trash", role: .destructive) { confirmDelete = true }
                        } label: {
                            VIcon("vl-more", size: 22)
                        }
                    }
                    ToolbarItem(placement: .secondaryAction) {
                        EditButton()
                    }
                }
                .alert("Rename playlist", isPresented: $renaming) {
                    TextField("Name", text: $name)
                    Button("Cancel", role: .cancel) {}
                    Button("Save") { library.renamePlaylist(playlistID, to: name) }
                }
                .confirmationDialog("Delete this playlist?", isPresented: $confirmDelete, titleVisibility: .visible) {
                    Button("Delete", role: .destructive) {
                        library.deletePlaylist(playlistID)
                        dismiss()
                    }
                }
            } else {
                ContentUnavailableView("Playlist not found", systemImage: "questionmark.folder")
            }
        }
    }
}
