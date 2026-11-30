import Foundation
import Observation

@MainActor @Observable
final class CloudSync {
    var isSyncing = false
    var lastSync: Date?
    var failed = false

    private struct Snapshot {
        var root: [String: Any]
        var updatedAt: String
        var favorites: [Track]
        var history: [Track]
        var playlists: [Playlist]
        var rawTracks: [String: [String: Any]]
        var rawPlaylists: [String: [String: Any]]
        var skippedFavorites: [[String: Any]]
        var skippedHistory: [[String: Any]]
    }

    @ObservationIgnored private weak var account: Account?
    @ObservationIgnored private weak var library: Library?
    @ObservationIgnored private weak var connectivity: Connectivity?
    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private var debounce: Task<Void, Never>?
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var changes = 0
    @ObservationIgnored private var running = false

    func attach(account: Account, library: Library, connectivity: Connectivity) {
        self.account = account
        self.library = library
        self.connectivity = connectivity
        library.onChange = { [weak self] in self?.markDirty() }
    }

    func start() {
        loop?.cancel()
        guard account?.isSignedIn == true else { return }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                await self?.run()
                try? await Task.sleep(for: .seconds(45))
            }
        }
    }

    func stop() {
        loop?.cancel()
        loop = nil
        debounce?.cancel()
    }

    func syncNow() {
        Task { await run() }
    }

    private var userID: String { account?.profile?.id ?? "" }
    private var seenKey: String { "cloudSeen." + userID }
    private var dirtyKey: String { "cloudDirty." + userID }
    private var seen: String {
        get { defaults.string(forKey: seenKey) ?? "" }
        set { defaults.set(newValue, forKey: seenKey) }
    }
    private var dirty: Bool {
        get { defaults.bool(forKey: dirtyKey) }
        set { defaults.set(newValue, forKey: dirtyKey) }
    }

    private func markDirty() {
        guard account?.isSignedIn == true else { return }
        dirty = true
        changes += 1
        debounce?.cancel()
        debounce = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.5))
            if Task.isCancelled { return }
            await self?.run()
        }
    }

    func run() async {
        guard !running, let account, let token = account.token, let user = account.profile,
              let library, connectivity?.isOnline ?? true else { return }
        running = true
        isSyncing = true
        defer {
            running = false
            isSyncing = false
        }
        do {
            let remote = try await fetch(userID: user.id, token: token)
            let counter = changes
            var shouldPush = false
            var base = remote
            if let remote {
                if remote.updatedAt != seen {
                    if !dirty && !(seen.isEmpty && !library.isEmpty) {
                        apply(remote, to: library)
                        seen = remote.updatedAt
                    } else {
                        let merged = merge(remote, with: library)
                        library.replaceFromSync(favorites: merged.favorites, playlists: merged.playlists, history: merged.history)
                        shouldPush = true
                    }
                } else if dirty {
                    shouldPush = true
                }
            } else if dirty || !library.isEmpty {
                shouldPush = true
            }
            if shouldPush {
                try await push(base: &base, library: library, userID: user.id, token: token)
                if let refreshed = try await fetch(userID: user.id, token: token) {
                    seen = refreshed.updatedAt
                }
                if changes == counter { dirty = false }
            }
            lastSync = Date()
            failed = false
        } catch let error as AccountError where error.message == "401" {
            account.signOut()
            stop()
        } catch {
            failed = true
        }
    }

    private func fetch(userID: String, token: String) async throws -> Snapshot? {
        let result = try await AccountAPI.request("GET", "/sync/" + userID, token: token)
        if result.status == 401 { throw AccountError(message: "401") }
        guard result.status == 200,
              let object = try JSONSerialization.jsonObject(with: result.data) as? [String: Any] else {
            throw AccountError(message: "sync")
        }
        guard let root = object["data"] as? [String: Any] else { return nil }
        let updatedAt = object["updatedAt"] as? String ?? ""
        var rawTracks: [String: [String: Any]] = [:]
        let favorites = parseTracks(root["favorites"], raw: &rawTracks)
        let history = parseTracks(root["history"], raw: &rawTracks)
        var playlists: [Playlist] = []
        var rawPlaylists: [String: [String: Any]] = [:]
        for case let item as [String: Any] in (root["playlists"] as? [Any]) ?? [] {
            let title = text(item["title"]) ?? text(item["name"]) ?? ""
            let rid = text(item["id"]) ?? "pl-" + AppFiles.hash(title)
            let parsed = parseTracks(item["tracks"], raw: &rawTracks)
            var playlist = Playlist(name: title, tracks: parsed.tracks)
            if let uuid = UUID(uuidString: rid) { playlist.id = uuid }
            playlist.remoteID = rid
            playlists.append(playlist)
            rawPlaylists[rid] = item
        }
        return Snapshot(
            root: root,
            updatedAt: updatedAt,
            favorites: favorites.tracks,
            history: history.tracks,
            playlists: playlists,
            rawTracks: rawTracks,
            rawPlaylists: rawPlaylists,
            skippedFavorites: favorites.skipped,
            skippedHistory: history.skipped
        )
    }

    private func push(base: inout Snapshot?, library: Library, userID: String, token: String) async throws {
        var root = base?.root ?? [:]
        let rawTracks = base?.rawTracks ?? [:]
        let rawPlaylists = base?.rawPlaylists ?? [:]
        root["favorites"] = encode(library.favorites, raw: rawTracks) + (base?.skippedFavorites ?? [])
        root["history"] = encode(library.history, raw: rawTracks) + (base?.skippedHistory ?? [])
        root["playlists"] = library.playlists.map { playlist -> [String: Any] in
            let key = playlist.remoteID ?? playlist.id.uuidString
            var item = rawPlaylists[key] ?? [:]
            item["id"] = key
            item["title"] = playlist.name
            if item["type"] == nil { item["type"] = "playlist" }
            let kept = ((item["tracks"] as? [Any]) ?? []).compactMap { $0 as? [String: Any] }.filter { text($0["id"]) == nil }
            item["tracks"] = encode(playlist.tracks, raw: rawTracks) + kept
            return item
        }
        let result = try await AccountAPI.request("PUT", "/sync/" + userID, body: ["data": root], token: token)
        if result.status == 401 { throw AccountError(message: "401") }
        guard (200..<300).contains(result.status) else { throw AccountError(message: "sync") }
    }

    private func apply(_ snapshot: Snapshot, to library: Library) {
        library.replaceFromSync(favorites: snapshot.favorites, playlists: snapshot.playlists, history: snapshot.history)
    }

    private func merge(_ remote: Snapshot, with library: Library) -> (favorites: [Track], playlists: [Playlist], history: [Track]) {
        func union(_ first: [Track], _ second: [Track]) -> [Track] {
            var seenIDs = Set<String>()
            return (first + second).filter { seenIDs.insert($0.id).inserted }
        }
        var playlists = library.playlists
        let known = Set(playlists.map { $0.remoteID ?? $0.id.uuidString })
        playlists += remote.playlists.filter { !known.contains($0.remoteID ?? $0.id.uuidString) }
        return (
            union(library.favorites, remote.favorites),
            playlists,
            Array(union(library.history, remote.history).prefix(100))
        )
    }

    private func encode(_ tracks: [Track], raw: [String: [String: Any]]) -> [[String: Any]] {
        tracks.map { track in
            var item = raw[track.id] ?? [:]
            item["id"] = track.id
            let fields: [(String, String)] = [
                ("title", track.title),
                ("artist", track.artist),
                ("artistId", track.artistId),
                ("artwork", track.artwork),
                ("url", track.url)
            ]
            for (key, value) in fields where !value.isEmpty || item[key] != nil {
                item[key] = value
            }
            if track.duration > 0 || item["duration"] != nil { item["duration"] = track.duration }
            return item
        }
    }

    private func parseTracks(_ value: Any?, raw: inout [String: [String: Any]]) -> (tracks: [Track], skipped: [[String: Any]]) {
        var tracks: [Track] = []
        var skipped: [[String: Any]] = []
        var seenIDs = Set<String>()
        for case let item as [String: Any] in (value as? [Any]) ?? [] {
            guard let id = text(item["id"]), !id.isEmpty else {
                skipped.append(item)
                continue
            }
            guard seenIDs.insert(id).inserted else { continue }
            var clean: [String: Any] = ["id": id]
            for key in ["title", "artist", "artistId", "url"] {
                if let string = text(item[key]) { clean[key] = string }
            }
            if let artwork = text(item["artwork"]) ?? text(item["cover"]) { clean["artwork"] = artwork }
            if let number = item["duration"] as? NSNumber { clean["duration"] = number.intValue }
            guard let data = try? JSONSerialization.data(withJSONObject: clean),
                  let track = try? JSONDecoder().decode(Track.self, from: data) else {
                skipped.append(item)
                continue
            }
            raw[id] = item
            tracks.append(track)
        }
        return (tracks, skipped)
    }

    private func text(_ value: Any?) -> String? {
        if let string = value as? String { return string.isEmpty ? nil : string }
        if let number = value as? NSNumber { return number.stringValue }
        return nil
    }
}
