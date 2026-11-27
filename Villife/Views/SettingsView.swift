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

struct SettingsView: View {
    @Environment(Library.self) private var library
    @Environment(Player.self) private var player
    @Environment(Appearance.self) private var appearance
    @AppStorage("crossfadeSeconds") private var crossfade: Double = 4
    @AppStorage("workerBase") private var workerBase = ""
    @State private var exporting = false
    @State private var importing = false
    @State private var importResult: Bool?
    @State private var confirmErase = false
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var photoFailed = false

    var body: some View {
        @Bindable var appearance = appearance
        NavigationStack {
            Form {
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

                Section {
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
                } header: {
                    Text("App background")
                }
                .panelRow()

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
                    Text("Playback")
                } footer: {
                    Text("Smooth transition between tracks.")
                }
                .panelRow()

                Section("Library") {
                    Button("Export library", systemImage: "square.and.arrow.up") { exporting = true }
                    Button("Import library", systemImage: "square.and.arrow.down") { importing = true }
                    Button("Clear history", systemImage: "clock.arrow.circlepath") { library.clearHistory() }
                        .disabled(library.history.isEmpty)
                    Button("Erase all data", systemImage: "trash", role: .destructive) { confirmErase = true }
                }
                .panelRow()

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

                Section("About") {
                    LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
                    Link(destination: URL(string: "https://villife.hs.vc/")!) {
                        Label("Website", systemImage: "globe")
                    }
                    Link(destination: URL(string: "https://web.villife.hs.vc/")!) {
                        Label("Web player", systemImage: "safari")
                    }
                    Link(destination: URL(string: "https://github.com/whatawhere/villife")!) {
                        Label("Source code", systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                    Link(destination: URL(string: "https://boosty.to/whata/donate")!) {
                        Label("Support the project", systemImage: "heart")
                    }
                }
                .panelRow()
            }
            .appScreen()
            .navigationTitle("Settings")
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
                }
            }
        }
    }
}
