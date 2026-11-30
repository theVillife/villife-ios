import Foundation
import Observation

struct DownloadedTrack: Codable, Identifiable, Hashable {
    var track: Track
    var file: String
    var manual: Bool
    var auto: Bool
    var bytes: Int64

    var id: String { track.id }
}

private enum DownloadError: Error {
    case badResponse
    case unsupported
}

@MainActor @Observable
final class Downloads {
    var items: [DownloadedTrack] = []
    var active: Set<String> = []
    var failed: Set<String> = []

    @ObservationIgnored private var tasks: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var manualRequests: Set<String> = []
    @ObservationIgnored private let indexURL: URL

    init() {
        let directory = AppFiles.downloads
        indexURL = directory.appendingPathComponent("index.json")
        if let leftovers = try? FileManager.default.contentsOfDirectory(at: AppFiles.staging, includingPropertiesForKeys: nil) {
            leftovers.forEach { try? FileManager.default.removeItem(at: $0) }
        }
        if let data = try? Data(contentsOf: indexURL),
           let stored = try? JSONDecoder().decode([DownloadedTrack].self, from: data) {
            items = stored.filter { FileManager.default.fileExists(atPath: directory.appendingPathComponent($0.file).path) }
            if items.count != stored.count { save() }
        }
    }

    var totalBytes: Int64 { items.reduce(0) { $0 + $1.bytes } }

    var tracks: [Track] { items.map(\.track) }

    func contains(_ id: String) -> Bool {
        items.contains { $0.track.id == id }
    }

    func isDownloading(_ id: String) -> Bool { active.contains(id) }

    func fileURL(for id: String) -> URL? {
        guard let item = items.first(where: { $0.track.id == id }) else { return nil }
        let url = AppFiles.downloads.appendingPathComponent(item.file)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    func download(_ track: Track, manual: Bool = true) {
        guard !track.id.isEmpty else { return }
        if let position = items.firstIndex(where: { $0.track.id == track.id }) {
            if manual && !items[position].manual {
                items[position].manual = true
                save()
            }
            return
        }
        if manual { manualRequests.insert(track.id) }
        guard tasks[track.id] == nil else { return }
        active.insert(track.id)
        failed.remove(track.id)
        tasks[track.id] = Task { [weak self] in
            await self?.fetch(track, auto: !manual)
        }
    }

    func downloadAll(_ list: [Track]) {
        list.forEach { download($0, manual: true) }
    }

    func remove(_ track: Track) {
        manualRequests.remove(track.id)
        tasks[track.id]?.cancel()
        tasks[track.id] = nil
        active.remove(track.id)
        guard let position = items.firstIndex(where: { $0.track.id == track.id }) else { return }
        delete(items.remove(at: position))
        save()
    }

    func removeAll() {
        tasks.values.forEach { $0.cancel() }
        tasks = [:]
        active = []
        manualRequests = []
        items.forEach(delete)
        items = []
        save()
    }

    func sync(favorites: [Track], enabled: Bool, online: Bool) {
        let favoriteIDs = Set(favorites.map(\.id))
        var changed = false
        for position in items.indices where items[position].auto && !favoriteIDs.contains(items[position].track.id) {
            items[position].auto = false
            changed = true
        }
        let dropped = items.filter { !$0.manual && !$0.auto }
        if !dropped.isEmpty {
            items.removeAll { !$0.manual && !$0.auto }
            dropped.forEach(delete)
            changed = true
        }
        if changed { save() }
        guard enabled, online else { return }
        for track in favorites where !contains(track.id) && tasks[track.id] == nil && !failed.contains(track.id) {
            download(track, manual: false)
        }
    }

    func retryFailed(favorites: [Track], enabled: Bool, online: Bool) {
        failed = []
        sync(favorites: favorites, enabled: enabled, online: online)
    }

    private func delete(_ item: DownloadedTrack) {
        try? FileManager.default.removeItem(at: AppFiles.downloads.appendingPathComponent(item.file))
        if let url = item.track.artworkURL { ArtworkStore.remove(for: url) }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(items) else { return }
        try? data.write(to: indexURL, options: .atomic)
    }

    private func fetch(_ track: Track, auto: Bool) async {
        defer {
            tasks[track.id] = nil
            active.remove(track.id)
            manualRequests.remove(track.id)
        }
        do {
            var request = URLRequest(url: SearchAPI.streamURL(for: track))
            request.timeoutInterval = 90
            let (temporary, response) = try await URLSession.shared.download(for: request)
            if Task.isCancelled {
                try? FileManager.default.removeItem(at: temporary)
                return
            }
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                try? FileManager.default.removeItem(at: temporary)
                throw DownloadError.badResponse
            }
            let mime = (response.mimeType ?? "").lowercased()
            if mime.hasPrefix("text") || mime.contains("json") || mime.contains("mpegurl") {
                try? FileManager.default.removeItem(at: temporary)
                throw DownloadError.unsupported
            }
            let name = AppFiles.hash(track.id) + "." + Self.fileExtension(mime: mime, suggested: response.suggestedFilename)
            let destination = AppFiles.downloads.appendingPathComponent(name)
            try? FileManager.default.removeItem(at: destination)
            try FileManager.default.moveItem(at: temporary, to: destination)
            let size = (try? destination.resourceValues(forKeys: [.fileSizeKey]).fileSize).flatMap { $0 } ?? 0
            guard size > 20_000 else {
                try? FileManager.default.removeItem(at: destination)
                throw DownloadError.badResponse
            }
            if let artwork = track.artworkURL, ArtworkStore.localImage(for: artwork) == nil,
               let (data, reply) = try? await URLSession.shared.data(from: artwork),
               (reply as? HTTPURLResponse)?.statusCode == 200 {
                ArtworkStore.save(data, for: artwork)
            }
            if Task.isCancelled {
                try? FileManager.default.removeItem(at: destination)
                return
            }
            let manual = manualRequests.contains(track.id) || !auto
            items.removeAll { $0.track.id == track.id }
            items.insert(DownloadedTrack(track: track, file: name, manual: manual, auto: auto, bytes: Int64(size)), at: 0)
            save()
        } catch {
            if Task.isCancelled || (error as? URLError)?.code == .cancelled { return }
            failed.insert(track.id)
        }
    }

    private static func fileExtension(mime: String, suggested: String?) -> String {
        switch mime {
        case "audio/mpeg", "audio/mp3": return "mp3"
        case "audio/mp4", "audio/x-m4a", "audio/m4a", "video/mp4": return "m4a"
        case "audio/aac", "audio/aacp": return "aac"
        case "audio/wav", "audio/x-wav", "audio/wave": return "wav"
        case "audio/flac", "audio/x-flac": return "flac"
        case "audio/ogg", "application/ogg": return "ogg"
        case "audio/webm", "video/webm": return "webm"
        default:
            let ext = ((suggested ?? "") as NSString).pathExtension.lowercased()
            return ["mp3", "m4a", "aac", "wav", "flac", "ogg", "webm", "mp4"].contains(ext) ? ext : "m4a"
        }
    }
}

func formatBytes(_ bytes: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
}
