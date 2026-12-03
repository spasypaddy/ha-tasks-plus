import Foundation
import Security

struct APIError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

/// Talks to Tasks Plus on Home Assistant, using a long-lived access token.
final class API {
    let base: URL
    private let token: String

    init(baseURL: String, token: String) throws {
        self.base = try API.normalize(baseURL)
        self.token = token
    }

    /// Keeps only the server part, so a copied page address still works.
    static func normalize(_ input: String) throws -> URL {
        var s = input.trimmed
        if !s.contains("://") { s = "https://" + s }
        guard let parts = URLComponents(string: s), let scheme = parts.scheme,
              let host = parts.host, !host.isEmpty else {
            throw APIError(message: "That address doesn't look right. Use the full address, starting https://")
        }
        var c = URLComponents()
        c.scheme = scheme
        c.host = host
        c.port = parts.port
        guard let url = c.url else {
            throw APIError(message: "That address doesn't look right. Use the full address, starting https://")
        }
        return url
    }

    private func request(_ path: String, method: String, body: [String: Any]?) async throws -> Data {
        var req = URLRequest(url: base.appendingPathComponent(path))
        req.httpMethod = method
        req.timeoutInterval = 15
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let result: (Data, URLResponse)
        do {
            result = try await URLSession.shared.data(for: req)
        } catch {
            throw APIError(message: "Can't reach Home Assistant. Check your connection and the address.")
        }
        let data = result.0
        let code = (result.1 as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            switch code {
            case 401, 403:
                throw APIError(message: "Home Assistant didn't accept the token. Check it in Settings.")
            case 404:
                throw APIError(message: "Tasks Plus wasn't found. Update it in HACS to 1.1.0 or later.")
            default:
                let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
                let message = json?["message"] as? String
                throw APIError(message: message ?? "Home Assistant returned error \(code).")
            }
        }
        return data
    }

    func list() async throws -> [TaskItem] {
        let data = try await request("api/tasks_plus/tasks", method: "GET", body: nil)
        do {
            return try JSONDecoder().decode(TaskListResponse.self, from: data).tasks
        } catch {
            throw APIError(message: "That address answered, but not with your tasks. Use just the start of the address, like https://xxxx.ui.nabu.casa")
        }
    }

    func add(_ fields: [String: Any]) async throws {
        _ = try await request("api/tasks_plus/tasks", method: "POST", body: fields)
    }

    func update(_ taskId: String, _ changes: [String: Any]) async throws {
        _ = try await request("api/tasks_plus/tasks/\(taskId)", method: "POST", body: ["changes": changes])
    }
}

/// The address lives in the app's settings; the token in your login keychain.
enum Prefs {
    static var url: String {
        get { UserDefaults.standard.string(forKey: "url") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "url") }
    }

    static var token: String {
        get { Keychain.read() ?? "" }
        set { Keychain.save(newValue) }
    }
}

enum Keychain {
    private static let base: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "com.spasypaddy.tasksplus",
        kSecAttrAccount as String: "token",
    ]

    static func read() -> String? {
        var query = base
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess,
              let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func save(_ value: String) {
        SecItemDelete(base as CFDictionary)
        var add = base
        add[kSecValueData as String] = Data(value.utf8)
        SecItemAdd(add as CFDictionary, nil)
    }
}
