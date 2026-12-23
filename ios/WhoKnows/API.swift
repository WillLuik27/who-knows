import Foundation
import Security

struct APIError: LocalizedError {
    var message: String
    var status = 0
    var errorDescription: String? { message }
}

/// A small client for the three Supabase endpoints the app uses: sign-in, database functions and one edge function.
@MainActor
final class API {
    static let shared = API()

    struct Session: Codable {
        var access: String
        var refresh: String
        var expires: Double
        var apple: Bool
    }

    private(set) var session: Session? = Keychain.load()
    private var renewing: Task<String, Error>?

    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }()

    // MARK: Sign-in

    private struct TokenReply: Decodable {
        struct User: Decodable {
            struct Meta: Decodable { var provider: String? }
            var appMetadata: Meta?
        }
        var accessToken: String
        var refreshToken: String
        var expiresIn: Double?
        var user: User?
    }

    func signInWithApple(idToken: String, nonce: String) async throws {
        try await token("id_token", ["provider": "apple", "id_token": idToken, "nonce": nonce])
    }

    func signIn(email: String, password: String) async throws {
        try await token("password", ["email": email, "password": password])
    }

    private func token(_ grant: String, _ body: [String: Any]) async throws {
        let data = try await post("/auth/v1/token?grant_type=" + grant, body, bearer: nil)
        let r = try decoder.decode(TokenReply.self, from: data)
        let apple = r.user?.appMetadata?.provider.map { $0 == "apple" } ?? session?.apple ?? true
        session = Session(access: r.accessToken, refresh: r.refreshToken, expires: Date().timeIntervalSince1970 + (r.expiresIn ?? 3600), apple: apple)
        Keychain.save(session)
    }

    func signOut() {
        if let bearer = session?.access {
            let phone = Alerts.shared.token
            Task {
                if let phone { _ = try? await post("/rest/v1/rpc/wk_forget_device", ["token": phone], bearer: bearer) } // no more notifications here
                _ = try? await post("/auth/v1/logout?scope=local", [:], bearer: bearer)
            }
        }
        forget()
    }

    func forget() {
        session = nil
        Keychain.save(nil)
    }

    private func bearer(force: Bool = false) async throws -> String {
        guard let s = session else { throw APIError(message: "Please sign in again.", status: 401) }
        if !force, s.expires - Date().timeIntervalSince1970 > 60 { return s.access }
        if let renewing { return try await renewing.value }
        let task = Task { () throws -> String in
            do { try await self.token("refresh_token", ["refresh_token": s.refresh]) } catch let e as APIError where (400..<500).contains(e.status) && e.status != 429 {
                self.forget()
                throw APIError(message: "Please sign in again.", status: 401)
            }
            return self.session?.access ?? ""
        }
        renewing = task
        defer { renewing = nil }
        return try await task.value
    }

    // MARK: Calls

    func call<T: Decodable>(_ name: String, _ args: [String: Any] = [:]) async throws -> T {
        try decoder.decode(T.self, from: try await raw(name, args))
    }

    func run(_ name: String, _ args: [String: Any] = [:]) async throws {
        _ = try await raw(name, args)
    }

    private func raw(_ name: String, _ args: [String: Any]) async throws -> Data {
        #if DEBUG
        if Mock.on { return Mock.reply(name, args) }
        #endif
        let path = "/rest/v1/rpc/wk_" + name
        do { return try await post(path, args, bearer: try await bearer()) } catch let e as APIError where e.status == 401 && session != nil {
            return try await post(path, args, bearer: try await bearer(force: true))
        }
    }

    /// Best effort: the account is deleted either way.
    func revokeApple(code: String) async {
        guard let b = try? await bearer() else { return }
        _ = try? await post("/functions/v1/apple-revoke", ["code": code], bearer: b)
    }

    private func post(_ path: String, _ body: [String: Any], bearer: String?) async throws -> Data {
        guard !Config.supabaseURL.isEmpty, let url = URL(string: Config.supabaseURL + path) else {
            throw APIError(message: "This build isn't connected to a server yet.")
        }
        var r = URLRequest(url: url, timeoutInterval: 20)
        r.httpMethod = "POST"
        r.setValue(Config.supabaseKey, forHTTPHeaderField: "apikey")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let bearer { r.setValue("Bearer " + bearer, forHTTPHeaderField: "Authorization") }
        r.httpBody = try JSONSerialization.data(withJSONObject: body)
        let data: Data, reply: URLResponse
        do { (data, reply) = try await URLSession.shared.data(for: r) } catch is CancellationError { throw CancellationError() } catch let e as URLError where e.code == .cancelled { throw CancellationError() } catch {
            throw APIError(message: "Can't reach Who Knows. Check your connection.")
        }
        let status = (reply as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            let j = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            let said = j?["message"] as? String ?? j?["msg"] as? String ?? j?["error_description"] as? String
            throw APIError(message: status >= 500 ? "Something went wrong on our side. Try again." : said ?? "Something went wrong. Try again.", status: status)
        }
        return data
    }
}

private enum Keychain {
    private static let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "who-knows", kSecAttrAccount as String: "session"]

    static func load() -> API.Session? {
        var q = query, out: CFTypeRef?
        q[kSecReturnData as String] = true
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return try? JSONDecoder().decode(API.Session.self, from: d)
    }

    static func save(_ s: API.Session?) {
        SecItemDelete(query as CFDictionary)
        guard let s, let d = try? JSONEncoder().encode(s) else { return }
        var q = query
        q[kSecValueData as String] = d
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(q as CFDictionary, nil)
    }
}
