import SwiftUI

struct ArtistInfo: Identifiable, Hashable {
    var id: String
    var name: String
    var artwork: String
    var tracks: [Track]

    var artworkURL: URL? { URL(string: artwork) }
}

enum FollowedArtists {
    static func parse(_ raw: String) -> [ArtistInfo] {
        raw.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard parts.count >= 2, !parts[0].isEmpty else { return nil }
            return ArtistInfo(id: parts[0], name: parts[1], artwork: parts.count > 2 ? parts[2] : "", tracks: [])
        }
    }

    static func encode(_ list: [ArtistInfo]) -> String {
        func clean(_ value: String) -> String {
            value.replacingOccurrences(of: "\t", with: " ").replacingOccurrences(of: "\n", with: " ")
        }
        return list.map { [clean($0.id), clean($0.name), clean($0.artwork)].joined(separator: "\t") }.joined(separator: "\n")
    }
}

extension Library {
    var artists: [ArtistInfo] {
        var order: [String] = []
        var groups: [String: ArtistInfo] = [:]
        for track in favorites + history where !track.artist.isEmpty {
            let key = track.artistId.isEmpty ? track.artist.lowercased() : track.artistId
            if var info = groups[key] {
                if !info.tracks.contains(where: { $0.id == track.id }) { info.tracks.append(track) }
                if info.artwork.isEmpty { info.artwork = track.artwork }
                groups[key] = info
            } else {
                order.append(key)
                groups[key] = ArtistInfo(id: key, name: track.artist, artwork: track.artwork, tracks: [track])
            }
        }
        return order.compactMap { groups[$0] }.sorted { $0.tracks.count > $1.tracks.count }
    }
}

struct RoundAction: View {
    let icon: String
    var prominent = false
    var size: CGFloat = 52
    let label: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VIcon(icon, size: size * 0.46)
                .foregroundStyle(prominent ? Color.white : Color.primary)
                .frame(width: size, height: size)
                .background {
                    if prominent {
                        Circle().fill(Color.accentColor)
                    } else {
                        Circle().fill(.clear).glassEffect(.regular.interactive(), in: .circle)
                    }
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
    }
}

struct WaveCard: View {
    let title: LocalizedStringKey
    let subtitle: String
    let colors: [Color]
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .bottomLeading) {
                LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                VIcon("vl-wave", size: 96)
                    .foregroundStyle(.white.opacity(0.22))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(8)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline.weight(.bold))
                    Text(subtitle).font(.caption).opacity(0.85)
                }
                .foregroundStyle(.white)
                .padding(14)
            }
            .frame(width: 150, height: 150)
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct ArtistBubble: View {
    let artist: ArtistInfo

    var body: some View {
        VStack(spacing: 8) {
            ArtworkView(url: artist.artworkURL, radius: 60)
                .frame(width: 96, height: 96)
                .clipShape(Circle())
            Text(artist.name)
                .font(.footnote.weight(.medium))
                .lineLimit(1)
                .frame(width: 96)
        }
    }
}

struct ArtworkHero: View {
    let url: URL?
    var height: CGFloat = 380
    var blur: CGFloat = 0
    @State private var tint: Color = .black

    var body: some View {
        ArtworkView(url: url, radius: 0)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .scaleEffect(blur > 0 ? 1.3 : 1)
            .blur(radius: blur)
            .clipped()
            .overlay {
                LinearGradient(
                    colors: [.clear, tint.opacity(0.35), tint.opacity(0.7), Color.black.opacity(0.92)],
                    startPoint: .center,
                    endPoint: .bottom
                )
            }
            .task(id: url) {
                guard let url, let image = await ArtworkStore.image(for: url) else { return }
                withAnimation(.smooth(duration: 0.6)) { tint = image.averageColor }
            }
    }
}

struct PlaylistMenuSheet: View {
    @Environment(Player.self) private var player
    @Environment(\.dismiss) private var dismiss
    let title: String
    let tracks: [Track]

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack(spacing: 14) {
                ArtworkView(url: tracks.first?.artworkURL, radius: 12).frame(width: 72, height: 72)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.title3.weight(.bold))
                    Text("\(tracks.count) tracks · \(formatLongDuration(tracks.reduce(0) { $0 + $1.duration }))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            Button {
                player.start(queue: tracks, shuffled: true)
                dismiss()
            } label: {
                VStack(spacing: 2) {
                    Text("Mix by playlist").font(.subheadline)
                    HStack(spacing: 6) {
                        VIcon("vl-play", size: 16)
                        Text(title).font(.title3.weight(.bold))
                    }
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 64)
                .background(
                    LinearGradient(colors: [.blue, .purple, .pink], startPoint: .leading, endPoint: .trailing),
                    in: RoundedRectangle(cornerRadius: 22, style: .continuous)
                )
            }
            .buttonStyle(.plain)
            ShareLink(item: tracks.map { $0.artist + " — " + $0.title }.joined(separator: "\n")) {
                HStack(spacing: 16) {
                    VIcon("vl-share", size: 24)
                    Text("Share").font(.body)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            HStack(spacing: 16) {
                RoutePicker().frame(width: 28, height: 28)
                Text("Listen on device").font(.body)
                Spacer(minLength: 0)
            }
        }
        .padding(20)
        .frame(maxHeight: .infinity, alignment: .top)
        .presentationDetents([.medium])
    }
}

struct ListHeroRow<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }
}

struct OnlineArtistTracks {
    static func load(for artist: ArtistInfo) async -> [Track] {
        guard let found = try? await SearchAPI.search(artist.name) else { return [] }
        let name = artist.name.lowercased()
        return found.filter { $0.artist.lowercased().contains(name) || name.contains($0.artist.lowercased()) }
    }
}
