import SwiftUI

struct HomeHero: View {
    @Environment(Appearance.self) private var appearance
    @Environment(Player.self) private var player
    @Environment(Library.self) private var library

    private var mix: [Track] {
        var seen = Set<String>()
        return (library.favorites + library.history).filter { seen.insert($0.id).inserted }
    }

    private func greeting(at date: Date) -> LocalizedStringKey {
        switch Calendar.current.component(.hour, from: date) {
        case 5..<12: return "Good morning,"
        case 12..<18: return "Good afternoon,"
        case 18..<23: return "Good evening,"
        default: return "Good night,"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            TimelineView(.everyMinute) { context in
                VStack(alignment: .leading, spacing: 0) {
                    Text(greeting(at: context.date))
                    if appearance.displayName.isEmpty {
                        Text("this is for") + Text(" ") + Text("you").foregroundStyle(Color.accentColor)
                    } else {
                        Text(appearance.displayName).foregroundStyle(Color.accentColor).lineLimit(2)
                    }
                }
                .font(.largeTitle.weight(.bold))
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Text("My taste")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button {
                player.start(queue: mix, shuffled: true)
            } label: {
                Label("Play", systemImage: "play.fill")
                    .padding(.horizontal, 8)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .disabled(mix.isEmpty)
        }
        .padding(.horizontal)
        .padding(.top, 8)
    }
}

struct HomeView: View {
    @Environment(Player.self) private var player
    @Environment(Library.self) private var library
    @Binding var selection: AppTab

    private var recent: [Track] { Array(library.history.prefix(15)) }
    private var favorites: [Track] { Array(library.favorites.prefix(6)) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    HomeHero()
                    if library.history.isEmpty && library.favorites.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Find a track and it will show up here.")
                                .foregroundStyle(.secondary)
                            Button("Open search") { selection = .search }
                                .buttonStyle(.glass)
                        }
                        .padding(.horizontal)
                    }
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
                                                ArtworkView(url: track.artworkURL, radius: 14)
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
                            PlayShuffleBar(tracks: library.favorites).padding(.horizontal)
                            VStack(spacing: 14) {
                                ForEach(favorites) { track in
                                    TrackRow(track: track, list: library.favorites)
                                }
                            }
                            .padding(.horizontal)
                        }
                    }
                }
                .padding(.bottom)
            }
            .appScreen()
            .navigationTitle("Home")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
