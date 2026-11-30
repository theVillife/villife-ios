import SwiftUI

struct AuthFlowView: View {
    @Environment(Account.self) private var account
    @Environment(Appearance.self) private var appearance
    @Environment(\.dismiss) private var dismiss
    var onDone: (() -> Void)? = nil

    private enum Step: Hashable {
        case welcome
        case loginIdentity
        case loginPassword
        case loginCode
        case signupEmail
        case signupPassword
        case signupName
        case signupCode
        case resetRequest
        case resetConfirm
    }

    private enum Field: Hashable {
        case primary
        case secondary
    }

    @State private var step: Step = .welcome
    @State private var email = ""
    @State private var password = ""
    @State private var name = ""
    @State private var code = ""
    @State private var busy = false
    @State private var errorText: String?
    @FocusState private var focus: Field?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 0) {
                topBar
                if step == .welcome {
                    welcome
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            content
                            if let errorText {
                                Text(errorText)
                                    .font(.subheadline)
                                    .foregroundStyle(Color(red: 1, green: 0.42, blue: 0.4))
                            }
                            actions
                        }
                        .padding(.horizontal, 24)
                        .padding(.top, 24)
                    }
                    .scrollDismissesKeyboard(.interactively)
                }
            }
        }
        .preferredColorScheme(.dark)
        .animation(.smooth(duration: 0.25), value: step)
        .task(id: step) { await focusFirst() }
        .presentationDetents([.large])
    }

    private var topBar: some View {
        ZStack {
            HStack {
                Button {
                    back()
                } label: {
                    VIcon(step == .welcome ? "vl-close" : "vl-chevron-left", size: 22)
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(Color.white.opacity(0.14)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(step == .welcome ? Text("Close") : Text("Back"))
                Spacer()
            }
            topTitle
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .frame(height: 60)
    }

    @ViewBuilder
    private var topTitle: some View {
        if let index = signupIndex {
            VStack(spacing: 2) {
                Text("Create account").font(.headline).foregroundStyle(.white)
                Text("Step \(index) of 3").font(.caption).foregroundStyle(.white.opacity(0.6))
            }
        }
    }

    private var welcome: some View {
        VStack(spacing: 0) {
            Spacer()
            VStack(spacing: 16) {
                VIcon("vl-flower-fill", size: 84).foregroundStyle(Color.accentColor)
                Text("Villife")
                    .font(.custom("Montserrat-ExtraBold", size: 44))
                    .foregroundStyle(.white)
            }
            Spacer()
            VStack(spacing: 12) {
                Button {
                    step = .signupEmail
                } label: {
                    wideLabel("Sign up", filled: true)
                }
                .buttonStyle(.plain)
                Button {
                    step = .loginIdentity
                } label: {
                    wideLabel("Sign in", filled: false)
                }
                .buttonStyle(.plain)
                Button("Continue without an account") { leave() }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(.top, 8)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 28)
        }
    }

    private func wideLabel(_ title: LocalizedStringKey, filled: Bool) -> some View {
        Text(title)
            .font(.headline.weight(.bold))
            .foregroundStyle(filled ? Color.black : Color.white)
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background {
                if filled {
                    Capsule().fill(Color.white)
                } else {
                    Capsule().strokeBorder(Color.white.opacity(0.55), lineWidth: 1.5)
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case .welcome:
            EmptyView()
        case .loginIdentity:
            heading("Sign in")
            field("Email or name", text: $email, keyboard: .emailAddress, type: .username)
        case .loginPassword:
            heading("Password")
            field("Password", text: $password, secure: true, type: .password)
        case .loginCode, .signupCode:
            heading("Enter the code")
            hint("We sent a 6-digit code to your email.")
            field("Code from the email", text: $code, keyboard: .numberPad, type: .oneTimeCode)
        case .signupEmail:
            heading("What's your email?")
            field("Email", text: $email, keyboard: .emailAddress, type: .emailAddress)
        case .signupPassword:
            heading("Create a password")
            field("Password", text: $password, secure: true, type: .newPassword)
            hint("At least 8 characters.")
        case .signupName:
            heading("What's your name?")
            field("Name", text: $name, type: .nickname)
            hint("This name is used in your profile and greeting.")
        case .resetRequest:
            heading("Reset password")
            field("Email", text: $email, keyboard: .emailAddress, type: .emailAddress)
            hint("We will send a code to your email.")
        case .resetConfirm:
            heading("Set a new password")
            hint("We sent a 6-digit code to your email.")
            field("Code from the email", text: $code, keyboard: .numberPad, type: .oneTimeCode)
            field("New password", text: $password, secure: true, type: .newPassword, which: .secondary)
        }
    }

    @ViewBuilder
    private var actions: some View {
        primaryButton
        if step == .loginPassword {
            VStack(alignment: .leading, spacing: 14) {
                Button("Sign in with an email code") {
                    Task { await requestLoginCode() }
                }
                Button("Forgot password?") {
                    errorText = nil
                    step = .resetRequest
                }
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.top, 8)
        }
    }

    private var primaryButton: some View {
        Button {
            Task { await next() }
        } label: {
            Group {
                if busy {
                    ProgressView().tint(.black)
                } else {
                    Text(nextTitle).font(.headline.weight(.bold))
                }
            }
            .foregroundStyle(.black)
            .padding(.horizontal, 30)
            .frame(minWidth: 130)
            .frame(height: 52)
            .background(Capsule().fill(Color.white))
        }
        .buttonStyle(.plain)
        .disabled(busy || !canNext)
        .opacity(canNext ? 1 : 0.4)
        .padding(.top, 6)
    }

    private func heading(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.system(size: 30, weight: .bold))
            .foregroundStyle(.white)
    }

    private func hint(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(.white.opacity(0.65))
    }

    private func field(
        _ title: LocalizedStringKey,
        text: Binding<String>,
        secure: Bool = false,
        keyboard: UIKeyboardType = .default,
        type: UITextContentType? = nil,
        which: Field = .primary
    ) -> some View {
        Group {
            if secure {
                SecureField("", text: text, prompt: Text(title))
            } else {
                TextField("", text: text, prompt: Text(title))
            }
        }
        .textContentType(type)
        .keyboardType(keyboard)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .submitLabel(.next)
        .font(.title3)
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .frame(height: 58)
        .background(Color.white.opacity(0.13), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .focused($focus, equals: which)
        .onSubmit {
            if canNext && !busy { Task { await next() } }
        }
    }

    private var signupIndex: Int? {
        switch step {
        case .signupEmail: return 1
        case .signupPassword: return 2
        case .signupName: return 3
        default: return nil
        }
    }

    private var nextTitle: LocalizedStringKey {
        switch step {
        case .loginPassword: return "Sign in"
        case .loginCode, .signupCode: return "Confirm"
        case .signupName: return "Create account"
        case .resetRequest: return "Send code"
        case .resetConfirm: return "Set new password"
        default: return "Next"
        }
    }

    private var canNext: Bool {
        let trimmed = email.trimmingCharacters(in: .whitespacesAndNewlines)
        switch step {
        case .welcome: return false
        case .loginIdentity: return !trimmed.isEmpty
        case .loginPassword: return !password.isEmpty
        case .loginCode, .signupCode: return code.count >= 4
        case .signupEmail, .resetRequest: return trimmed.contains("@") && trimmed.contains(".")
        case .signupPassword: return password.count >= 8
        case .signupName: return !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .resetConfirm: return code.count >= 4 && password.count >= 8
        }
    }

    private func focusFirst() async {
        guard step != .welcome else { return }
        try? await Task.sleep(for: .milliseconds(250))
        focus = .primary
    }

    private func back() {
        errorText = nil
        switch step {
        case .welcome: leave()
        case .loginIdentity, .signupEmail, .signupCode: step = .welcome
        case .loginPassword: step = .loginIdentity
        case .loginCode: step = .loginPassword
        case .signupPassword: step = .signupEmail
        case .signupName: step = .signupPassword
        case .resetRequest: step = .loginPassword
        case .resetConfirm: step = .resetRequest
        }
    }

    private func finish() {
        if appearance.userName.isEmpty, let display = account.profile?.displayName, !display.isEmpty {
            appearance.userName = display
            appearance.persist()
        }
        leave()
    }

    private func leave() {
        if let onDone { onDone() } else { dismiss() }
    }

    private func requestLoginCode() async {
        busy = true
        errorText = nil
        defer { busy = false }
        do {
            try await account.requestCode(email: email)
            code = ""
            step = .loginCode
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func next() async {
        errorText = nil
        switch step {
        case .welcome:
            return
        case .loginIdentity:
            step = .loginPassword
            return
        case .signupEmail:
            step = .signupPassword
            return
        case .signupPassword:
            step = .signupName
            return
        default:
            break
        }
        busy = true
        defer { busy = false }
        do {
            switch step {
            case .loginPassword:
                try await account.signIn(identity: email, password: password)
                finish()
            case .loginCode, .signupCode:
                try await account.verifyCode(email: email, code: code)
                finish()
            case .signupName:
                try await account.register(email: email, password: password, name: name)
                if account.isSignedIn {
                    finish()
                } else {
                    code = ""
                    step = .signupCode
                }
            case .resetRequest:
                try await account.requestPasswordReset(email: email)
                code = ""
                password = ""
                step = .resetConfirm
            case .resetConfirm:
                try await account.confirmPasswordReset(email: email, code: code, password: password)
                try await account.signIn(identity: email, password: password)
                finish()
            default:
                break
            }
        } catch let failure as AccountError where failure.code == "email not verified" {
            if !failure.email.isEmpty { email = failure.email }
            do {
                try await account.requestCode(email: email)
                code = ""
                step = .loginCode
                errorText = failure.localizedDescription
            } catch {
                errorText = error.localizedDescription
            }
        } catch {
            errorText = error.localizedDescription
        }
    }
}
