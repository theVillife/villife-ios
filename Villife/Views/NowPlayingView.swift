import SwiftUI

/// Template icon from the asset catalog (same glyphs as the Windows and web apps).
struct VIcon: View {
    let name: String
    var size: CGFloat = 22

    init(_ name: String, size: CGFloat = 22) {
        self.name = name
        self.size = size
    }

    var body: some View {
        Image(name)
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
    }
}

struct NowPlayingView: View {
    @Environment(Player.self) private var player
    @Environment(Library.self) private var library
    @Environment(Downloads.self) private var downloads
    @Environment(\.dismiss) private var dismiss
    @AppStorage("liquidDrop") private var liquidDrop = true
    @State private var scrub: Double?
    @State private var showLyrics = false
    @State private var showQueue = false
    @State private var showPlaylists = false
    @State private var more: [Track] = []

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width > 700 && geo.size.width > geo.size.height * 1.15
            Group {
                if let track = player.current {
                    if wide {
                        wideLayout(track, size: geo.size)
                    } else {
                        narrowLayout(track, width: geo.size.width, height: geo.size.height)
                    }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        // The blurred cover lives in .background so it can never change the layout size.
        .background { background }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showQueue) { QueueView() }
        .sheet(isPresented: $showPlaylists) {
            if let track = player.current { AddToPlaylistSheet(track: track) }
        }
        .onChange(of: player.current == nil) { _, empty in
            if empty { dismiss() }
        }
    }

    // MARK: Layouts

    private func narrowLayout(_ track: Track, width: CGFloat, height: CGFloat) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 28) {
                VStack(spacing: 18) {
                    grabber
                    media(track)
                    titleBlock(track)
                    scrubber
                    controls
                    extras
                }
                .frame(height: height - 8)
                waveBar(track)
                artistCard(track)
                upNext
                trackSection("More from this artist", more.filter { $0.id != track.id })
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 40)
            .frame(maxWidth: min(width, 520))
            .frame(maxWidth: .infinity)
        }
    }

    private func artistCard(_ track: Track) -> some View {
        HStack(spacing: 14) {
            ArtworkView(url: track.artworkURL, radius: 40)
                .frame(width: 72, height: 72)
                .clipShape(Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text("Artist").font(.footnote).foregroundStyle(.white.opacity(0.7))
                Text(track.artist).font(.title3.weight(.bold)).foregroundStyle(.white).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .glassEffect(.regular, in: .rect(cornerRadius: 30))
    }

    private func waveBar(_ track: Track) -> some View {
        Button {
            player.start(queue: library.favorites.isEmpty ? player.queue : library.favorites, shuffled: true)
        } label: {
            VStack(spacing: 2) {
                Text("Mix by track").font(.subheadline)
                HStack(spacing: 6) {
                    VIcon("vl-play", size: 18)
                    Text(track.title).font(.title2.weight(.bold)).lineLimit(1)
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 76)
            .background(
                LinearGradient(colors: [.white.opacity(0.08), .white.opacity(0.35), .white.opacity(0.08)], startPoint: .leading, endPoint: .trailing),
                in: RoundedRectangle(cornerRadius: 26, style: .continuous)
            )
            .overlay(alignment: .center) {
                VIcon("vl-wave", size: 120).foregroundStyle(.white.opacity(0.12))
            }
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
        .buttonStyle(.plain)
        .task(id: track.id) {
            more = []
            guard !track.artist.isEmpty else { return }
            let info = ArtistInfo(id: track.artistId, name: track.artist, artwork: track.artwork, tracks: [])
            more = Array(await OnlineArtistTracks.load(for: info).prefix(8))
        }
    }

    private var upNext: some View {
        trackSection("Up next", Array(player.queue.dropFirst(player.index + 1).prefix(8)))
    }

    @ViewBuilder
    private func trackSection(_ title: LocalizedStringKey, _ items: [Track]) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text(title).font(.title2.bold()).foregroundStyle(.white)
                ForEach(items) { item in
                    Button {
                        player.play(item, in: items)
                    } label: {
                        HStack(spacing: 12) {
                            ArtworkView(url: item.artworkURL, radius: 10).frame(width: 52, height: 52)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title).font(.body).foregroundStyle(.white).lineLimit(1)
                                Text(item.artist).font(.subheadline).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
                            }
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func wideLayout(_ track: Track, size: CGSize) -> some View {
        HStack(spacing: 48) {
            media(track)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.vertical, 24)
            VStack(spacing: 22) {
                Spacer(minLength: 0)
                titleBlock(track)
                scrubber
                controls
                extras
                Spacer(minLength: 0)
            }
            .frame(width: min(420, size.width * 0.38))
        }
        .padding(.horizontal, 48)
        .overlay(alignment: .topLeading) {
            closeButton.padding(.top, 16).padding(.leading, 24)
        }
    }

    @ViewBuilder
    private func media(_ track: Track) -> some View {
        if showLyrics {
            LyricsView(track: track)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ArtworkView(url: track.artworkURL, radius: 28)
                .shadow(color: .black.opacity(0.35), radius: 24, y: 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var background: some View {
        GeometryReader { proxy in
            ZStack {
                Color.black
                if liquidDrop {
                    LiquidDropBackground()
                } else if let url = player.current?.artworkURL {
                    CoverBackdrop(url: url, size: proxy.size)
                }
                // Dark scrim keeps white text and controls readable on bright covers.
                LinearGradient(
                    colors: [.black.opacity(0.35), .black.opacity(0.15), .black.opacity(0.5)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
        }
        .ignoresSafeArea()
    }

    // MARK: Pieces

    private var closeButton: some View {
        Button {
            dismiss()
        } label: {
            VIcon("vl-chevron-down", size: 20).frame(width: 40, height: 40)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .accessibilityLabel("Close")
    }

    private var grabber: some View {
        HStack {
            closeButton
            Spacer()
            Text("Now playing").font(.footnote.weight(.semibold)).foregroundStyle(.white.opacity(0.75))
            Spacer()
            HStack(spacing: 4) {
                RoutePicker().frame(width: 40, height: 40)
                Button {
                    showQueue = true
                } label: {
                    VIcon("vl-queue", size: 22).foregroundStyle(.white).frame(width: 40, height: 40)
                }
            }
        }
        .padding(.top, 8)
    }

    private func titleBlock(_ track: Track) -> some View {
        HStack(spacing: 14) {
            ArtworkView(url: track.artworkURL, radius: 40)
                .frame(width: 52, height: 52)
                .clipShape(Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(track.title).font(.title3.weight(.bold)).foregroundStyle(.white).lineLimit(2)
                Text(track.artist).font(.body).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
            }
            Spacer(minLength: 0)
            if let link = track.shareURL {
                ShareLink(item: link) {
                    VIcon("vl-share", size: 24).foregroundStyle(.white).frame(width: 44, height: 44)
                }
            }
        }
    }

    private var scrubber: some View {
        VStack(spacing: 4) {
            Slider(
                value: Binding(get: { scrub ?? player.position }, set: { scrub = $0 }),
                in: 0...max(player.duration, 1)
            ) { editing in
                if !editing, let value = scrub {
                    player.seek(to: value)
                    scrub = nil
                }
            }
            HStack {
                Text(formatTime(scrub ?? player.position))
                Spacer()
                Text("-" + formatTime(max(player.duration - (scrub ?? player.position), 0)))
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.white.opacity(0.75))
        }
    }

    private var controls: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 12) {
                Button {
                    player.toggleShuffle()
                } label: {
                    VIcon("vl-shuffle", size: 22)
                        .foregroundStyle(player.shuffle ? Color.accentColor : .white)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                Button {
                    player.previous()
                } label: {
                    VIcon("vl-prev", size: 24).frame(width: 52, height: 52)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                Button {
                    player.togglePlay()
                } label: {
                    Group {
                        if player.isLoading {
                            ProgressView().controlSize(.large)
                        } else {
                            VIcon(player.isPlaying ? "vl-pause" : "vl-play", size: 32)
                        }
                    }
                    .frame(width: 72, height: 72)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white)
                .background(Circle().fill(Color.accentColor))
                Button {
                    player.next()
                } label: {
                    VIcon("vl-next", size: 24).frame(width: 52, height: 52)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                if let track = player.current {
                    Button {
                        library.toggleFavorite(track)
                    } label: {
                        VIcon(library.isFavorite(track) ? "vl-heart-fill" : "vl-heart", size: 24)
                            .foregroundStyle(library.isFavorite(track) ? Color.accentColor : .white)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(.white)
        .sensoryFeedback(.selection, trigger: player.isPlaying)
    }

    private var extras: some View {
        HStack(spacing: 12) {
            pill("vl-repeat", active: player.repeatMode != .off) { player.cycleRepeat() }
            pill("vl-lyrics", active: showLyrics) { withAnimation(.smooth) { showLyrics.toggle() } }
            pill(downloaded ? "vl-download-done" : "vl-download", active: downloaded) {
                guard let track = player.current else { return }
                if downloads.contains(track.id) {
                    downloads.remove(track)
                } else if !downloads.isDownloading(track.id) {
                    downloads.download(track)
                }
            }
        }
    }

    private var downloaded: Bool { downloads.contains(player.current?.id ?? "") }

    private func pill(_ icon: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VIcon(icon, size: 24)
                .foregroundStyle(active ? Color.accentColor : .white)
                .frame(maxWidth: .infinity)
                .frame(height: 64)
                .background(Capsule().fill(Color.white.opacity(0.12)))
        }
        .buttonStyle(.plain)
    }
}

struct QueueView: View {
    @Environment(Player.self) private var player
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(Array(player.queue.enumerated()), id: \.offset) { position, track in
                    Button {
                        player.jump(to: position)
                    } label: {
                        HStack(spacing: 12) {
                            ArtworkView(url: track.artworkURL, radius: 8).frame(width: 44, height: 44)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(track.title)
                                    .foregroundStyle(position == player.index ? Color.accentColor : .primary)
                                    .lineLimit(1)
                                Text(track.artist).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer()
                            if position == player.index {
                                Image(systemName: "speaker.wave.2.fill").foregroundStyle(Color.accentColor)
                            }
                        }
                    }
                }
                .onDelete { player.removeFromQueue(at: $0) }
                .onMove { player.moveInQueue(from: $0, to: $1) }
            }
            .navigationTitle("Queue")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { EditButton() }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .overlay {
                if player.queue.isEmpty {
                    ContentUnavailableView("Queue is empty", systemImage: "list.bullet")
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

struct CoverBackdrop: View {
    let url: URL
    let size: CGSize
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size.width, height: size.height)
                    .clipped()
                    .blur(radius: 70)
                    .saturation(1.3)
                    .opacity(0.6)
            }
        }
        .task(id: url) { image = await ArtworkStore.image(for: url) }
    }
}

struct LyricsView: View {
    @Environment(Player.self) private var player
    let track: Track
    @State private var lyrics: Lyrics?
    @State private var loading = true

    private var activeID: Int? {
        guard let lyrics, lyrics.isSynced else { return nil }
        return lyrics.lines.last { $0.time <= player.position + 0.25 }?.id
    }

    var body: some View {
        Group {
            if loading {
                ProgressView()
            } else if let lyrics {
                if lyrics.isSynced {
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 18) {
                                ForEach(lyrics.lines) { line in
                                    Text(line.text.isEmpty ? "♪" : line.text)
                                        .font(.title2.weight(.bold))
                                        .foregroundStyle(.white)
                                        .multilineTextAlignment(.leading)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .shadow(color: .black.opacity(0.4), radius: 6)
                                        .opacity(line.id == activeID ? 1 : 0.5)
                                        .scaleEffect(line.id == activeID ? 1 : 0.97, anchor: .leading)
                                        .animation(.smooth, value: activeID)
                                        .id(line.id)
                                        .onTapGesture { player.seek(to: line.time) }
                                }
                            }
                            .padding(.vertical, 60)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .scrollIndicators(.hidden)
                        .onChange(of: activeID) { _, id in
                            if let id { withAnimation(.smooth) { proxy.scrollTo(id, anchor: .center) } }
                        }
                    }
                } else {
                    ScrollView {
                        Text(lyrics.plain)
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(.white)
                            .shadow(color: .black.opacity(0.4), radius: 6)
                            .padding(.vertical, 24)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .scrollIndicators(.hidden)
                }
            } else {
                ContentUnavailableView("No lyrics found", systemImage: "text.quote")
            }
        }
        .task(id: track.id) {
            loading = true
            lyrics = nil
            lyrics = await SearchAPI.lyrics(for: track)
            loading = false
        }
    }
}

