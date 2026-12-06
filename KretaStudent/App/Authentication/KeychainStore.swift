import Foundation
import Security

public protocol SecureStore: Sendable {
    func save(_ data: Data, forKey key: String) throws
    func load(forKey key: String) -> Data?
    func delete(forKey key: String)
}

/// Real iOS Keychain storage for session cookies and active institute metadata.
/// Credentials/passwords are never stored; only authorized session metadata is persisted locally.
public final class KeychainStore: SecureStore, @unchecked Sendable {
    private let service: String

    public init(service: String = "hu.kretastudent.session") {
        self.service = service
    }

    public func save(_ data: Data, forKey key: String) throws {
        delete(forKey: key)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw KeychainError.unhandledStatus(status)
        }
    }

    public func load(forKey key: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess else { return nil }
        return result as? Data
    }

    public func delete(forKey key: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
        SecItemDelete(query as CFDictionary)
    }
}

public enum KeychainError: Error, Equatable {
    case unhandledStatus(OSStatus)
}
