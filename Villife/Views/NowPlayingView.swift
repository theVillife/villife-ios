import SwiftUI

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
    @Namespace private var artSpace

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


    @ViewBuilder
    private func narrowLayout(_ track: Track, width: CGFloat, height: CGFloat) -> some View {
        if showLyrics {
            lyricsLayout(track, width: width)
                .transition(.opacity)
        } else {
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
            .transition(.opacity)
        }
    }

    private func lyricsLayout(_ track: Track, width: CGFloat) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                closeButton
                HStack(spacing: 10) {
                    ArtworkView(url: track.artworkURL, radius: 8)
                        .frame(width: 34, height: 34)
                        .matchedGeometryEffect(id: "cover", in: artSpace)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(track.title).font(.footnote.weight(.semibold)).foregroundStyle(.white).lineLimit(1)
                        Text(track.artist).font(.caption).foregroundStyle(.white.opacity(0.65)).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10)
                .frame(height: 44)
                .glassEffect(.regular, in: .capsule)
                Button {
                    withAnimation(.smooth(duration: 0.55)) { showLyrics = false }
                } label: {
                    VIcon("vl-lyrics", size: 20).foregroundStyle(Color.accentColor).frame(width: 40, height: 40)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
            }
            .padding(.top, 8)
            LyricsView(track: track)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            scrubber
            lyricsControls
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 14)
        .frame(maxWidth: min(width, 520))
        .frame(maxWidth: .infinity)
        .background { Color.black.opacity(0.55).ignoresSafeArea() }
    }

    private var lyricsControls: some View {
        HStack(spacing: 0) {
            Button {
                player.cycleRepeat()
            } label: {
                VIcon(player.repeatMode == .one ? "vl-repeat-one" : "vl-repeat", size: 20)
                    .foregroundStyle(player.repeatMode != .off ? Color.accentColor : .white.opacity(0.7))
                    .frame(maxWidth: .infinity, minHeight: 52)
            }
            Button {
                player.previous()
            } label: {
                VIcon("vl-prev", size: 24).frame(maxWidth: .infinity, minHeight: 52)
            }
            Button {
                player.togglePlay()
            } label: {
                Group {
                    if player.isLoading {
                        ProgressView()
                    } else {
                        VIcon(player.isPlaying ? "vl-pause" : "vl-play", size: 28)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 52)
            }
            Button {
                player.next()
            } label: {
                VIcon("vl-next", size: 24).frame(maxWidth: .infinity, minHeight: 52)
            }
            Button {
                player.toggleShuffle()
            } label: {
                VIcon("vl-shuffle", size: 20)
                    .foregroundStyle(player.shuffle ? Color.accentColor : .white.opacity(0.7))
                    .frame(maxWidth: .infinity, minHeight: 52)
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .padding(.horizontal, 8)
        .glassEffect(.regular, in: .capsule)
        .sensoryFeedback(.selection, trigger: player.isPlaying)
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
                .matchedGeometryEffect(id: "cover", in: artSpace)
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
            pill("vl-lyrics", active: showLyrics) { withAnimation(.smooth(duration: 0.55)) { showLyrics.toggle() } }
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
    @State private var rows: [LyricRow] = []
    @State private var loading = true
    @State private var browsing = false
    @State private var resume: Task<Void, Never>?

    private let anchor = UnitPoint(x: 0.5, y: 0.3)

    private var activeIndex: Int? {
        let time = player.position + 0.25
        return rows.lastIndex { $0.start <= time }
    }

    private let fade = LinearGradient(
        stops: [
            .init(color: .clear, location: 0),
            .init(color: .black, location: 0.06),
            .init(color: .black, location: 0.9),
            .init(color: .clear, location: 1)
        ],
        startPoint: .top,
        endPoint: .bottom
    )

    var body: some View {
        Group {
            if loading {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let lyrics {
                if lyrics.isSynced {
                    synced
                } else {
                    plain(lyrics)
                }
            } else {
                ContentUnavailableView("No lyrics found", systemImage: "text.quote")
            }
        }
        .task(id: track.id) {
            loading = true
            lyrics = nil
            rows = []
            let found = await SearchAPI.lyrics(for: track)
            lyrics = found
            rows = LyricRow.build(found?.lines ?? [])
            loading = false
        }
    }

    private var synced: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 22) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                        rowView(row, index: index)
                    }
                }
                .padding(.top, 30)
                .padding(.bottom, 280)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .simultaneousGesture(DragGesture(minimumDistance: 8).onChanged { _ in pauseFollowing() })
            .onChange(of: activeIndex) { _, index in
                guard let index, !browsing else { return }
                withAnimation(.smooth(duration: 0.8)) { proxy.scrollTo(rows[index].id, anchor: anchor) }
            }
            .onChange(of: browsing) { _, value in
                guard !value, let index = activeIndex else { return }
                withAnimation(.smooth(duration: 0.8)) { proxy.scrollTo(rows[index].id, anchor: anchor) }
            }
            .onAppear {
                guard let index = activeIndex else { return }
                proxy.scrollTo(rows[index].id, anchor: anchor)
            }
        }
        .mask(fade)
    }

    private func rowView(_ row: LyricRow, index: Int) -> some View {
        let distance = activeIndex.map { abs(index - $0) } ?? index + 1
        let active = distance == 0
        let blur: CGFloat = browsing ? 0 : min(CGFloat(distance) * 0.9, 5)
        let opacity: Double = active ? 1 : (browsing ? 0.6 : max(0.55 - Double(distance) * 0.07, 0.1))
        return content(row, active: active)
            .frame(maxWidth: .infinity, alignment: .leading)
            .scaleEffect(active || browsing ? 1 : 0.97, anchor: .leading)
            .opacity(opacity)
            .blur(radius: blur)
            .animation(.smooth(duration: 0.5), value: activeIndex)
            .animation(.smooth(duration: 0.3), value: browsing)
            .id(row.id)
            .contentShape(Rectangle())
            .onTapGesture {
                player.seek(to: row.start)
                browsing = false
            }
    }

    @ViewBuilder
    private func content(_ row: LyricRow, active: Bool) -> some View {
        switch row.kind {
        case .dots:
            IntroDots(progress: progress(row), active: active)
                .padding(.vertical, 6)
        case .line(let line):
            VStack(alignment: .leading, spacing: 4) {
                if active {
                    Text(karaoke(line.text, marks: row.marks, progress: progress(row)))
                } else {
                    Text(line.text).foregroundStyle(.white)
                }
                if let latin = line.latin {
                    Text(latin)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                }
            }
            .font(.system(size: 24, weight: .semibold))
            .tracking(-0.3)
            .lineSpacing(2)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func progress(_ row: LyricRow) -> Double {
        let span = max(row.end - row.start, 0.1)
        return min(max((player.position - row.start) / span, 0), 1)
    }

    private func karaoke(_ text: String, marks: [Double], progress: Double) -> AttributedString {
        var result = AttributedString()
        let characters = Array(text)
        for (offset, character) in characters.enumerated() {
            var piece = AttributedString(String(character))
            var fill = 0.0
            if offset + 1 < marks.count {
                let from = marks[offset]
                let to = marks[offset + 1]
                fill = min(max((progress - from) / max(to - from, 0.001), 0), 1)
            }
            piece.foregroundColor = Color.white.opacity(0.38 + 0.62 * fill)
            result.append(piece)
        }
        return result
    }

    private func plain(_ lyrics: Lyrics) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ForEach(Array(lyrics.plain.components(separatedBy: "\n\n").enumerated()), id: \.offset) { _, block in
                    Text(block)
                        .font(.system(size: 22, weight: .semibold))
                        .tracking(-0.3)
                        .foregroundStyle(.white.opacity(0.9))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.top, 30)
            .padding(.bottom, 200)
        }
        .scrollIndicators(.hidden)
        .mask(fade)
    }

    private func pauseFollowing() {
        browsing = true
        resume?.cancel()
        resume = Task {
            try? await Task.sleep(for: .seconds(3.5))
            guard !Task.isCancelled else { return }
            browsing = false
        }
    }
}

struct LyricRow: Identifiable {
    enum Kind {
        case dots
        case line(LyricLine)
    }

    let id: Int
    let start: Double
    let end: Double
    let kind: Kind
    var marks: [Double] = []

    private static let vowels = Set("aeiouyAEIOUYаеёиоуыэюяАЕЁИОУЫЭЮЯáéíóúàèìòùâêîôûäöüãõåæøœ")

    private static func weight(_ character: Character) -> Double {
        if character == " " { return 0.25 }
        if vowels.contains(character) { return 1 }
        if character.isLetter { return 0.35 }
        if character.isNumber { return 0.8 }
        return 0.1
    }

    private static func syllables(_ text: String) -> Double {
        let count = text.reduce(0.0) { $0 + (vowels.contains($1) ? 1 : 0) }
        return count > 0 ? count : max(Double(text.count) * 0.5, 1)
    }

    private static func makeMarks(for text: String) -> [Double] {
        let weights = text.map(weight)
        let total = max(weights.reduce(0, +), 0.001)
        var result: [Double] = [0]
        var running = 0.0
        for value in weights {
            running += value
            result.append(running / total)
        }
        return result
    }

    static func build(_ lines: [LyricLine]) -> [LyricRow] {
        var spoken = 0.0
        var spent = 0.0
        for (index, line) in lines.enumerated() where index + 1 < lines.count {
            let gap = lines[index + 1].time - line.time
            let text = line.text.trimmingCharacters(in: .whitespaces)
            if !text.isEmpty && gap > 0.3 && gap <= 5 {
                spoken += syllables(text)
                spent += gap
            }
        }
        let rate = spent > 0 ? min(max(spoken / spent, 2.5), 7.5) : 4.5

        var rows: [LyricRow] = []
        func add(_ start: Double, _ end: Double, _ kind: Kind, _ marks: [Double] = []) {
            rows.append(LyricRow(id: rows.count, start: start, end: end, kind: kind, marks: marks))
        }
        if let first = lines.first, first.time >= 3 { add(0, first.time, .dots) }
        for (index, line) in lines.enumerated() {
            let hasNext = index + 1 < lines.count
            let next = hasNext ? lines[index + 1].time : line.time + 8
            let gap = max(next - line.time, 0.1)
            let text = line.text.trimmingCharacters(in: .whitespaces)
            if text.isEmpty {
                if hasNext && gap >= 3 { add(line.time, next, .dots) }
                continue
            }
            let held = max(gap - 0.12, 0.2)
            let sung = gap <= 5 ? held : min(held, max(1.2, syllables(text) / rate))
            add(line.time, line.time + sung, .line(line), makeMarks(for: line.text))
            if hasNext && gap - sung >= 6 { add(line.time + sung, next, .dots) }
        }
        return rows
    }
}

struct IntroDots: View {
    let progress: Double
    let active: Bool

    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<3, id: \.self) { index in
                let fill = min(max(progress * 3 - Double(index), 0), 1)
                Circle()
                    .fill(.white.opacity(0.28 + 0.72 * fill))
                    .frame(width: 10, height: 10)
                    .scaleEffect(1 + 0.3 * fill)
            }
        }
        .scaleEffect(active ? 1.1 : 0.8, anchor: .leading)
        .animation(.smooth(duration: 0.3), value: active)
    }
}
