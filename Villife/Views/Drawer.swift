import SwiftUI

struct SideDrawer: View {
    @Environment(Account.self) private var account
    @Environment(Appearance.self) private var appearance
    @Environment(CloudSync.self) private var cloud
    @Binding var isOpen: Bool
    @Binding var selection: AppTab
    @Binding var librarySection: LibrarySection
    @State private var showSignIn = false
    @State private var scanning = false

    private var title: String {
        if let profile = account.profile, account.isSignedIn {
            return profile.displayName.isEmpty ? profile.email : profile.displayName
        }
        return appearance.displayName.isEmpty ? "Villife" : appearance.displayName
    }

    var body: some View {
        GeometryReader { proxy in
            let width = min(proxy.size.width * 0.84, 340)
            ZStack(alignment: .leading) {
                Color.black.opacity(isOpen ? 0.55 : 0)
                    .ignoresSafeArea()
                    .onTapGesture { close() }
                panel(width: width)
                    .frame(width: width)
                    .offset(x: isOpen ? 0 : -width - 20)
                    .gesture(
                        DragGesture().onEnded { value in
                            if value.translation.width < -60 { close() }
                        }
                    )
            }
            .allowsHitTesting(isOpen)
        }
        .animation(.smooth(duration: 0.28), value: isOpen)
        .sheet(isPresented: $showSignIn) { AccountSheet() }
        .sheet(isPresented: $scanning) { QRScannerSheet() }
    }

    private func close() { isOpen = false }

    private func go(_ tab: AppTab, section: LibrarySection? = nil) {
        if let section { librarySection = section }
        selection = tab
        close()
    }

    private func panel(width: CGFloat) -> some View {
        ZStack {
            Color(white: 0.09).ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Button { go(.settings) } label: {
                        HStack(spacing: 14) {
                            ZStack {
                                Color.accentColor.opacity(0.25)
                                VIcon("vl-flower-fill", size: 28).foregroundStyle(Color.accentColor)
                            }
                            .frame(width: 56, height: 56)
                            .clipShape(Circle())
                            VStack(alignment: .leading, spacing: 2) {
                                Text(title).font(.title3.weight(.bold)).lineLimit(1)
                                Text("View profile").font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 20)
                    .padding(.top, 24)
                    .padding(.bottom, 20)

                    Divider().padding(.horizontal, 20)

                    VStack(alignment: .leading, spacing: 0) {
                        item("vl-heart", "Favorites") { go(.library, section: .favorites) }
                        item("vl-history", "Recents") { go(.library, section: .history) }
                        item("vl-download", "Downloads") { go(.library, section: .downloads) }
                        item("vl-qr", "Scan QR code") { close(); scanning = true }
                        if account.isSignedIn {
                            item("vl-download", "Sync now") { cloud.syncNow(); close() }
                        }
                        item("vl-settings", "Settings and privacy") { go(.settings) }
                    }
                    .padding(.top, 8)

                    Divider().padding(.horizontal, 20).padding(.vertical, 8)

                    if account.isSignedIn {
                        item("vl-profile", "Log out") {
                            cloud.stop()
                            account.signOut()
                            close()
                        }
                    } else {
                        item("vl-profile", "Sign in") { close(); showSignIn = true }
                    }
                }
            }
        }
    }

    private func item(_ icon: String, _ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 18) {
                VIcon(icon, size: 24).frame(width: 28)
                Text(title).font(.title3.weight(.semibold))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .frame(height: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
