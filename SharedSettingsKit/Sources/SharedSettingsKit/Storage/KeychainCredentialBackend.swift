import Foundation
#if canImport(Security)
import Security
#endif

/// Device-bound policies do not transfer to a different device on backup restoration.
/// This is not a promise that encrypted device backups contain no Keychain material.
public enum CredentialProtection: Sendable {
    /// Supports approved consumers after first unlock, including background work.
    case afterFirstUnlockThisDeviceOnly
    case whenUnlockedThisDeviceOnly
}

/// Public Security APIs only. Missing entitlements are errors, never empty stores.
public final class KeychainCredentialBackend: CredentialStorageBackend, @unchecked Sendable {
    private let service: String
    private let protection: CredentialProtection

    public init(service: String = "com.itorah.shared.credentials",
                protection: CredentialProtection = .afterFirstUnlockThisDeviceOnly) {
        self.service = service
        self.protection = protection
    }

    #if canImport(Security)
    private func query(key: String, accessGroup: String?) throws -> [String: Any] {
        guard let accessGroup, !accessGroup.isEmpty, !accessGroup.contains("$("),
              !accessGroup.contains(where: { $0.isWhitespace || $0.isNewline }) else {
            throw SharedSettingsError.missingKeychainAccessGroup
        }
        return [kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service, kSecAttrAccount as String: key,
                kSecAttrAccessGroup as String: accessGroup,
                kSecAttrSynchronizable as String: false]
    }

    private var accessibility: CFString {
        switch protection {
        case .afterFirstUnlockThisDeviceOnly: return kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        case .whenUnlockedThisDeviceOnly: return kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        }
    }
    #endif

    public func get(key: String, accessGroup: String?) throws -> Data? {
        #if canImport(Security)
        var query = try query(key: key, accessGroup: accessGroup)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        switch status {
        case errSecSuccess:
            guard let data = result as? Data else { throw KeychainError.invalidEncoding }
            return data
        case errSecItemNotFound: return nil
        default: throw KeychainError.unhandledStatus(status)
        }
        #else
        throw SharedSettingsError.unsupportedPlatform
        #endif
    }

    public func set(data: Data, key: String, accessGroup: String?) throws {
        #if canImport(Security)
        let query = try query(key: key, accessGroup: accessGroup)
        let update: [String: Any] = [kSecValueData as String: data,
                                    kSecAttrAccessible as String: accessibility]
        // Another process can insert between update and add. Retry only duplicate races.
        for _ in 0..<3 {
            let status = SecItemUpdate(query as CFDictionary, update as CFDictionary)
            if status == errSecSuccess { return }
            guard status == errSecItemNotFound else { throw KeychainError.unhandledStatus(status) }
            var insert = query
            for (attribute, value) in update { insert[attribute] = value }
            let added = SecItemAdd(insert as CFDictionary, nil)
            if added == errSecSuccess { return }
            guard added == errSecDuplicateItem else { throw KeychainError.unhandledStatus(added) }
        }
        throw KeychainError.unhandledStatus(errSecDuplicateItem)
        #else
        throw SharedSettingsError.unsupportedPlatform
        #endif
    }

    public func insertIfAbsent(data: Data, key: String, accessGroup: String?) throws -> Bool {
        #if canImport(Security)
        var query = try query(key: key, accessGroup: accessGroup)
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = accessibility
        let status = SecItemAdd(query as CFDictionary, nil)
        if status == errSecSuccess { return true }
        if status == errSecDuplicateItem { return false }
        throw KeychainError.unhandledStatus(status)
        #else
        throw SharedSettingsError.unsupportedPlatform
        #endif
    }

    public func delete(key: String, accessGroup: String?) throws {
        #if canImport(Security)
        let query = try query(key: key, accessGroup: accessGroup)
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.unhandledStatus(status)
        }
        #else
        throw SharedSettingsError.unsupportedPlatform
        #endif
    }

    public func contains(key: String, accessGroup: String?) throws -> Bool {
        #if canImport(Security)
        var query = try query(key: key, accessGroup: accessGroup)
        query[kSecReturnAttributes as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        let status = SecItemCopyMatching(query as CFDictionary, nil)
        switch status {
        case errSecSuccess: return true
        case errSecItemNotFound: return false
        default: throw KeychainError.unhandledStatus(status)
        }
        #else
        throw SharedSettingsError.unsupportedPlatform
        #endif
    }

    public func keys(accessGroup: String?) throws -> [String] {
        #if canImport(Security)
        var query = try query(key: "", accessGroup: accessGroup)
        query.removeValue(forKey: kSecAttrAccount as String)
        query[kSecReturnAttributes as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitAll
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return [] }
        guard status == errSecSuccess else { throw KeychainError.unhandledStatus(status) }
        guard let items = result as? [[String: Any]] else { throw KeychainError.invalidEncoding }
        return items.compactMap { $0[kSecAttrAccount as String] as? String }.sorted()
        #else
        throw SharedSettingsError.unsupportedPlatform
        #endif
    }
}

public enum KeychainError: LocalizedError, Equatable, Sendable {
    case unhandledStatus(Int32)
    case invalidEncoding

    public var errorDescription: String? {
        switch self {
        case .unhandledStatus(let status):
            switch status {
            case -34018: return "This signed app does not have access to the shared Keychain group."
            case -25308: return "Unlock the device to access this credential."
            case -25293: return "Keychain authentication was not accepted."
            case -128: return "Keychain authentication was cancelled."
            default: return "Keychain operation failed with OSStatus \(status)."
            }
        case .invalidEncoding: return "Unable to decode the stored credential."
        }
    }
}
