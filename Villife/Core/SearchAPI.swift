import Foundation

enum APIError: LocalizedError {
    case badResponse
    case rateLimited
    case server(String)

    var errorDescription: String? {
        switch self {
        case .badResponse: return String(localized: "The server returned an unexpected response")
        case .rateLimited: return String(localized: "Too many requests, try again in a minute")
        case .server(let message): return message
        }
    }
}

private struct ErrorBody: Decodable {
    let error: String
}

private struct LRCResponse: Decodable {
    let plainLyrics: String?
    let syncedLyrics: String?
}

enum SearchAPI {
    static let defaultBase = "https://villife-search.telesamafia.workers.dev"

    static var base: URL {
        let stored = UserDefaults.standard.string(forKey: "workerBase") ?? ""
        let trimmed = stored.trimmingCharacters(in: .whitespacesAndNewlines)
        if let custom = URL(string: trimmed), !trimmed.isEmpty, custom.scheme == "https" { return custom }
        return URL(string: defaultBase)!
    }

    static func endpoint(_ path: String, _ items: [URLQueryItem] = []) -> URL {
        var components = URLComponents(url: base, resolvingAgainstBaseURL: false)!
        components.path = path
        components.queryItems = items.isEmpty ? nil : items
        return components.url!
    }

    static func streamURL(for track: Track) -> URL {
        endpoint("/stream", [URLQueryItem(name: "id", value: track.id)])
    }

    static func search(_ query: String) async throws -> [Track] {
        var request = URLRequest(url: endpoint("/search", [URLQueryItem(name: "q", value: query)]))
        request.timeoutInterval = 20
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw APIError.badResponse }
        if http.statusCode == 429 { throw APIError.rateLimited }
        if let tracks = try? JSONDecoder().decode([Track].self, from: data), http.statusCode == 200 {
            return tracks.filter { !$0.id.isEmpty && !$0.title.isEmpty }
        }
        if let body = try? JSONDecoder().decode(ErrorBody.self, from: data) { throw APIError.server(body.error) }
        throw APIError.badResponse
    }

    static func warm() async {
        _ = try? await URLSession.shared.data(from: endpoint("/warm"))
    }

    static func lyrics(for track: Track) async -> Lyrics? {
        let title = cleanTitle(track.title)
        var getItems = [
            URLQueryItem(name: "track_name", value: title),
            URLQueryItem(name: "artist_name", value: track.artist)
        ]
        if track.duration > 0 { getItems.append(URLQueryItem(name: "duration", value: String(track.duration))) }
        if let found = await fetchLyrics("https://lrclib.net/api/get", getItems, array: false) { return found }
        let searchItems = [
            URLQueryItem(name: "track_name", value: title),
            URLQueryItem(name: "artist_name", value: track.artist)
        ]
        return await fetchLyrics("https://lrclib.net/api/search", searchItems, array: true)
    }

    private static func fetchLyrics(_ address: String, _ items: [URLQueryItem], array: Bool) async -> Lyrics? {
        guard var components = URLComponents(string: address) else { return nil }
        components.queryItems = items
        guard let url = components.url else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue("Villife iOS", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        let body: LRCResponse?
        if array {
            body = (try? JSONDecoder().decode([LRCResponse].self, from: data))?.first { ($0.syncedLyrics ?? $0.plainLyrics ?? "").isEmpty == false }
        } else {
            body = try? JSONDecoder().decode(LRCResponse.self, from: data)
        }
        guard let body else { return nil }
        let lines = parse(body.syncedLyrics ?? "")
        let plain = body.plainLyrics ?? lines.map(\.text).joined(separator: "\n")
        if lines.isEmpty && plain.isEmpty { return nil }
        return Lyrics(lines: lines, plain: plain)
    }

    private static func cleanTitle(_ title: String) -> String {
        let pattern = #"[\(\[][^\)\]]*(official|lyric|audio|video|visualizer|hd|4k)[^\)\]]*[\)\]]"#
        let range = NSRange(title.startIndex..., in: title)
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return title }
        let cleaned = regex.stringByReplacingMatches(in: title, range: range, withTemplate: "")
        return cleaned.trimmingCharacters(in: .whitespaces)
    }

    private static func parse(_ text: String) -> [LyricLine] {
        guard !text.isEmpty,
              let regex = try? NSRegularExpression(pattern: #"^\[(\d{1,3}):(\d{1,2}(?:\.\d{1,3})?)\]\s*(.*)$"#) else { return [] }
        var result: [LyricLine] = []
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            let range = NSRange(line.startIndex..., in: line)
            guard let match = regex.firstMatch(in: line, range: range),
                  let minutesRange = Range(match.range(at: 1), in: line),
                  let secondsRange = Range(match.range(at: 2), in: line),
                  let textRange = Range(match.range(at: 3), in: line),
                  let minutes = Double(line[minutesRange]),
                  let seconds = Double(line[secondsRange]) else { continue }
            result.append(LyricLine(id: result.count, time: minutes * 60 + seconds, text: String(line[textRange])))
        }
        return result
    }
}
