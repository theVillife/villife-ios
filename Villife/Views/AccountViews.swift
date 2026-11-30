import AVFoundation
import SwiftUI

struct AccountSheet: View {
    var body: some View {
        AuthFlowView()
    }
}

struct QRLoginRequest {
    let session: String
    let device: String

    static func parse(_ text: String) -> QRLoginRequest? {
        guard let components = URLComponents(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              components.scheme == "https",
              let host = components.host?.lowercased(),
              ["villife.org", "www.villife.org", "villife.hs.vc"].contains(host),
              components.path.hasPrefix("/qr") else { return nil }
        let items = components.queryItems ?? []
        guard let session = items.first(where: { $0.name == "session" })?.value,
              session.count == 32,
              session.allSatisfy({ $0.isHexDigit }) else { return nil }
        let device = items.first(where: { $0.name == "device" })?.value ?? ""
        return QRLoginRequest(session: session, device: device.isEmpty ? String(localized: "Unknown device") : String(device.prefix(80)))
    }
}

struct QRScannerSheet: View {
    @Environment(Account.self) private var account
    @Environment(\.dismiss) private var dismiss

    private enum Phase {
        case scanning
        case confirm(QRLoginRequest)
        case sending
        case finished(String, Bool)
        case denied
    }

    @State private var phase: Phase = .scanning
    @State private var scanID = UUID()
    @State private var problem: String?
    @State private var showSignIn = false

    var body: some View {
        NavigationStack {
            Group {
                if !account.isSignedIn {
                    ContentUnavailableView {
                        Label("Sign in first", systemImage: "person.crop.circle")
                    } description: {
                        Text("Sign in to Villife on this phone, then scan the QR code on your computer.")
                    } actions: {
                        Button("Sign in") { showSignIn = true }.buttonStyle(.glassProminent)
                    }
                } else {
                    content
                }
            }
            .navigationTitle("Scan QR code")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .sheet(isPresented: $showSignIn) { AccountSheet() }
        }
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private var content: some View {
        switch phase {
        case .scanning:
            ZStack(alignment: .bottom) {
                CameraScanner(onCode: handle, onDenied: {
                    problem = String(localized: "Allow camera access in Settings to scan QR codes.")
                })
                .id(scanID)
                .ignoresSafeArea()
                VStack(spacing: 10) {
                    if let problem {
                        Text(problem)
                            .multilineTextAlignment(.center)
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            Link("Open Settings", destination: url)
                        }
                    } else {
                        Text("Point the camera at the QR code on your computer.")
                            .multilineTextAlignment(.center)
                    }
                }
                .font(.subheadline.weight(.medium))
                .padding(16)
                .frame(maxWidth: .infinity)
                .glassEffect(.regular, in: .rect(cornerRadius: 22))
                .padding()
            }
        case .confirm(let request):
            VStack(spacing: 20) {
                Image(systemName: "desktopcomputer")
                    .font(.system(size: 56, weight: .light))
                    .foregroundStyle(Color.accentColor)
                Text("Sign in on \(request.device)?")
                    .font(.title3.weight(.semibold))
                    .multilineTextAlignment(.center)
                Text("Your favorites, playlists and history will appear there.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                HStack(spacing: 12) {
                    Button("No") { Task { await answer(request, approve: false) } }
                        .buttonStyle(.glass)
                    Button("Yes, sign in") { Task { await answer(request, approve: true) } }
                        .buttonStyle(.glassProminent)
                }
                .controlSize(.large)
            }
            .padding(24)
        case .sending:
            ProgressView().controlSize(.large)
        case .finished(let device, let success):
            VStack(spacing: 16) {
                Image(systemName: success ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 56))
                    .foregroundStyle(success ? Color.green : Color.orange)
                if success {
                    Text("Signed in on \(device)").font(.title3.weight(.semibold))
                } else {
                    Text(problem ?? "").multilineTextAlignment(.center)
                    Button("Scan again") { reset() }.buttonStyle(.glass)
                }
            }
            .padding(24)
        case .denied:
            VStack(spacing: 16) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 56))
                    .foregroundStyle(.secondary)
                Text("Sign-in was declined").font(.title3.weight(.semibold))
                Button("Scan again") { reset() }.buttonStyle(.glass)
            }
        }
    }

    private func reset() {
        problem = nil
        scanID = UUID()
        phase = .scanning
    }

    private func handle(_ value: String) {
        if let request = QRLoginRequest.parse(value) {
            phase = .confirm(request)
        } else {
            problem = String(localized: "This is not a Villife QR code")
            phase = .finished("", false)
        }
    }

    private func answer(_ request: QRLoginRequest, approve: Bool) async {
        phase = .sending
        do {
            try await account.respondToQR(session: request.session, approve: approve)
            phase = approve ? .finished(request.device, true) : .denied
        } catch {
            problem = error.localizedDescription
            phase = .finished(request.device, false)
        }
    }
}

struct CameraScanner: UIViewControllerRepresentable {
    var onCode: (String) -> Void
    var onDenied: () -> Void

    func makeUIViewController(context: Context) -> ScannerController {
        let controller = ScannerController()
        controller.onCode = onCode
        controller.onDenied = onDenied
        return controller
    }

    func updateUIViewController(_ controller: ScannerController, context: Context) {}
}

final class ScannerController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var onCode: ((String) -> Void)?
    var onDenied: (() -> Void)?

    private let session = AVCaptureSession()
    private var preview: AVCaptureVideoPreviewLayer?
    private var handled = false
    private var configured = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configure()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    if granted { self?.configure() } else { self?.onDenied?() }
                }
            }
        default:
            onDenied?()
        }
    }

    private func configure() {
        guard !configured,
              let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            onDenied?()
            return
        }
        configured = true
        session.addInput(input)
        let output = AVCaptureMetadataOutput()
        guard session.canAddOutput(output) else { return }
        session.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: .main)
        output.metadataObjectTypes = [.qr]
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        layer.frame = view.bounds
        view.layer.addSublayer(layer)
        preview = layer
        DispatchQueue.global(qos: .userInitiated).async { [session] in session.startRunning() }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        preview?.frame = view.bounds
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        DispatchQueue.global(qos: .userInitiated).async { [session] in
            if session.isRunning { session.stopRunning() }
        }
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) {
        guard !handled,
              let object = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              let value = object.stringValue else { return }
        handled = true
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        DispatchQueue.global(qos: .userInitiated).async { [session] in session.stopRunning() }
        onCode?(value)
    }
}

struct AccountSecuritySheet: View {
    enum Mode { case password, email }

    @Environment(Account.self) private var account
    @Environment(CloudSync.self) private var cloud
    @Environment(\.dismiss) private var dismiss
    let mode: Mode
    @State private var current = ""
    @State private var new = ""
    @State private var email = ""
    @State private var code = ""
    @State private var codeSent = false
    @State private var busy = false
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            Form {
                switch mode {
                case .password:
                    Section {
                        SecureField("Current password", text: $current).textContentType(.password)
                        SecureField("New password", text: $new).textContentType(.newPassword)
                    } footer: {
                        Text("After the change you will need to sign in again on all devices.")
                    }
                case .email:
                    Section {
                        TextField("New email", text: $email)
                            .textContentType(.emailAddress)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .disabled(codeSent)
                        if codeSent {
                            TextField("Code", text: $code)
                                .keyboardType(.numberPad)
                                .textContentType(.oneTimeCode)
                        }
                    } footer: {
                        Text("After the change you will need to sign in again on all devices.")
                    }
                }
                if let failure {
                    Section { Text(failure).foregroundStyle(.red) }
                }
                Section {
                    Button {
                        Task { await submit() }
                    } label: {
                        HStack {
                            Text(buttonTitle)
                            if busy { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(busy || !ready)
                }
            }
            .navigationTitle(mode == .password ? "Change password" : "Change email")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
    }

    private var ready: Bool {
        switch mode {
        case .password: return !current.isEmpty && new.count >= 8
        case .email: return codeSent ? code.count >= 4 : email.contains("@")
        }
    }

    private var buttonTitle: LocalizedStringKey {
        mode == .email && !codeSent ? "Send code" : "Save"
    }

    private func submit() async {
        busy = true
        failure = nil
        defer { busy = false }
        do {
            switch mode {
            case .password:
                try await account.changePassword(current: current, new: new)
                cloud.stop()
                dismiss()
            case .email:
                if codeSent {
                    try await account.confirmEmailChange(code: code)
                    cloud.stop()
                    dismiss()
                } else {
                    try await account.requestEmailChange(email)
                    codeSent = true
                }
            }
        } catch {
            failure = error.localizedDescription
        }
    }
}
