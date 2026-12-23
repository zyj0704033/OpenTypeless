import Foundation
import Security

/// Keeps the API key in the login keychain rather than in the settings file.
enum APIKeyStore {
    private static let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "OpenTypeless",
        kSecAttrAccount as String: "llm-api-key",
    ]

    static func read() -> String? {
        var q = query
        q[kSecReturnData as String] = true
        var item: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Returns false if the keychain refused. An empty key deletes the entry.
    static func write(_ key: String) -> Bool {
        if key.isEmpty {
            let s = SecItemDelete(query as CFDictionary)
            return s == errSecSuccess || s == errSecItemNotFound
        }
        let value = [kSecValueData as String: Data(key.utf8)]
        let s = SecItemUpdate(query as CFDictionary, value as CFDictionary)
        if s == errSecItemNotFound {
            return SecItemAdd(query.merging(value) { $1 } as CFDictionary, nil) == errSecSuccess
        }
        return s == errSecSuccess
    }
}
