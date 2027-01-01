import Foundation
import Security

/// The items go to the first group of `keychain-access-groups` in the entitlements, the one shared with the widget.
nonisolated enum Keychain {
    private static let service = "com.yaskovdev.milestone"

    static func read(_ account: String) -> String? {
        var result: AnyObject?
        let status = SecItemCopyMatching([
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
            kSecReturnData: true,
        ] as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Moves the item written before the widget appeared to the group shared with the widget, which is the default group now.
    static func share(_ account: String) {
        let key = "keychainShared." + account
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        if let value = read(account) { write(value, for: account) }
        UserDefaults.standard.set(true, forKey: key)
    }

    static func write(_ value: String?, for account: String) {
        let query = [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account] as CFDictionary
        SecItemDelete(query)
        guard let value else { return }
        SecItemAdd([
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlock,
            kSecValueData: Data(value.utf8),
        ] as CFDictionary, nil)
    }
}
