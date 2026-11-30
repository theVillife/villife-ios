import Foundation

struct Track: Identifiable, Codable, Hashable {
    var id: String
    var title: String
    var artist: String
    var artistId: String
    var artwork: String
    var duration: Int
    var url: String

    var artworkURL: URL? { URL(string: artwork) }

    var durationText: String { formatTime(Double(duration)) }

    var shareURL: URL? { url.isEmpty ? nil : URL(string: url) }
}

extension Track {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        title = try container.decodeIfPresent(String.self, forKey: .title) ?? ""
        artist = try container.decodeIfPresent(String.self, forKey: .artist) ?? ""
        artistId = try container.decodeIfPresent(String.self, forKey: .artistId) ?? ""
        artwork = try container.decodeIfPresent(String.self, forKey: .artwork) ?? ""
        duration = try container.decodeIfPresent(Int.self, forKey: .duration) ?? 0
        url = try container.decodeIfPresent(String.self, forKey: .url) ?? ""
    }
}

struct Playlist: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var tracks: [Track] = []
    var remoteID: String?

    var totalDuration: Int { tracks.reduce(0) { $0 + $1.duration } }
}

struct LyricLine: Identifiable, Hashable {
    let id: Int
    let time: Double
    let text: String
}

struct Lyrics {
    var lines: [LyricLine]
    var plain: String

    var isSynced: Bool { !lines.isEmpty }
}

func formatTime(_ seconds: Double) -> String {
    guard seconds.isFinite, seconds >= 0 else { return "0:00" }
    let total = Int(seconds)
    let hours = total / 3600
    let minutes = (total % 3600) / 60
    let secs = total % 60
    if hours > 0 { return String(format: "%d:%02d:%02d", hours, minutes, secs) }
    return String(format: "%d:%02d", minutes, secs)
}

func formatLongDuration(_ seconds: Int) -> String {
    let hours = seconds / 3600
    let minutes = (seconds % 3600) / 60
    if hours > 0 { return String(format: String(localized: "%d h %d min"), hours, minutes) }
    return String(format: String(localized: "%d min"), max(minutes, 1))
}
