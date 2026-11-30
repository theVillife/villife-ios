import AVKit
import SwiftUI

struct ArtworkView: View {
    var url: URL?
    var radius: CGFloat = 12
    @State private var image: UIImage?

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Rectangle().fill(.quaternary)
                    VIcon("vl-flower-fill", size: proxy.size.width * 0.4)
                        .foregroundStyle(.secondary.opacity(0.6))
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .task(id: url) {
            guard let url else {
                image = nil
                return
            }
            if let local = ArtworkStore.localImage(for: url) {
                image = local
                return
            }
            image = nil
            image = await ArtworkStore.image(for: url)
        }
    }
}

struct DownloadBadge: View {
    @Environment(Downloads.self) private var downloads
    let track: Track

    var body: some View {
        if downloads.isDownloading(track.id) {
            ProgressView().controlSize(.mini)
        } else if downloads.contains(track.id) {
            VIcon("vl-download", size: 20)
                .foregroundStyle(.green)
        }
    }
}

struct TrackRow: View {
    @Environment(Player.self) private var player
    @Environment(Library.self) private var library
    @Environment(Downloads.self) private var downloads
    @Environment(Connectivity.self) private var connectivity
    let track: Track
    let list: [Track]
    @State private var picking = false

    private var isCurrent: Bool { player.current?.id == track.id }
    private var unavailable: Bool { !connectivity.isOnline && !downloads.contains(track.id) }

    @ViewBuilder
    private var actions: some View {
            Button("Play next", systemImage: "text.line.first.and.arrowtriangle.forward") { player.playNext(track) }
            Button("Add to queue", systemImage: "text.line.last.and.arrowtriangle.forward") { player.enqueue(track) }
            Divider()
            Button(library.isFavorite(track) ? "Remove from favorites" : "Add to favorites",
                   systemImage: library.isFavorite(track) ? "heart.slash" : "heart") {
                library.toggleFavorite(track)
            }
            Button("Add to playlist", systemImage: "plus.rectangle.on.rectangle") { picking = true }
            if downloads.contains(track.id) {
                Button("Remove download", systemImage: "trash") { downloads.remove(track) }
            } else if !downloads.isDownloading(track.id) {
                Button("Download", systemImage: "arrow.down.circle") { downloads.download(track) }
            }
            if let link = track.shareURL {
                ShareLink(item: link) { Label("Share", systemImage: "square.and.arrow.up") }
            }
    }

    var body: some View {
        Button {
            player.play(track, in: list)
        } label: {
            HStack(spacing: 12) {
                ArtworkView(url: track.artworkURL, radius: 8)
                    .frame(width: 48, height: 48)
                    .overlay {
                        if isCurrent {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(.black.opacity(0.45))
                            Image(systemName: player.isPlaying ? "waveform" : "pause.fill")
                                .foregroundStyle(.white)
                                .symbolEffect(.variableColor.iterative, isActive: player.isPlaying)
                        }
                    }
                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title)
                        .font(.body)
                        .foregroundStyle(isCurrent ? Color.accentColor : .primary)
                        .lineLimit(1)
                    Text(track.artist)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                DownloadBadge(track: track)
                Menu {
                    actions
                } label: {
                    VIcon("vl-more", size: 22)
                        .foregroundStyle(.secondary)
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
            }
            .contentShape(Rectangle())
            .opacity(unavailable ? 0.4 : 1)
        }
        .buttonStyle(.plain)
        .contextMenu { actions }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button {
                library.toggleFavorite(track)
            } label: {
                Label("Favorite", systemImage: library.isFavorite(track) ? "heart.slash" : "heart")
            }
            .tint(.pink)
            Button {
                if downloads.contains(track.id) {
                    downloads.remove(track)
                } else {
                    downloads.download(track)
                }
            } label: {
                Label(downloads.contains(track.id) ? "Remove download" : "Download",
                      systemImage: downloads.contains(track.id) ? "trash" : "arrow.down.circle")
            }
            .tint(.blue)
            Button {
                player.enqueue(track)
            } label: {
                Label("Queue", systemImage: "text.badge.plus")
            }
            .tint(.accentColor)
        }
        .sheet(isPresented: $picking) {
            AddToPlaylistSheet(track: track)
        }
        .panelRow()
    }
}

struct AddToPlaylistSheet: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    let track: Track
    @State private var creating = false
    @State private var name = ""

    var body: some View {
        NavigationStack {
            List {
                Button {
                    creating = true
                } label: {
                    Label("New playlist", systemImage: "plus")
                }
                ForEach(library.playlists) { playlist in
                    Button {
                        library.add(track, to: playlist.id)
                        dismiss()
                    } label: {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(playlist.name).foregroundStyle(.primary)
                                Text("\(playlist.tracks.count) tracks")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if library.contains(track, in: playlist.id) {
                                Image(systemName: "checkmark").foregroundStyle(Color.accentColor)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Add to playlist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .alert("New playlist", isPresented: $creating) {
                TextField("Name", text: $name)
                Button("Cancel", role: .cancel) { name = "" }
                Button("Create") {
                    library.createPlaylist(named: name, with: track)
                    name = ""
                    dismiss()
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

struct RoutePicker: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.tintColor = .label
        view.activeTintColor = .tintColor
        view.prioritizesVideoDevices = false
        return view
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}

struct PlayShuffleBar: View {
    @Environment(Player.self) private var player
    let tracks: [Track]

    var body: some View {
        HStack(spacing: 12) {
            Button {
                player.start(queue: tracks)
            } label: {
                HStack(spacing: 8) { VIcon("vl-play", size: 16); Text("Play") }.frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            Button {
                player.start(queue: tracks, shuffled: true)
            } label: {
                HStack(spacing: 8) { VIcon("vl-shuffle", size: 18); Text("Shuffle") }.frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
        }
        .controlSize(.large)
        .disabled(tracks.isEmpty)
    }
}
