import SwiftUI

enum AppTab: Hashable {
    case home
    case library
    case settings
    case search
}

struct RootView: View {
    @Environment(Player.self) private var player
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var selection: AppTab = .home
    @State private var librarySection: LibrarySection = .favorites
    @State private var showPlayer = false
    @State private var showQueue = false

    var body: some View {
        Group {
            if sizeClass == .regular {
                sidebarLayout
            } else {
                tabLayout
            }
        }
        .fullScreenCover(isPresented: $showPlayer) {
            NowPlayingView()
        }
        .sheet(isPresented: $showQueue) { QueueView() }
        .alert("Playback error", isPresented: Binding(
            get: { player.errorMessage != nil },
            set: { if !$0 { player.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(player.errorMessage ?? "")
        }
    }

    // iPhone: floating Liquid Glass tab bar with the Villife icons.
    private var tabLayout: some View {
        TabView(selection: $selection) {
            Tab("Home", image: "vl-flower", value: AppTab.home) {
                HomeView(selection: $selection)
            }
            Tab("Library", image: "vl-library", value: AppTab.library) {
                LibraryView(section: $librarySection)
            }
            Tab("Settings", image: "vl-settings", value: AppTab.settings) {
                SettingsView()
            }
            Tab(value: AppTab.search, role: .search) {
                SearchView()
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .tabViewBottomAccessory {
            MiniPlayer { if player.current != nil { showPlayer = true } }
        }
    }

    // iPad: floating Liquid Glass icon rail, same set and order as the Windows sidebar.
    private var sidebarLayout: some View {
        ZStack(alignment: .leading) {
            Group {
                switch selection {
                case .home: HomeView(selection: $selection)
                case .search: SearchView()
                case .library: LibraryView(section: $librarySection)
                case .settings: SettingsView()
                }
            }
            .padding(.leading, 88)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                MiniPlayer { if player.current != nil { showPlayer = true } }
                    .padding(.vertical, 10)
                    .frame(maxWidth: 560)
                    .glassEffect(.regular.interactive(), in: .capsule)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                    .padding(.leading, 88)
            }
            SidebarRail(
                selection: $selection,
                section: $librarySection,
                openQueue: { showQueue = true }
            )
            .padding(.leading, 12)
            .padding(.vertical, 12)
        }
    }
}

struct SidebarRail: View {
    @Environment(Appearance.self) private var appearance
    @Binding var selection: AppTab
    @Binding var section: LibrarySection
    var openQueue: () -> Void

    private var initial: String {
        appearance.displayName.first.map { String($0).uppercased() } ?? ""
    }

    var body: some View {
        GlassEffectContainer(spacing: 10) {
            VStack(spacing: 10) {
                Button {
                    selection = .home
                } label: {
                    VIcon("vl-flower", size: 28)
                        .foregroundStyle(.primary)
                        .frame(width: 48, height: 48)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Home")
                item("vl-search", "Search", active: selection == .search) {
                    selection = .search
                }
                item("vl-library", "Library", active: selection == .library && section == .playlists) {
                    section = .playlists
                    selection = .library
                }
                item("vl-heart", "Favorites", active: selection == .library && section == .favorites) {
                    section = .favorites
                    selection = .library
                }
                item("vl-queue", "Queue", active: false) { openQueue() }
                item("vl-history", "History", active: selection == .library && section == .history) {
                    section = .history
                    selection = .library
                }
                Spacer(minLength: 12)
                if !initial.isEmpty {
                    Text(initial)
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 30, height: 30)
                        .background(Color.accentColor.opacity(0.55), in: Circle())
                }
                item("vl-settings", "Settings", active: selection == .settings) {
                    selection = .settings
                }
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 8)
            .frame(width: 64)
            .frame(maxHeight: .infinity)
            .glassEffect(.regular, in: .rect(cornerRadius: 32))
        }
        .frame(width: 64)
    }

    private func item(_ icon: String, _ title: LocalizedStringKey, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VIcon(icon, size: 22)
                .foregroundStyle(active ? Color.white : Color.primary.opacity(0.7))
                .frame(width: 48, height: 48)
                .background {
                    if active {
                        Circle().fill(Color.accentColor.opacity(0.45))
                    }
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
        .animation(.smooth(duration: 0.25), value: active)
    }
}

struct MiniPlayer: View {
    @Environment(Player.self) private var player
    var open: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            ArtworkView(url: player.current?.artworkURL, radius: 8)
                .frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 0) {
                Text(player.current?.title ?? String(localized: "Not playing"))
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                if let artist = player.current?.artist {
                    Text(artist)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            Button {
                player.togglePlay()
            } label: {
                Group {
                    if player.isLoading {
                        ProgressView()
                    } else {
                        VIcon(player.isPlaying ? "vl-pause" : "vl-play", size: 18)
                    }
                }
                .frame(width: 32, height: 32)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button {
                player.next()
            } label: {
                VIcon("vl-next", size: 18)
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .contentShape(Rectangle())
        .onTapGesture(perform: open)
    }
}
