import SwiftUI

enum LibrarySection: String, CaseIterable, Identifiable {
    case favorites
    case playlists
    case history

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .favorites: return "Favorites"
        case .playlists: return "Playlists"
        case .history: return "History"
        }
    }
}

struct LibraryView: View {
    @Environment(Library.self) private var library
    @Binding var section: LibrarySection
    @State private var creating = false
    @State private var name = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Section", selection: $section) {
                    ForEach(LibrarySection.allCases) { item in
                        Text(item.title).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.bottom, 8)
                switch section {
                case .favorites: favoritesList
                case .playlists: playlistsList
                case .history: historyList
                }
            }
            .appScreen()
            .navigationTitle("Library")
            .toolbar {
                if section == .playlists {
                    ToolbarItem(placement: .primaryAction) {
                        Button("New playlist", systemImage: "plus") { creating = true }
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
    }

    @ViewBuilder
    private var favoritesList: some View {
        if library.favorites.isEmpty {
            ContentUnavailableView("No favorites", systemImage: "heart", description: Text("Tap the heart in the player to save a track here."))
        } else {
            List {
                Section {
                    PlayShuffleBar(tracks: library.favorites)
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                        .listRowSeparator(.hidden)
                }
                ForEach(library.favorites) { track in
                    TrackRow(track: track, list: library.favorites)
                }
                .onDelete { library.removeFavorites(at: $0) }
            }
            .listStyle(.plain)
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
                            ArtworkView(url: playlist.tracks.first?.artworkURL, radius: 8)
                                .frame(width: 52, height: 52)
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
                    Section {
                        VStack(spacing: 12) {
                            ArtworkView(url: playlist.tracks.first?.artworkURL, radius: 18)
                                .frame(width: 180, height: 180)
                            Text("\(playlist.tracks.count) tracks · \(formatLongDuration(playlist.totalDuration))")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            PlayShuffleBar(tracks: playlist.tracks)
                        }
                        .frame(maxWidth: .infinity)
                        .listRowSeparator(.hidden)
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
                .navigationTitle(playlist.name)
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
                            Image(systemName: "ellipsis")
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
