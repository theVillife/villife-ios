import Foundation
import Observation
import Security

struct AccountError: LocalizedError {
    let message: String
    var code = ""
    var email = ""
    var errorDescription: String? { message }
}

enum AccountAPI {
    static let base = URL(string: "https://api.villife.org")!

    static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.timeoutIntervalForRequest = 20
        return URLSession(configuration: configuration)
    }()

    static func request(
        _ method: String,
        _ path: String,
        query: [URLQueryItem] = [],
        body: [String: Any]? = nil,
        token: String? = nil
    ) async throws -> (data: Data, status: Int) {
        var components = URLComponents(url: base, resolvingAgainstBaseURL: false)!
        components.path = path
        components.queryItems = query.isEmpty ? nil : query
        var request = URLRequest(url: components.url!)
        request.httpMethod = method
        if let token { request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization") }
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw AccountError(message: String(localized: "The server returned an unexpected response")) }
        return (data, http.statusCode)
    }

    static func message(from data: Data, status: Int) -> String {
        let raw = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String ?? ""
        switch raw {
        case "invalid credentials": return String(localized: "Wrong email or password")
        case "email already registered": return String(localized: "This email is already registered")
        case "too many requests": return String(localized: "Too many requests, try again in a minute")
        case "code expired": return String(localized: "The code has expired")
        case "invalid code": return String(localized: "Wrong code")
        case "invalid email": return String(localized: "Enter a valid email")
        case "email delivery unavailable": return String(localized: "Could not send the email right now")
        case "session unavailable": return String(localized: "This QR code has expired")
        case "not found": return String(localized: "This QR code has expired")
        case "unauthorized": return String(localized: "Please sign in again")
        case "email not verified": return String(localized: "Confirm your email with the code we send")
        case "too many attempts": return String(localized: "Too many attempts, try again later")
        case "auth unavailable": return String(localized: "Sign-in is temporarily unavailable")
        default:
            return raw.isEmpty ? String(localized: "The server returned an unexpected response") : raw
        }
    }
}

private enum Keychain {
    private static let service = "com.villife.player.account"
    private static let key = "token"

    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: key]
    }

    static func read() -> String? {
        var request = query
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func write(_ value: String?) {
        SecItemDelete(query as CFDictionary)
        guard let value, let data = value.data(using: .utf8) else { return }
        var item = query
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(item as CFDictionary, nil)
    }
}

struct AccountProfile: Codable, Equatable {
    var id: String
    var email: String
    var displayName: String
    var role: String
}

@MainActor @Observable
final class Account {
    var profile: AccountProfile?
    private(set) var token: String?

    @ObservationIgnored private let defaults = UserDefaults.standard

    init() {
        token = Keychain.read()
        if token != nil,
           let data = defaults.data(forKey: "accountProfile"),
           let stored = try? JSONDecoder().decode(AccountProfile.self, from: data) {
            profile = stored
        }
    }

    var isSignedIn: Bool { token != nil && profile != nil }

    func validate() async {
        guard let token else { return }
        guard let result = try? await AccountAPI.request("GET", "/auth/me", token: token) else { return }
        if result.status == 401 {
            clear()
            return
        }
        if result.status == 200, let object = try? JSONSerialization.jsonObject(with: result.data) as? [String: Any] {
            store(profile: parseProfile(object), token: token)
        }
    }

    func signIn(identity: String, password: String) async throws {
        let result = try await call("/auth/login", ["email": identity.trimmingCharacters(in: .whitespacesAndNewlines), "password": password])
        try finish(result)
    }

    func register(email: String, password: String, name: String) async throws {
        let result = try await call("/auth/register", [
            "email": email.trimmingCharacters(in: .whitespacesAndNewlines),
            "password": password,
            "displayName": name.trimmingCharacters(in: .whitespacesAndNewlines)
        ])
        let object = try JSONSerialization.jsonObject(with: result.data) as? [String: Any]
        if object?["token"] == nil, object?["needsVerification"] as? Bool == true { return }
        try finish(result)
    }

    func requestPasswordReset(email: String) async throws {
        _ = try await call("/auth/password/reset/request", ["email": email.trimmingCharacters(in: .whitespacesAndNewlines)])
    }

    func confirmPasswordReset(email: String, code: String, password: String) async throws {
        _ = try await call("/auth/password/reset/confirm", [
            "email": email.trimmingCharacters(in: .whitespacesAndNewlines),
            "code": code.trimmingCharacters(in: .whitespacesAndNewlines),
            "password": password
        ])
    }

    func requestCode(email: String) async throws {
        _ = try await call("/auth/email/request", ["email": email.trimmingCharacters(in: .whitespacesAndNewlines)])
    }

    func verifyCode(email: String, code: String) async throws {
        let result = try await call("/auth/email/verify", [
            "email": email.trimmingCharacters(in: .whitespacesAndNewlines),
            "code": code.trimmingCharacters(in: .whitespacesAndNewlines)
        ])
        try finish(result)
    }

    func respondToQR(session: String, approve: Bool) async throws {
        guard let token else { throw AccountError(message: String(localized: "Please sign in again")) }
        let result: (data: Data, status: Int)
        do {
            result = try await AccountAPI.request("POST", "/auth/qr/approve", body: [
                "session": session,
                "decision": approve ? "approve" : "deny"
            ], token: token)
        } catch {
            throw AccountError(message: String(localized: "No connection to the server"))
        }
        if result.status == 401 {
            clear()
            throw AccountError(message: String(localized: "Please sign in again"))
        }
        guard result.status == 200 else {
            throw AccountError(message: AccountAPI.message(from: result.data, status: result.status))
        }
    }

    func changePassword(current: String, new: String) async throws {
        guard let token else { throw AccountError(message: String(localized: "Please sign in again")) }
        _ = try await call("/auth/password/change", ["currentPassword": current, "newPassword": new], token: token)
        clear()
    }

    func requestEmailChange(_ email: String) async throws {
        guard let token else { throw AccountError(message: String(localized: "Please sign in again")) }
        _ = try await call("/auth/email/change/request", ["email": email.trimmingCharacters(in: .whitespacesAndNewlines)], token: token)
    }

    func confirmEmailChange(code: String) async throws {
        guard let token else { throw AccountError(message: String(localized: "Please sign in again")) }
        _ = try await call("/auth/email/change/confirm", ["code": code.trimmingCharacters(in: .whitespacesAndNewlines)], token: token)
        clear()
    }

    func signOut() {
        clear()
    }

    private func call(_ path: String, _ body: [String: Any], token: String? = nil) async throws -> (data: Data, status: Int) {
        let result: (data: Data, status: Int)
        do {
            result = try await AccountAPI.request("POST", path, body: body, token: token)
        } catch {
            throw AccountError(message: String(localized: "No connection to the server"))
        }
        guard (200..<300).contains(result.status) else {
            let object = try? JSONSerialization.jsonObject(with: result.data) as? [String: Any]
            throw AccountError(
                message: AccountAPI.message(from: result.data, status: result.status),
                code: object?["error"] as? String ?? "",
                email: object?["email"] as? String ?? ""
            )
        }
        return result
    }

    private func finish(_ result: (data: Data, status: Int)) throws {
        guard let object = try JSONSerialization.jsonObject(with: result.data) as? [String: Any],
              let token = object["token"] as? String, !token.isEmpty else {
            throw AccountError(message: String(localized: "The server returned an unexpected response"))
        }
        store(profile: parseProfile(object), token: token)
    }

    private func parseProfile(_ object: [String: Any]) -> AccountProfile {
        AccountProfile(
            id: object["id"] as? String ?? "",
            email: object["email"] as? String ?? "",
            displayName: object["displayName"] as? String ?? "",
            role: object["role"] as? String ?? "user"
        )
    }

    private func store(profile: AccountProfile, token: String) {
        Keychain.write(token)
        self.token = token
        self.profile = profile
        if let data = try? JSONEncoder().encode(profile) { defaults.set(data, forKey: "accountProfile") }
    }

    private func clear() {
        Keychain.write(nil)
        token = nil
        profile = nil
        defaults.removeObject(forKey: "accountProfile")
    }
}
