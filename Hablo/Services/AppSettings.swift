import Foundation
import Security

enum BuildDefaults {
    static var workerURL: String {
        usable(Bundle.main.object(forInfoDictionaryKey: "HabloWorkerURL") as? String)
    }

    static var accessToken: String {
        usable(Bundle.main.object(forInfoDictionaryKey: "HabloAccessToken") as? String)
    }

    static func usable(_ raw: String?) -> String {
        let value = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if value.isEmpty || value.contains("$(") { return "" }
        return value
    }
}

enum AppSettings {
    static let workerURLKey = "hablo.workerURL"
    static let speechRateKey = "hablo.speechRate"

    static var workerURL: String {
        get {
            let override = UserDefaults.standard.string(forKey: workerURLKey)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return override.isEmpty ? BuildDefaults.workerURL : override
        }
        set {
            let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty || trimmed == BuildDefaults.workerURL {
                UserDefaults.standard.removeObject(forKey: workerURLKey)
            } else {
                UserDefaults.standard.set(trimmed, forKey: workerURLKey)
            }
        }
    }

    static var accessToken: String {
        if let saved = KeychainToken.load(), !saved.isEmpty { return saved }
        return BuildDefaults.accessToken
    }

    static var speechRate: Float {
        get {
            guard UserDefaults.standard.object(forKey: speechRateKey) != nil else { return 0.46 }
            let value = UserDefaults.standard.float(forKey: speechRateKey)
            return min(0.6, max(0.35, value))
        }
        set { UserDefaults.standard.set(newValue, forKey: speechRateKey) }
    }

    static var hasWorker: Bool {
        guard let url = URL(string: workerURL), url.scheme == "https" else { return false }
        return true
    }
}

enum KeychainToken {
    private static let service = "com.zenithworkspaces.hablo"
    private static let account = "worker-access-token"

    static func load() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func save(_ token: String) {
        let data = Data(token.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
        guard !token.isEmpty else { return }
        var add = query
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }
}
