import SwiftUI

struct HomeHero: View {
    @Environment(Player.self) private var player
    @Environment(Library.self) private var library
    @Environment(Downloads.self) private var downloads
    @Environment(Connectivity.self) private var connectivity

    var mix: [Track] {
        var seen = Set<String>()
        let pool = library.favorites + library.history + (connectivity.isOnline ? [] : downloads.tracks)
        let unique = pool.filter { seen.insert($0.id).inserted }
        return connectivity.isOnline ? unique : unique.filter { downloads.contains($0.id) }
    }

    private var featured: Track? { player.current ?? mix.first }

    private func toggle() {
        if let current = player.current {
            if player.isPlaying { player.pause() } else if player.isLoading { player.togglePlay() } else { player.resume() }
            _ = current
        } else {
            Task { await MixBuilder.start(player: player, base: mix, online: connectivity.isOnline) }
        }
    }

    var body: some View {
        VStack(spacing: 22) {
            Text(featured?.artist ?? "Villife")
                .font(.system(size: 60, weight: .heavy, design: .rounded))
                .minimumScaleFactor(0.45)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 20)
            ArtworkView(url: featured?.artworkURL, radius: 34)
                .frame(width: 250, height: 250)
                .shadow(color: .black.opacity(0.4), radius: 30, y: 16)
            if let featured {
                VStack(spacing: 4) {
                    Text(featured.title).font(.title3.weight(.semibold)).lineLimit(1)
                    Text(connectivity.isOnline ? LocalizedStringKey("My taste") : LocalizedStringKey("Offline mix"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 24)
            }
            controlPill
        }
        .padding(.top, 8)
    }

    private var controlPill: some View {
        HStack(spacing: 6) {
            if let track = featured {
                Button {
                    library.toggleFavorite(track)
                } label: {
                    VIcon(library.isFavorite(track) ? "vl-heart-fill" : "vl-heart", size: 24)
                        .foregroundStyle(library.isFavorite(track) ? Color.accentColor : Color.primary)
                        .frame(width: 56, height: 56)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Favorite")
            }
            Button(action: toggle) {
                Group {
                    if player.isLoading {
                        ProgressView().tint(.white)
                    } else {
                        VIcon(player.isPlaying ? "vl-pause" : "vl-play", size: 30)
                    }
                }
                .foregroundStyle(.white)
                .frame(width: 76, height: 76)
                .background(Circle().fill(Color.accentColor))
            }
            .buttonStyle(.plain)
            .disabled(mix.isEmpty && player.current == nil)
            .accessibilityLabel("Play")
            Button {
                if player.current != nil { player.next() } else { Task { await MixBuilder.start(player: player, base: mix, online: connectivity.isOnline) } }
            } label: {
                VIcon("vl-next", size: 24)
                    .frame(width: 56, height: 56)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Next")
        }
        .padding(6)
        .glassEffect(.regular, in: .capsule)
    }
}

struct HomeView: View {
    @Environment(Player.self) private var player
    @Environment(Library.self) private var library
    @Environment(Downloads.self) private var downloads
    @Environment(Connectivity.self) private var connectivity
    @Binding var selection: AppTab
    var openMenu: () -> Void = {}
    @State private var scanning = false
    @AppStorage("shakeShuffle") private var shakeShuffle = true

    private var recent: [Track] { Array(library.history.prefix(15)) }
    private var favorites: [Track] { Array(library.favorites.prefix(6)) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    HomeHero()
                    if library.history.isEmpty && library.favorites.isEmpty && downloads.items.isEmpty {
                        VStack(spacing: 12) {
                            Text("Find a track and it will show up here.")
                                .foregroundStyle(.secondary)
                            Button("Open search") { selection = .search }
                                .buttonStyle(.glass)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal)
                    }
                    waves
                    if !recent.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Recently played").font(.title2.bold()).padding(.horizontal)
                            ScrollView(.horizontal, showsIndicators: false) {
                                LazyHStack(alignment: .top, spacing: 14) {
                                    ForEach(recent) { track in
                                        Button {
                                            player.play(track, in: recent)
                                        } label: {
                                            VStack(alignment: .leading, spacing: 6) {
                                                ArtworkView(url: track.artworkURL, radius: 20)
                                                    .frame(width: 150, height: 150)
                                                Text(track.title)
                                                    .font(.subheadline.weight(.semibold))
                                                    .lineLimit(1)
                                                Text(track.artist)
                                                    .font(.footnote)
                                                    .foregroundStyle(.secondary)
                                                    .lineLimit(1)
                                            }
                                            .frame(width: 150, alignment: .leading)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.horizontal)
                            }
                        }
                    }
                    if !favorites.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Favorites").font(.title2.bold()).padding(.horizontal)
                            VStack(spacing: 14) {
                                ForEach(favorites) { track in
                                    TrackRow(track: track, list: library.favorites)
                                }
                            }
                            .padding(.horizontal)
                        }
                    }
                }
                .padding(.bottom, 24)
            }
            .appScreen()
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                HStack {
                    Button(action: openMenu) {
                        VIcon("vl-menu", size: 22)
                            .frame(width: 44, height: 44)
                            .glassEffect(.regular.interactive(), in: .circle)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Menu")
                    Spacer()
                    Button {
                        scanning = true
                    } label: {
                        VIcon("vl-qr", size: 22)
                            .frame(width: 44, height: 44)
                            .glassEffect(.regular.interactive(), in: .circle)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Scan QR code")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
            }
            .sheet(isPresented: $scanning) { QRScannerSheet() }
            .onReceive(NotificationCenter.default.publisher(for: .villifeShake)) { _ in
                guard shakeShuffle, selection == .home else { return }
                var seen = Set<String>()
                let pool = (library.favorites + library.history + downloads.tracks).filter { seen.insert($0.id).inserted }
                let playable = connectivity.isOnline ? pool : pool.filter { downloads.contains($0.id) }
                if !playable.isEmpty { player.start(queue: playable, shuffled: true) }
            }
        }
    }

    @ViewBuilder
    private var waves: some View {
        let favoriteList = library.favorites
        let offline = downloads.tracks
        let history = library.history
        if !favoriteList.isEmpty || !history.isEmpty || !offline.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    if !favoriteList.isEmpty || !history.isEmpty {
                        WaveCard(title: "My Mix", subtitle: String(localized: "Similar tracks"), colors: [.pink, .orange]) {
                            Task { await MixBuilder.start(player: player, base: favoriteList + history, online: connectivity.isOnline) }
                        }
                    }
                    if !favoriteList.isEmpty {
                        WaveCard(title: "Favorites", subtitle: "\(favoriteList.count)", colors: [.blue, .cyan]) {
                            player.start(queue: favoriteList, shuffled: true)
                        }
                    }
                    if !history.isEmpty {
                        WaveCard(title: "Recently played", subtitle: "\(history.count)", colors: [.indigo, .purple]) {
                            player.start(queue: history, shuffled: true)
                        }
                    }
                    if !offline.isEmpty {
                        WaveCard(title: "Downloads", subtitle: "\(offline.count)", colors: [.green, .mint]) {
                            player.start(queue: offline, shuffled: true)
                        }
                    }
                }
                .padding(.horizontal)
            }
        }
    }
}


enum MixBuilder {
    static func similar(to base: [Track], limit: Int = 3) async -> [Track] {
        var artists: [String] = []
        for track in base.shuffled() where !track.artist.isEmpty && !artists.contains(track.artist) {
            artists.append(track.artist)
            if artists.count == limit { break }
        }
        var known = Set(base.map(\.id))
        var result: [Track] = []
        for artist in artists {
            guard let found = try? await SearchAPI.search(artist) else { continue }
            for track in found.prefix(8) where known.insert(track.id).inserted {
                result.append(track)
            }
        }
        return result
    }

    @MainActor
    static func start(player: Player, base: [Track], online: Bool) async {
        var seen = Set<String>()
        var queue = base.filter { seen.insert($0.id).inserted }
        if online { queue += await similar(to: queue) }
        guard !queue.isEmpty else { return }
        player.start(queue: queue, shuffled: true)
    }
}
