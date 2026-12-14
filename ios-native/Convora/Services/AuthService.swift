import Foundation
import Observation
import Security

/// The signed-in person.
struct AppUser: Codable, Equatable, Sendable {
    var id: String
    var email: String
    var name: String?
}

/// Why signing in failed, in words for the person.
struct AuthError: Error, Equatable {
    var message: String
}

/// Email and password accounts on Convora's Firebase project (convora-1f685),
/// through Firebase's REST API: the same accounts as the Android app, with
/// ID tokens the server accepts. Google sign-in comes with the Firebase SDK
/// in a later stage.
@Observable
final class AuthService {
    /// Firebase's public web API key (the same one the Android app ships).
    static let apiKey = "AIzaSyCCWsR74QgAusquElQSz0VWVkFSMdIywjY"

    private(set) var user: AppUser?

    private var idToken: String?
    private var expiresAt = Date.distantPast
    private let keychain = Keychain(service: "com.convora.convora.auth")
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
        if let data = keychain.read("user"),
           let saved = try? JSONDecoder().decode(AppUser.self, from: data),
           keychain.read("refreshToken") != nil {
            user = saved
        }
    }

    var isSignedIn: Bool { user != nil }

    func signIn(email: String, password: String) async throws {
        try await authenticate("accounts:signInWithPassword", email: email, password: password)
    }

    func signUp(email: String, password: String, name: String?) async throws {
        try await authenticate("accounts:signUp", email: email, password: password)
        if let name, !name.isEmpty { try? await setName(name) }
    }

    func signOut() {
        user = nil
        idToken = nil
        expiresAt = .distantPast
        keychain.delete("user")
        keychain.delete("refreshToken")
    }

    /// Changes the account's display name.
    func setName(_ name: String) async throws {
        guard let token = await token() else { return }
        _ = try await post(
            "https://identitytoolkit.googleapis.com/v1/accounts:update?key=\(Self.apiKey)",
            ["idToken": token, "displayName": name, "returnSecureToken": false]
        )
        user?.name = name
        save()
    }

    /// Deletes the Firebase account. The server's data goes first, through
    /// `ConvoraAPI.deleteAccount`.
    func deleteAccount() async throws {
        guard let token = await token() else { return }
        _ = try await post(
            "https://identitytoolkit.googleapis.com/v1/accounts:delete?key=\(Self.apiKey)",
            ["idToken": token]
        )
        signOut()
    }

    /// A fresh ID token for the server, refreshed when it has under five
    /// minutes left; nil when signed out or offline.
    func token() async -> String? {
        if let idToken, expiresAt.timeIntervalSinceNow > 300 { return idToken }
        guard let refresh = keychain.read("refreshToken").flatMap({ String(data: $0, encoding: .utf8) }) else {
            return nil
        }
        guard let json = try? await postForm(
            "https://securetoken.googleapis.com/v1/token?key=\(Self.apiKey)",
            "grant_type=refresh_token&refresh_token=\(refresh)"
        ) else { return nil }
        guard let token = json["id_token"] as? String else { return nil }
        idToken = token
        expiresAt = Date().addingTimeInterval(Double(json["expires_in"] as? String ?? "3600") ?? 3600)
        if let newRefresh = json["refresh_token"] as? String {
            keychain.write("refreshToken", Data(newRefresh.utf8))
        }
        return token
    }

    private func authenticate(_ method: String, email: String, password: String) async throws {
        let json = try await post(
            "https://identitytoolkit.googleapis.com/v1/\(method)?key=\(Self.apiKey)",
            ["email": email, "password": password, "returnSecureToken": true]
        )
        guard
            let token = json["idToken"] as? String,
            let refresh = json["refreshToken"] as? String,
            let id = json["localId"] as? String
        else { throw AuthError(message: tr("authUnknown", ["detail": ""])) }
        idToken = token
        expiresAt = Date().addingTimeInterval(Double(json["expiresIn"] as? String ?? "3600") ?? 3600)
        keychain.write("refreshToken", Data(refresh.utf8))
        let name = (json["displayName"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        user = AppUser(id: id, email: json["email"] as? String ?? email, name: name)
        save()
    }

    private func save() {
        if let user, let data = try? JSONEncoder().encode(user) {
            keychain.write("user", data)
        }
    }

    private func post(_ url: String, _ body: [String: Any]) async throws -> [String: Any] {
        var r = URLRequest(url: URL(string: url)!, timeoutInterval: 20)
        r.httpMethod = "POST"
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try JSONSerialization.data(withJSONObject: body)
        return try await send(r)
    }

    private func postForm(_ url: String, _ body: String) async throws -> [String: Any] {
        var r = URLRequest(url: URL(string: url)!, timeoutInterval: 20)
        r.httpMethod = "POST"
        r.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        r.httpBody = Data(body.utf8)
        return try await send(r)
    }

    private func send(_ r: URLRequest) async throws -> [String: Any] {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: r)
        } catch {
            throw AuthError(message: tr("authNetwork"))
        }
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if (200..<300).contains(status) { return json }
        let code = (json["error"] as? [String: Any])?["message"] as? String ?? ""
        throw AuthError(message: Self.message(for: code))
    }

    /// Firebase's error codes in the app's words (the Android app's texts).
    static func message(for code: String) -> String {
        switch code.split(separator: " ").first.map(String.init) ?? code {
        case "INVALID_LOGIN_CREDENTIALS", "INVALID_PASSWORD", "EMAIL_NOT_FOUND":
            tr("authWrongCredentials")
        case "EMAIL_EXISTS": tr("authEmailInUse")
        case "WEAK_PASSWORD": tr("authWeakPassword")
        case "INVALID_EMAIL", "MISSING_EMAIL": tr("authInvalidEmail")
        case "TOO_MANY_ATTEMPTS_TRY_LATER": tr("authTooManyAttempts")
        default: tr("authUnknown", ["detail": code.isEmpty ? "" : " (\(code))"])
        }
    }
}

/// A small wrapper around the Keychain for the sign-in's secrets.
struct Keychain {
    let service: String

    func read(_ key: String) -> Data? {
        var query = base(key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess else { return nil }
        return out as? Data
    }

    func write(_ key: String, _ data: Data) {
        delete(key)
        var query = base(key)
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(query as CFDictionary, nil)
    }

    func delete(_ key: String) {
        SecItemDelete(base(key) as CFDictionary)
    }

    private func base(_ key: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
        ]
    }
}
