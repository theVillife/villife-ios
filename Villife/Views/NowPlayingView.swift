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
    @Environment(\.dismiss) private var dismiss
    @State private var scrub: Double?
    @State private var showLyrics = false
    @State private var showQueue = false
    @State private var showPlaylists = false

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width > 700 && geo.size.width > geo.size.height * 1.15
            Group {
                if let track = player.current {
                    if wide {
                        wideLayout(track, size: geo.size)
                    } else {
                        narrowLayout(track, width: geo.size.width)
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

    private func narrowLayout(_ track: Track, width: CGFloat) -> some View {
        VStack(spacing: 18) {
            grabber
            media(track)
            titleBlock(track)
            scrubber
            controls
            extras
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 12)
        .frame(maxWidth: min(width, 520))
        .frame(maxWidth: .infinity)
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
                if let url = player.current?.artworkURL {
                    AsyncImage(url: url) { phase in
                        if case .success(let image) = phase {
                            image
                                .resizable()
                                .scaledToFill()
                                .frame(width: proxy.size.width, height: proxy.size.height)
                                .clipped()
                                .blur(radius: 70)
                                .saturation(1.3)
                                .opacity(0.6)
                        }
                    }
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
            Image(systemName: "chevron.down").font(.headline).frame(width: 40, height: 40)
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
            Color.clear.frame(width: 40, height: 40)
        }
        .padding(.top, 8)
    }

    private func titleBlock(_ track: Track) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(track.title).font(.title3.weight(.bold)).foregroundStyle(.white).lineLimit(2)
                Text(track.artist).font(.body).foregroundStyle(.white.opacity(0.75)).lineLimit(1)
            }
            .shadow(color: .black.opacity(0.35), radius: 4)
            Spacer(minLength: 0)
            Button {
                library.toggleFavorite(track)
            } label: {
                Image(systemName: library.isFavorite(track) ? "heart.fill" : "heart")
                    .font(.title3)
                    .foregroundStyle(library.isFavorite(track) ? .pink : .white)
                    .frame(width: 44, height: 44)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .sensoryFeedback(.impact, trigger: library.isFavorite(track))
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
                    Image(systemName: "shuffle")
                        .font(.body.weight(.semibold))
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
                .buttonStyle(.glassProminent)
                .buttonBorderShape(.circle)
                Button {
                    player.next()
                } label: {
                    VIcon("vl-next", size: 24).frame(width: 52, height: 52)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                Button {
                    player.cycleRepeat()
                } label: {
                    Image(systemName: player.repeatMode == .one ? "repeat.1" : "repeat")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(player.repeatMode == .off ? Color.white : Color.accentColor)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
            }
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(.white)
        .sensoryFeedback(.selection, trigger: player.isPlaying)
    }

    private var extras: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 12) {
                Button {
                    withAnimation(.smooth) { showLyrics.toggle() }
                } label: {
                    Image(systemName: "quote.bubble")
                        .foregroundStyle(showLyrics ? Color.accentColor : .white)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                Menu {
                    if player.sleepEndsAt != nil {
                        Button("Turn off timer", systemImage: "moon.zzz") { player.setSleepTimer(minutes: nil) }
                        Divider()
                    }
                    ForEach([5, 15, 30, 45, 60, 90], id: \.self) { minutes in
                        Button("\(minutes) min") { player.setSleepTimer(minutes: minutes) }
                    }
                } label: {
                    Image(systemName: player.sleepEndsAt == nil ? "moon.zzz" : "moon.zzz.fill")
                        .foregroundStyle(player.sleepEndsAt == nil ? Color.white : Color.accentColor)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                RoutePicker()
                    .frame(width: 44, height: 44)
                    .glassEffect(.regular.interactive(), in: .circle)
                Button {
                    showPlaylists = true
                } label: {
                    Image(systemName: "plus.rectangle.on.rectangle")
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                Button {
                    showQueue = true
                } label: {
                    VIcon("vl-queue", size: 20).foregroundStyle(.white).frame(width: 44, height: 44)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
            }
            .frame(maxWidth: .infinity)
        }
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
