import SwiftUI

struct ProfileView: View {
    @Environment(Account.self) private var account
    @Environment(CloudSync.self) private var cloud
    @Environment(Appearance.self) private var appearance
    @Environment(Downloads.self) private var downloads
    @State private var showSignIn = false
    @State private var scanning = false
    @State private var security: AccountSecuritySheet.Mode?

    private let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    tiles
                    card {
                        navRow("vl-profile", "Profile", detail: nameDetail, section: .profile)
                        navRow("vl-flower", "Appearance", detail: String(localized: "Theme, background, shake to shuffle"), section: .appearance)
                        navRow("vl-wave", "Sound & Controls", detail: String(localized: "Crossfade"), section: .playback)
                        navRow("vl-download", "Offline and Downloads", detail: "\(downloads.items.count) · \(formatBytes(downloads.totalBytes))", section: .storage)
                        navRow("vl-library", "Library", detail: String(localized: "Export, import, clear history"), section: .library)
                        navRow("vl-device", "Server", detail: String(localized: "Search and audio server address"), section: .server)
                        navRow("vl-info", "About", detail: version, section: .about, last: true)
                    }
                    if account.isSignedIn {
                        card {
                            actionRow("vl-download", "Sync now", detail: syncDetail) { cloud.syncNow() }
                            actionRow("vl-profile", "Change password", detail: "") { security = .password }
                            actionRow("vl-profile", "Change email", detail: account.profile?.email ?? "", last: true) { security = .email }
                        }
                    }
                    card {
                        link("vl-share", "Contact support", "mailto:support@villife.org")
                        link("vl-lyrics", "Documentation", "https://docs.villife.org/")
                        link("vl-wave", "Service status", "https://status.villife.org/")
                        link("vl-device", "Web player", "https://web.villife.org/")
                        link("vl-more", "Source code", "https://github.com/whatawhere/villife")
                        link("vl-heart", "Support the project", "https://boosty.to/whata/donate", last: true)
                    }
                    if account.isSignedIn {
                        Button {
                            cloud.stop()
                            account.signOut()
                        } label: {
                            Text("Log out")
                                .font(.headline.weight(.bold))
                                .foregroundStyle(.black)
                                .frame(maxWidth: .infinity)
                                .frame(height: 54)
                                .background(Capsule().fill(Color.white))
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 10)
                    } else {
                        Button {
                            showSignIn = true
                        } label: {
                            Text("Sign in")
                                .font(.headline.weight(.bold))
                                .foregroundStyle(.black)
                                .frame(maxWidth: .infinity)
                                .frame(height: 54)
                                .background(Capsule().fill(Color.white))
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 10)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .appScreen()
            .navigationBarTitleDisplayMode(.large)
            .navigationTitle("Settings and privacy")
            .sheet(isPresented: $showSignIn) { AccountSheet() }
            .sheet(isPresented: $scanning) { QRScannerSheet() }
            .sheet(item: Binding(get: { security.map(SecurityItem.init) }, set: { security = $0?.mode })) { AccountSecuritySheet(mode: $0.mode) }
        }
    }

    private var nameDetail: String {
        if let profile = account.profile, account.isSignedIn {
            return profile.displayName.isEmpty ? profile.email : profile.displayName
        }
        return appearance.displayName
    }

    private var syncDetail: String {
        if cloud.failed { return String(localized: "Sync failed, will retry") }
        if let last = cloud.lastSync { return last.formatted(date: .omitted, time: .shortened) }
        return ""
    }

    private var tiles: some View {
        HStack(spacing: 12) {
            tile("vl-profile", account.isSignedIn ? "Account" : "Sign in", detail: nameDetail) {
                if !account.isSignedIn { showSignIn = true }
            }
            tile("vl-qr", "Scan QR code", detail: String(localized: "Sign in on computer")) {
                if account.isSignedIn { scanning = true } else { showSignIn = true }
            }
        }
    }

    private func tile(_ icon: String, _ title: LocalizedStringKey, detail: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 18) {
                VIcon(icon, size: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline.weight(.bold)).lineLimit(1)
                    Text(detail.isEmpty ? " " : detail)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(Color(white: 0.12).opacity(0.95), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 0, content: content)
            .background(Color(white: 0.07).opacity(0.9), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func rowLabel(_ icon: String, _ title: LocalizedStringKey, detail: String) -> some View {
        HStack(spacing: 16) {
            VIcon(icon, size: 24).frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.semibold))
                if !detail.isEmpty {
                    Text(detail).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            VIcon("vl-chevron-right", size: 16).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 62)
        .contentShape(Rectangle())
    }

    private var divider: some View {
        Divider().padding(.leading, 60)
    }

    private func navRow(_ icon: String, _ title: LocalizedStringKey, detail: String, section: SettingsSection, last: Bool = false) -> some View {
        VStack(spacing: 0) {
            NavigationLink {
                SettingsPage(section: section)
            } label: {
                rowLabel(icon, title, detail: detail)
            }
            .buttonStyle(.plain)
            if !last { divider }
        }
    }

    private func actionRow(_ icon: String, _ title: LocalizedStringKey, detail: String, last: Bool = false, action: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            Button(action: action) { rowLabel(icon, title, detail: detail) }
                .buttonStyle(.plain)
            if !last { divider }
        }
    }

    private func link(_ icon: String, _ title: LocalizedStringKey, _ address: String, last: Bool = false) -> some View {
        VStack(spacing: 0) {
            if let url = URL(string: address) {
                Link(destination: url) { rowLabel(icon, title, detail: "") }
                    .buttonStyle(.plain)
            }
            if !last { divider }
        }
    }
}
