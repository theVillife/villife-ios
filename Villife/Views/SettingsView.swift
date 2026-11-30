import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct LibraryDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct ValueSlider: View {
    let title: LocalizedStringKey
    @Binding var value: Double
    let range: ClosedRange<Double>
    let unit: String
    var onChange: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                Spacer()
                Text("\(Int(value))\(unit)")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Slider(value: $value, in: range, step: 1) { _ in onChange() }
        }
    }
}

enum SettingsSection: String, Hashable, Identifiable {
    case profile, appearance, playback, storage, library, server, about
    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .profile: return "Profile"
        case .appearance: return "Appearance"
        case .playback: return "Sound & Controls"
        case .storage: return "Offline and Downloads"
        case .library: return "Library"
        case .server: return "Server"
        case .about: return "About"
        }
    }
}

struct SettingsPage: View {
    var section: SettingsSection? = nil
    @Environment(Library.self) private var library
    @Environment(Player.self) private var player
    @Environment(Appearance.self) private var appearance
    @Environment(Downloads.self) private var downloads
    @Environment(Account.self) private var account
    @Environment(CloudSync.self) private var cloud
    @State private var showSignIn = false
    @State private var scanning = false
    @State private var security: AccountSecuritySheet.Mode?
    @AppStorage("liquidDrop") private var liquidDrop = true
    @AppStorage("islandBadge") private var islandBadge = true
    @AppStorage("shakeShuffle") private var shakeShuffle = true
    @AppStorage("autoDownloadFavorites") private var autoDownload = true
    @AppStorage("crossfadeSeconds") private var crossfade: Double = 4
    @AppStorage("workerBase") private var workerBase = ""
    @State private var exporting = false
    @State private var importing = false
    @State private var importResult: Bool?
    @State private var confirmErase = false
    @State private var confirmRemoveDownloads = false
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var photoFailed = false

    private func show(_ value: SettingsSection) -> Bool { section == nil || section == value }

    @ViewBuilder
    private var formSections: some View {
        @Bindable var appearance = appearance
        Form {
                if show(.profile) {
                    Section {
                        TextField("Name", text: $appearance.userName)
                            .textContentType(.givenName)
                            .submitLabel(.done)
                            .onChange(of: appearance.userName) { _, _ in appearance.persist() }
                    } header: {
                        Text("Profile")
                    } footer: {
                        Text("Used in the greeting on the home screen.")
                    }
                    .panelRow()
                    .headerProminence(.increased)
                }

                if show(.appearance) {
                    Section {
                        AppearancePicker()
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                    } header: {
                        Text("Appearance")
                    }
                    .headerProminence(.increased)
                }

                if show(.appearance) {
                    Section {
                        Toggle("Liquid glass background", isOn: $liquidDrop)
                        Toggle("Show Villife at the top", isOn: $islandBadge)
                        Toggle("Shake to shuffle", isOn: $shakeShuffle)
                        if let image = appearance.image {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFill()
                                .frame(height: 120)
                                .frame(maxWidth: .infinity)
                                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
                        }
                        PhotosPicker(selection: $pickedPhoto, matching: .images) {
                            Label("Choose photo", systemImage: "photo")
                        }
                        if appearance.hasImage {
                            Button("Remove photo", systemImage: "trash", role: .destructive) { appearance.removeImage() }
                            ValueSlider(title: "Photo brightness", value: $appearance.dim, range: 5...100, unit: "%") { appearance.persist() }
                            ValueSlider(title: "Background blur", value: $appearance.blur, range: 0...40, unit: " px") { appearance.persist() }
                            ValueSlider(title: "Panel opacity", value: $appearance.panels, range: 30...100, unit: "%") { appearance.persist() }
                            Button("Reset") { appearance.reset() }
                        }
                    }
                    .panelRow()
                    .headerProminence(.increased)
                }

                if show(.storage) {
                    Section {
                        Toggle("Download favorites automatically", isOn: $autoDownload)
                        LabeledContent("Downloaded", value: "\(downloads.items.count) · \(formatBytes(downloads.totalBytes))")
                        Button("Remove all downloads", systemImage: "trash", role: .destructive) { confirmRemoveDownloads = true }
                            .disabled(downloads.items.isEmpty)
                    } header: {
                        Text("Offline and Downloads")
                    } footer: {
                        Text("Downloaded tracks are stored inside Villife only and play without internet.")
                    }
                    .panelRow()
                    .headerProminence(.increased)
                }

                if show(.playback) {
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Crossfade")
                                Spacer()
                                Text(crossfade == 0 ? String(localized: "Off") : String(format: String(localized: "%d s"), Int(crossfade)))
                                    .foregroundStyle(.secondary)
                            }
                            Slider(value: $crossfade, in: 0...12, step: 1)
                        }
                    } header: {
                        Text("Sound & Controls")
                    } footer: {
                        Text("Smooth transition between tracks.")
                    }
                    .panelRow()
                    .headerProminence(.increased)
                }

                if show(.library) {
                    Section("Library") {
                        Button("Export library", systemImage: "square.and.arrow.up") { exporting = true }
                        Button("Import library", systemImage: "square.and.arrow.down") { importing = true }
                        Button("Clear history", systemImage: "clock.arrow.circlepath") { library.clearHistory() }
                            .disabled(library.history.isEmpty)
                        Button("Erase all data", systemImage: "trash", role: .destructive) { confirmErase = true }
                    }
                    .panelRow()
                    .headerProminence(.increased)
                }

                if show(.server) {
                    Section {
                        TextField("https://", text: $workerBase)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                    } header: {
                        Text("Server")
                    } footer: {
                        Text("Address of the search and audio server. Leave empty to use the default one.")
                    }
                    .panelRow()
                    .headerProminence(.increased)
                }

                if show(.about) {
                    Section("About") {
                        LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
                        Link(destination: URL(string: "https://villife.org/")!) {
                            Label("Website", systemImage: "globe")
                        }
                        Link(destination: URL(string: "https://web.villife.org/")!) {
                            Label("Web player", systemImage: "safari")
                        }
                        Link(destination: URL(string: "https://docs.villife.org/")!) {
                            Label("Documentation", systemImage: "book")
                        }
                        Link(destination: URL(string: "https://status.villife.org/")!) {
                            Label("Service status", systemImage: "waveform.path.ecg")
                        }
                        Link(destination: URL(string: "mailto:support@villife.org")!) {
                            Label("Contact support", systemImage: "envelope")
                        }
                        Link(destination: URL(string: "https://github.com/whatawhere/villife")!) {
                            Label("Source code", systemImage: "chevron.left.forwardslash.chevron.right")
                        }
                        Link(destination: URL(string: "https://boosty.to/whata/donate")!) {
                            Label("Support the project", systemImage: "heart")
                        }
                    }
                    .panelRow()
                    .headerProminence(.increased)
                }
        }
    }

    private var styledForm: some View {
        formSections
            .appScreen()
            .navigationTitle(section?.title ?? "Settings")
            .sheet(isPresented: $showSignIn) { AccountSheet() }
            .sheet(isPresented: $scanning) { QRScannerSheet() }
            .sheet(item: Binding(get: { security.map(SecurityItem.init) }, set: { security = $0?.mode })) { AccountSecuritySheet(mode: $0.mode) }
    }

    var body: some View {
        styledForm
            .onChange(of: pickedPhoto) { _, item in
                guard let item else { return }
                Task {
                    let data = try? await item.loadTransferable(type: Data.self)
                    if let data, appearance.setImage(from: data) {
                        photoFailed = false
                    } else {
                        photoFailed = true
                    }
                    pickedPhoto = nil
                }
            }
            .alert("The photo could not be loaded", isPresented: $photoFailed) {
                Button("OK", role: .cancel) {}
            }
            .fileExporter(
                isPresented: $exporting,
                document: LibraryDocument(data: library.exportData()),
                contentType: .json,
                defaultFilename: "Villife-library"
            ) { _ in }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                if case .success(let url) = result {
                    importResult = library.importFile(at: url)
                } else if case .failure = result {
                    importResult = false
                }
            }
            .alert(
                importResult == true ? "Library imported" : "Import failed",
                isPresented: Binding(get: { importResult != nil }, set: { if !$0 { importResult = nil } })
            ) {
                Button("OK", role: .cancel) {}
            }
            .confirmationDialog("Erase favorites, playlists and history?", isPresented: $confirmErase, titleVisibility: .visible) {
                Button("Erase", role: .destructive) {
                    player.stop()
                    library.eraseAll()
                    downloads.removeAll()
                }
            }
            .confirmationDialog("Remove all downloaded tracks?", isPresented: $confirmRemoveDownloads, titleVisibility: .visible) {
                Button("Remove", role: .destructive) { downloads.removeAll() }
            }
    }
}

struct ProfileHeader: View {
    @Environment(Appearance.self) private var appearance
    @Environment(Account.self) private var account

    private var title: String {
        if let profile = account.profile, account.isSignedIn {
            return profile.displayName.isEmpty ? profile.email : profile.displayName
        }
        return appearance.displayName.isEmpty ? "Villife" : appearance.displayName
    }

    private var subtitle: String {
        guard let profile = account.profile, account.isSignedIn, !profile.displayName.isEmpty else { return "" }
        return profile.email
    }

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Color.accentColor.opacity(0.25)
                VIcon("vl-flower-fill", size: 54).foregroundStyle(Color.accentColor)
            }
            .frame(width: 112, height: 112)
            .clipShape(Circle())
            .padding(5)
            .overlay {
                Circle().strokeBorder(
                    AngularGradient(colors: [.pink, .purple, .blue, .cyan, .pink], center: .center),
                    lineWidth: 4
                )
            }
            Text(title)
                .font(.system(size: 30, weight: .bold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if !subtitle.isEmpty {
                Text(subtitle).font(.callout).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
    }
}

struct SecurityItem: Identifiable {
    let mode: AccountSecuritySheet.Mode
    var id: Int { mode == .password ? 0 : 1 }
}

struct AppearancePicker: View {
    @AppStorage("appearanceMode") private var mode = 2

    private let items: [(Int, LocalizedStringKey, String)] = [
        (0, "System", "circle.lefthalf.filled"),
        (1, "Light", "sun.max.fill"),
        (2, "Dark", "moon.fill")
    ]

    var body: some View {
        HStack(spacing: 10) {
            ForEach(items, id: \.0) { value, title, icon in
                Button {
                    mode = value
                } label: {
                    VStack(spacing: 12) {
                        Image(systemName: icon)
                            .font(.system(size: 34))
                            .foregroundStyle(LinearGradient(colors: [.orange, .pink, .purple], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(height: 48)
                        Text(title).font(.body.weight(.medium))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay {
                        if mode == value {
                            RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white, lineWidth: 2)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 4)
    }
}
