import SwiftUI

enum AppTab: Hashable {
    case home
    case library
    case settings
    case search
}

struct RootView: View {
    @Environment(Player.self) private var player
    @Environment(Library.self) private var library
    @Environment(Downloads.self) private var downloads
    @Environment(Connectivity.self) private var connectivity
    @Environment(Account.self) private var account
    @Environment(CloudSync.self) private var cloud
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var sizeClass
    @AppStorage("liquidDrop") private var liquidDrop = true
    @AppStorage("autoDownloadFavorites") private var autoDownload = true
    @State private var selection: AppTab = .home
    @State private var librarySection: LibrarySection = .favorites
    @State private var showPlayer = false
    @State private var showQueue = false
    @State private var showDrawer = false
    @AppStorage("hideRefreshBanner") private var hideRefreshBanner = false
    @State private var libraryOpens = 0
    @AppStorage("appearanceMode") private var appearanceMode = 2

    private var refreshDenied: Bool { UIApplication.shared.backgroundRefreshStatus != .available }

    private var scheme: ColorScheme? {
        if liquidDrop { return .dark }
        return appearanceMode == 1 ? .light : appearanceMode == 2 ? .dark : nil
    }

    var body: some View {
        Group {
            if sizeClass == .regular {
                sidebarLayout
            } else {
                tabLayout
            }
        }
        .overlay {
            SideDrawer(isOpen: $showDrawer, selection: $selection, librarySection: $librarySection)
        }
        .preferredColorScheme(scheme)
        .task(id: player.current?.artworkURL) {
            await DropTheme.shared.update(for: player.current?.artworkURL)
        }
        .task(id: syncKey) {
            downloads.retryFailed(favorites: library.favorites, enabled: autoDownload, online: connectivity.isOnline)
        }
        .task(id: account.token) {
            await account.validate()
            cloud.start()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { cloud.syncNow() }
        }
        .onChange(of: connectivity.isOnline) { _, online in
            if online { cloud.syncNow() }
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

    private var syncKey: String {
        library.favorites.map(\.id).joined(separator: ",") + "|\(connectivity.isOnline)|\(autoDownload)"
    }

    private var tabLayout: some View {
        ZStack {
            HomeView(selection: $selection, openMenu: { showDrawer = true }).tabPage(selection == .home)
            SearchView().tabPage(selection == .search)
            LibraryView(section: $librarySection, opens: libraryOpens).tabPage(selection == .library)
            ProfileView().tabPage(selection == .settings)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                if !connectivity.isOnline {
                    InfoBanner(icon: "vl-offline", text: "Offline — playing saved tracks")
                } else if !downloads.active.isEmpty {
                    InfoBanner(icon: "vl-download", text: "Downloading tracks…")
                } else if refreshDenied && autoDownload && !hideRefreshBanner {
                    Button {
                        hideRefreshBanner = true
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    } label: {
                        InfoBanner(icon: "vl-download", text: "Enable Background App Refresh in your device settings to download music")
                    }
                    .buttonStyle(.plain)
                }
                if player.current != nil {
                    MiniPlayerCard { showPlayer = true }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 4)
                }
                FloatingTabBar(selection: $selection)
            }
            .padding(.top, 10)
            .background(
                UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28, style: .continuous)
                    .fill(Color(white: 0.07).opacity(0.88))
                    .ignoresSafeArea(edges: .bottom)
            )
        }
    }

    // iPad: floating Liquid Glass icon rail, same set and order as the Windows sidebar.
    private var sidebarLayout: some View {
        ZStack(alignment: .leading) {
            ZStack {
                HomeView(selection: $selection, openMenu: { showDrawer = true }).tabPage(selection == .home)
                SearchView().tabPage(selection == .search)
                LibraryView(section: $librarySection, opens: libraryOpens).tabPage(selection == .library)
                ProfileView().tabPage(selection == .settings)
            }
            .padding(.leading, 88)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                MiniPlayerCard { if player.current != nil { showPlayer = true } }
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
                opens: $libraryOpens,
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
    @Binding var opens: Int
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
                    opens += 1
                }
                item("vl-heart", "Favorites", active: selection == .library && section == .favorites) {
                    section = .favorites
                    selection = .library
                    opens += 1
                }
                item("vl-queue", "Queue", active: false) { openQueue() }
                item("vl-history", "History", active: selection == .library && section == .history) {
                    section = .history
                    selection = .library
                    opens += 1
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

private extension View {
    func tabPage(_ active: Bool) -> some View {
        opacity(active ? 1 : 0).allowsHitTesting(active).accessibilityHidden(!active)
    }
}

struct FloatingTabBar: View {
    @Binding var selection: AppTab

    private let items: [(AppTab, String, String, LocalizedStringKey)] = [
        (.home, "vl-flower", "vl-flower-fill", "Home"),
        (.search, "vl-search", "vl-search-fill", "Search"),
        (.library, "vl-library", "vl-library-fill", "Library"),
        (.settings, "vl-profile", "vl-profile-fill", "Settings")
    ]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items, id: \.0) { tab, icon, filled, title in
                let active = selection == tab
                Button {
                    selection = tab
                } label: {
                    VIcon(active ? filled : icon, size: 30)
                        .foregroundStyle(active ? Color.white : Color.white.opacity(0.45))
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(title))
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .padding(.horizontal, 8)
    }
}

struct MiniPlayerCard: View {
    @Environment(Player.self) private var player
    @Environment(Library.self) private var library
    var open: () -> Void
    @State private var tint: Color = .clear

    var body: some View {
        HStack(spacing: 12) {
            ArtworkView(url: player.current?.artworkURL, radius: 12)
                .frame(width: 46, height: 46)
            VStack(alignment: .leading, spacing: 2) {
                Text(player.current?.title ?? "")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text(player.current?.artist ?? "")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if let track = player.current {
                Button {
                    library.toggleFavorite(track)
                } label: {
                    VIcon(library.isFavorite(track) ? "vl-heart-fill" : "vl-heart", size: 26)
                        .foregroundStyle(library.isFavorite(track) ? Color(red: 1, green: 0.27, blue: 0.2) : Color.white)
                        .frame(width: 38, height: 38)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Button {
                player.togglePlay()
            } label: {
                Group {
                    if player.isLoading {
                        ProgressView()
                    } else {
                        VIcon(player.isPlaying ? "vl-pause" : "vl-play", size: 28)
                    }
                }
                .frame(width: 42, height: 42)
                .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
        }
        .padding(8)
        .padding(.trailing, 4)
        .foregroundStyle(.white)
        .background(
            LinearGradient(colors: [tint.opacity(0.55), tint.opacity(0.18)], startPoint: .leading, endPoint: .trailing),
            in: RoundedRectangle(cornerRadius: 22, style: .continuous)
        )
        .background(Color(white: 0.12), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .task(id: player.current?.artworkURL) {
            guard let url = player.current?.artworkURL, let image = await ArtworkStore.image(for: url) else {
                tint = .clear
                return
            }
            withAnimation(.smooth(duration: 0.8)) { tint = image.averageColor }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: open)
    }
}

struct InfoBanner: View {
    let icon: String
    let text: LocalizedStringKey

    var body: some View {
        HStack(spacing: 8) {
            VIcon(icon, size: 18)
            Text(text).lineLimit(2)
        }
        .font(.subheadline.weight(.medium))
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
        .multilineTextAlignment(.center)
    }
}

extension UIImage {
    var averageColor: Color {
        guard let cgImage else { return .clear }
        var pixel = [UInt8](repeating: 0, count: 4)
        guard let context = CGContext(
            data: &pixel,
            width: 1,
            height: 1,
            bitsPerComponent: 8,
            bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return .clear }
        context.interpolationQuality = .medium
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return Color(red: Double(pixel[0]) / 255, green: Double(pixel[1]) / 255, blue: Double(pixel[2]) / 255)
    }
}
