import Foundation
import Security

enum TransferKeychain {
    enum Failure: Error {
        case operation(OSStatus)
        case unexpectedValue
    }

    private static let service = (Bundle.main.bundleIdentifier ?? "com.DavidMartintez.AnimenzPlayer") + ".transfer"

    static func load(_ account: String) throws -> Data? {
        var attributes = attributes(for: account)
        attributes[kSecReturnData as String] = true
        attributes[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: CFTypeRef?
        let status = SecItemCopyMatching(attributes as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw Failure.operation(status) }
        guard let data = result as? Data else { throw Failure.unexpectedValue }
        return data
    }

    static func save(_ data: Data, account: String) throws {
        if try insertIfAbsent(data, account: account) { return }
        let changes = [kSecValueData as String: data]
        let status = SecItemUpdate(attributes(for: account) as CFDictionary, changes as CFDictionary)
        guard status == errSecSuccess else { throw Failure.operation(status) }
    }

    static func delete(_ account: String) throws {
        let status = SecItemDelete(attributes(for: account) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw Failure.operation(status) }
    }

    static func insertIfAbsent(_ data: Data, account: String) throws -> Bool {
        var attributes = attributes(for: account)
        #if os(iOS)
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        attributes[kSecAttrSynchronizable as String] = false
        #endif
        attributes[kSecValueData as String] = data

        let status = SecItemAdd(attributes as CFDictionary, nil)
        if status == errSecDuplicateItem { return false }
        guard status == errSecSuccess else { throw Failure.operation(status) }
        return true
    }

    private static func attributes(for account: String) -> [String: Any] {
        // The Personal Team Mac build has no application identifier entitlement.
        // The login Keychain grants access to the creating app by default.
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }
}
