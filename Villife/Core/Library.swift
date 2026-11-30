import Foundation
import Observation
import SwiftUI

struct LibraryFile: Codable {
    var favorites: [Track] = []
    var playlists: [Playlist] = []
    var history: [Track] = []
    var recentSearches: [String] = []
}

@MainActor @Observable
final class Library {
    var favorites: [Track] = []
    var playlists: [Playlist] = []
    var history: [Track] = []
    var recentSearches: [String] = []

    @ObservationIgnored private let fileURL: URL
    @ObservationIgnored var onChange: (() -> Void)?

    init() {
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        fileURL = directory.appendingPathComponent("library.json")
        load()
    }

    func isFavorite(_ track: Track) -> Bool {
        favorites.contains { $0.id == track.id }
    }

    func toggleFavorite(_ track: Track) {
        if let position = favorites.firstIndex(where: { $0.id == track.id }) {
            favorites.remove(at: position)
        } else {
            favorites.insert(track, at: 0)
        }
        save()
    }

    func removeFavorites(at offsets: IndexSet) {
        favorites.remove(atOffsets: offsets)
        save()
    }

    @discardableResult
    func createPlaylist(named name: String, with track: Track? = nil) -> Playlist {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        var playlist = Playlist(name: trimmed.isEmpty ? String(localized: "New playlist") : trimmed)
        if let track { playlist.tracks.append(track) }
        playlists.insert(playlist, at: 0)
        save()
        return playlist
    }

    func renamePlaylist(_ id: UUID, to name: String) {
        guard let position = playlists.firstIndex(where: { $0.id == id }) else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { playlists[position].name = trimmed }
        save()
    }

    func deletePlaylist(_ id: UUID) {
        playlists.removeAll { $0.id == id }
        save()
    }

    func deletePlaylists(at offsets: IndexSet) {
        playlists.remove(atOffsets: offsets)
        save()
    }

    func add(_ track: Track, to id: UUID) {
        guard let position = playlists.firstIndex(where: { $0.id == id }) else { return }
        if !playlists[position].tracks.contains(where: { $0.id == track.id }) {
            playlists[position].tracks.append(track)
            save()
        }
    }

    func contains(_ track: Track, in id: UUID) -> Bool {
        playlists.first { $0.id == id }?.tracks.contains { $0.id == track.id } ?? false
    }

    func remove(at offsets: IndexSet, from id: UUID) {
        guard let position = playlists.firstIndex(where: { $0.id == id }) else { return }
        playlists[position].tracks.remove(atOffsets: offsets)
        save()
    }

    func move(from source: IndexSet, to destination: Int, in id: UUID) {
        guard let position = playlists.firstIndex(where: { $0.id == id }) else { return }
        playlists[position].tracks.move(fromOffsets: source, toOffset: destination)
        save()
    }

    func pushHistory(_ track: Track) {
        history.removeAll { $0.id == track.id }
        history.insert(track, at: 0)
        if history.count > 100 { history.removeLast(history.count - 100) }
        save()
    }

    func clearHistory() {
        history = []
        save()
    }

    func addRecentSearch(_ query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        recentSearches.removeAll { $0.caseInsensitiveCompare(trimmed) == .orderedSame }
        recentSearches.insert(trimmed, at: 0)
        if recentSearches.count > 12 { recentSearches.removeLast(recentSearches.count - 12) }
        write()
    }

    func removeRecentSearch(_ query: String) {
        recentSearches.removeAll { $0 == query }
        write()
    }

    func clearRecentSearches() {
        recentSearches = []
        write()
    }

    func exportData() -> Data {
        let file = LibraryFile(favorites: favorites, playlists: playlists, history: history, recentSearches: [])
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return (try? encoder.encode(file)) ?? Data()
    }

    func importFile(at url: URL) -> Bool {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(LibraryFile.self, from: data) else { return false }
        let knownFavorites = Set(favorites.map(\.id))
        favorites.append(contentsOf: file.favorites.filter { !knownFavorites.contains($0.id) })
        let knownPlaylists = Set(playlists.map(\.id))
        playlists.append(contentsOf: file.playlists.filter { !knownPlaylists.contains($0.id) })
        let knownHistory = Set(history.map(\.id))
        history.append(contentsOf: file.history.filter { !knownHistory.contains($0.id) })
        if history.count > 100 { history.removeLast(history.count - 100) }
        save()
        return true
    }

    func eraseAll() {
        favorites = []
        playlists = []
        history = []
        recentSearches = []
        write()
    }

    func replaceFromSync(favorites: [Track], playlists: [Playlist], history: [Track]) {
        self.favorites = favorites
        self.playlists = playlists
        self.history = Array(history.prefix(100))
        write()
    }

    var isEmpty: Bool { favorites.isEmpty && playlists.isEmpty && history.isEmpty }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let file = try? JSONDecoder().decode(LibraryFile.self, from: data) else { return }
        favorites = file.favorites
        playlists = file.playlists
        history = file.history
        recentSearches = file.recentSearches
    }

    private func save() {
        write()
        onChange?()
    }

    private func write() {
        let file = LibraryFile(favorites: favorites, playlists: playlists, history: history, recentSearches: recentSearches)
        guard let data = try? JSONEncoder().encode(file) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
