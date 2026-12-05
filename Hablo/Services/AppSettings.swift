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

enum PlaybackSpeed: String, CaseIterable, Identifiable {
    case normal = "1"
    case reduced = "0.75"
    case slow = "0.6"

    var id: String { rawValue }

    var multiplier: Float {
        switch self {
        case .normal: return 1
        case .reduced: return 0.75
        case .slow: return 0.6
        }
    }

    var title: String {
        switch self {
        case .normal: return "1×"
        case .reduced: return "0.75×"
        case .slow: return "0.6×"
        }
    }

    var slower: PlaybackSpeed {
        switch self {
        case .normal: return .reduced
        case .reduced, .slow: return .slow
        }
    }
}

enum AppSettings {
    static let workerURLKey = "hablo.workerURL"
    static let speechRateKey = "hablo.speechRate"
    static let playbackSpeedKey = "hablo.playbackSpeed"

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
            let speed = storedPlaybackSpeed ?? .normal
            return SpeechPace.utteranceRate(speed.multiplier)
        }
        set { UserDefaults.standard.set(newValue, forKey: speechRateKey) }
    }

    static var hasPlaybackChoice: Bool {
        UserDefaults.standard.object(forKey: playbackSpeedKey) != nil
            || UserDefaults.standard.object(forKey: speechRateKey) != nil
    }

    static func defaultPace(for level: LearnerLevel) -> PlaybackSpeed {
        switch level {
        case .absoluteBeginner: return .slow
        case .beginner: return .reduced
        case .upperBeginner, .intermediate, .upperIntermediate, .advanced: return .normal
        }
    }

    /// A saved choice wins. Otherwise the level picks the pace.
    static func playbackSpeed(for level: LearnerLevel) -> PlaybackSpeed {
        if let stored = storedPlaybackSpeed { return stored }
        return defaultPace(for: level)
    }

    static func setPlaybackSpeed(_ speed: PlaybackSpeed) {
        UserDefaults.standard.set(speed.rawValue, forKey: playbackSpeedKey)
    }

    private static var storedPlaybackSpeed: PlaybackSpeed? {
        if let raw = UserDefaults.standard.string(forKey: playbackSpeedKey),
           let speed = PlaybackSpeed(rawValue: raw) {
            return speed
        }
        guard UserDefaults.standard.object(forKey: speechRateKey) != nil else { return nil }
        let value = UserDefaults.standard.float(forKey: speechRateKey)
        if value < 0.40 { return .slow }
        if value < 0.50 { return .reduced }
        return .normal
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
