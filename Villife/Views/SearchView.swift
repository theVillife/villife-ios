import SwiftUI

struct SearchView: View {
    @Environment(Library.self) private var library
    @Environment(Downloads.self) private var downloads
    @Environment(Connectivity.self) private var connectivity
    @State private var query = ""
    @State private var results: [Track] = []
    @State private var loading = false
    @State private var failure: String?
    @State private var searched = false
    @State private var task: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            content
                .appScreen()
                .navigationTitle("Search")
                .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Tracks and artists")
                .onSubmit(of: .search) { run(immediately: true) }
                .onChange(of: query) { _, _ in run(immediately: false) }
        }
    }

    @ViewBuilder
    private var content: some View {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            if library.recentSearches.isEmpty {
                ContentUnavailableView { Label { Text("Search") } icon: { VIcon("vl-search", size: 44) } } description: { Text("Type a track or an artist name.") }
            } else {
                List {
                    Section {
                        ForEach(library.recentSearches, id: \.self) { item in
                            Button {
                                query = item
                                run(immediately: true)
                            } label: {
                                Label(item, systemImage: "clock.arrow.circlepath").foregroundStyle(.primary)
                            }
                            .swipeActions {
                                Button("Delete", role: .destructive) { library.removeRecentSearch(item) }
                            }
                        }
                    } header: {
                        HStack {
                            Text("Recent")
                            Spacer()
                            Button("Clear") { library.clearRecentSearches() }
                                .font(.footnote)
                                .textCase(nil)
                        }
                    }
                }
            }
        } else if let failure {
            ContentUnavailableView {
                Label("Search failed", systemImage: "wifi.exclamationmark")
            } description: {
                Text(failure)
            } actions: {
                Button("Try again") { run(immediately: true) }
                    .buttonStyle(.glass)
            }
        } else if loading && results.isEmpty {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if searched && results.isEmpty {
            ContentUnavailableView.search(text: trimmed)
        } else {
            List {
                ForEach(results) { track in
                    TrackRow(track: track, list: results)
                }
            }
            .listStyle(.plain)
            .overlay(alignment: .top) {
                if loading { ProgressView().padding(.top, 8) }
            }
        }
    }

    private func run(immediately: Bool) {
        task?.cancel()
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            results = []
            failure = nil
            loading = false
            searched = false
            return
        }
        task = Task {
            if !immediately {
                try? await Task.sleep(for: .milliseconds(450))
                if Task.isCancelled { return }
            }
            if !connectivity.isOnline {
                let needle = trimmed.lowercased()
                var seen = Set<String>()
                results = (downloads.tracks + library.favorites + library.history).filter { track in
                    downloads.contains(track.id)
                        && (track.title.lowercased().contains(needle) || track.artist.lowercased().contains(needle))
                        && seen.insert(track.id).inserted
                }
                searched = true
                loading = false
                return
            }
            loading = true
            failure = nil
            do {
                let found = try await SearchAPI.search(trimmed)
                if Task.isCancelled { return }
                results = found
                searched = true
                if immediately { library.addRecentSearch(trimmed) }
            } catch is CancellationError {
                return
            } catch {
                if Task.isCancelled { return }
                if (error as? URLError)?.code == .cancelled { return }
                failure = error.localizedDescription
            }
            loading = false
        }
    }
}
