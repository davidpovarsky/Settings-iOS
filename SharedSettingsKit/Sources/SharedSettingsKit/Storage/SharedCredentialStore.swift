import Foundation

/// Secure records remain in Keychain; App Group files contain display metadata only.
public final class SharedCredentialStore: @unchecked Sendable {
    public static let shared = SharedCredentialStore()

    /// Xcode expands this Info.plist value with the provisioning profile's App ID prefix.
    /// An unresolved or absent value fails at the backend, without a private-store fallback.
    public static var defaultAccessGroup: String {
        Bundle.main.object(forInfoDictionaryKey: "SharedKeychainAccessGroup") as? String ?? ""
    }

    private let backend: CredentialStorageBackend
    public let configuredAccessGroup: String?
    private let errorLock = NSLock()
    private var compatibilityFailure: String?
    private static let envelopePrefix = Data("iTorahCredential.v2\n".utf8)

    public init(backend: CredentialStorageBackend = KeychainCredentialBackend(),
                accessGroup: String? = defaultAccessGroup) {
        self.backend = backend
        self.configuredAccessGroup = accessGroup
    }

    /// The last failure of deprecated compatibility calls. New clients must use throwing
    /// calls or `credentialStatus`, which preserves the distinction between missing/error.
    public var lastCompatibilityFailure: String? {
        errorLock.lock(); defer { errorLock.unlock() }
        return compatibilityFailure
    }

    private func remember(_ error: Error?) {
        errorLock.lock(); defer { errorLock.unlock() }
        compatibilityFailure = error.map(Self.safeDescription)
    }

    public static func safeDescription(_ error: Error) -> String {
        if let error = error as? KeychainError { return error.localizedDescription }
        if let error = error as? SharedSettingsError { return error.localizedDescription }
        return "The credential operation could not be completed."
    }

    internal func rawData(for reference: CredentialReference) throws -> Data? {
        try reference.validate()
        return try backend.get(key: reference.storageKey, accessGroup: configuredAccessGroup)
    }

    private func encoded(_ record: CredentialRecord) throws -> Data {
        try record.validate()
        return Self.envelopePrefix + (try JSONEncoder().encode(record))
    }

    public func record(for reference: CredentialReference) throws -> CredentialRecord? {
        guard let data = try rawData(for: reference) else { return nil }
        guard data.starts(with: Self.envelopePrefix) else {
            throw SharedSettingsError.legacyCredentialRequiresMigration
        }
        do {
            let record = try JSONDecoder().decode(CredentialRecord.self, from: data.dropFirst(Self.envelopePrefix.count))
            try record.validate()
            guard record.reference == reference else { throw SharedSettingsError.invalidCredential }
            return record
        } catch let error as SharedSettingsError { throw error }
        catch { throw SharedSettingsError.invalidCredential }
    }

    /// Writes and reads back the complete secure envelope before any metadata can be committed.
    public func save(_ record: CredentialRecord) throws {
        let data = try encoded(record)
        try backend.set(data: data, key: record.reference.storageKey, accessGroup: configuredAccessGroup)
        guard try rawData(for: record.reference) == data else { throw SharedSettingsError.verificationFailed }
    }

    @discardableResult
    internal func insertIfAbsent(_ record: CredentialRecord) throws -> Bool {
        let data = try encoded(record)
        let inserted = try backend.insertIfAbsent(data: data, key: record.reference.storageKey, accessGroup: configuredAccessGroup)
        if inserted, try rawData(for: record.reference) != data { throw SharedSettingsError.verificationFailed }
        return inserted
    }

    public func delete(_ reference: CredentialReference) throws {
        try reference.validate()
        try backend.delete(key: reference.storageKey, accessGroup: configuredAccessGroup)
    }

    public func containsCredential(for reference: CredentialReference) throws -> Bool {
        try reference.validate()
        return try backend.contains(key: reference.storageKey, accessGroup: configuredAccessGroup)
    }

    public func containsCredential(for providerID: ProviderIdentifier) throws -> Bool {
        try containsCredential(for: CredentialReference(providerID: providerID))
    }

    public func credentialStatus(for providerID: ProviderIdentifier) -> CredentialStatus {
        do { return try containsCredential(for: providerID) ? .configured : .missing }
        catch { return .unavailable(Self.safeDescription(error)) }
    }

    /// Enumerates Keychain account names so a crash after a secure write but before a
    /// metadata write cannot hide an account permanently. No secret values are requested.
    public func references(for providerID: ProviderIdentifier) throws -> [CredentialReference] {
        let keys = try backend.keys(accessGroup: configuredAccessGroup)
        var result: [CredentialReference] = []
        for key in keys {
            if key == providerID.rawValue {
                result.append(CredentialReference(providerID: providerID))
            } else if key.hasPrefix("account.v2."),
                      let data = Data(base64Encoded: String(key.dropFirst("account.v2.".count))),
                      let parts = try? JSONDecoder().decode([String].self, from: data), parts.count == 2,
                      parts[0] == providerID.rawValue {
                let reference = CredentialReference(providerID: providerID, accountID: parts[1])
                try reference.validate()
                result.append(reference)
            }
        }
        return result.sorted { $0.accountID < $1.accountID }
    }

    /// Use this API when attaching an API key to a request. A legacy raw item has no
    /// approved destination, so it must first be explicitly migrated/confirmed.
    public func credential(for reference: CredentialReference, destination: URL) throws -> String? {
        guard let record = try record(for: reference) else { return nil }
        guard record.kind == .apiKey else { throw SharedSettingsError.invalidCredential }
        try EndpointSecurity.requireSameOrigin(destination, approvedEndpoint: record.approvedEndpoint)
        if let expiresAt = record.expiresAt, expiresAt <= Date() { throw SharedSettingsError.expiredCredential }
        return record.secret
    }

    /// OAuth clients still own refresh/revocation and must use their actual client ID.
    /// Sharing a Keychain item does not make a token valid for an unrelated app/client.
    public func oauthRecord(for reference: CredentialReference, destination: URL,
                            clientIdentifier: String, requiredScopes: Set<String> = [],
                            now: Date = Date()) throws -> CredentialRecord? {
        guard let record = try record(for: reference) else { return nil }
        guard record.kind == .oauthTokens, record.clientIdentifier == clientIdentifier else {
            throw SharedSettingsError.invalidOAuthClient
        }
        try EndpointSecurity.requireSameOrigin(destination, approvedEndpoint: record.approvedEndpoint)
        guard requiredScopes.isSubset(of: Set(record.scopes)) else { throw SharedSettingsError.insufficientScope }
        if let expiresAt = record.expiresAt, expiresAt <= now { throw SharedSettingsError.expiredCredential }
        return record
    }

    // MARK: Compatibility for the original app and explicit migration adapters

    /// Explicit raw read for migration/reveal. New network callers must use destination-bound API.
    public func credential(for id: ProviderIdentifier) throws -> String? {
        let reference = CredentialReference(providerID: id)
        guard let data = try rawData(for: reference) else { return nil }
        if data.starts(with: Self.envelopePrefix) { return try record(for: reference)?.secret }
        guard let value = String(data: data, encoding: .utf8) else { throw KeychainError.invalidEncoding }
        return value
    }

    /// Legacy writes do not grant origin permission. Existing v2 primary records retain
    /// their endpoint/client context instead of being replaced by an unbound string.
    public func setCredential(_ secret: String, for id: ProviderIdentifier) throws {
        guard !secret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw SharedSettingsError.invalidCredential
        }
        let reference = CredentialReference(providerID: id)
        if let data = try rawData(for: reference), data.starts(with: Self.envelopePrefix),
           var existing = try record(for: reference) {
            guard existing.kind == .apiKey else { throw SharedSettingsError.invalidCredential }
            existing.secret = secret
            existing.updatedAt = Date()
            try save(existing)
        } else {
            try backend.set(data: Data(secret.utf8), key: reference.storageKey, accessGroup: configuredAccessGroup)
        }
    }

    public func deleteCredential(for id: ProviderIdentifier) throws {
        try delete(CredentialReference(providerID: id))
    }

    @available(*, deprecated, message: "Use containsCredential(for:) or credentialStatus(for:); Bool cannot describe storage failures.")
    public func hasCredential(for id: ProviderIdentifier) -> Bool {
        do { let value = try containsCredential(for: id); remember(nil); return value }
        catch { remember(error); return false }
    }

    public func maskedCredentialValue(for id: ProviderIdentifier) throws -> String? {
        try credential(for: id).map { SecretMasker.mask($0) }
    }

    @available(*, deprecated, message: "Use throwing maskedCredentialValue(for:) to handle Keychain failures.")
    public func maskedCredential(for id: ProviderIdentifier) -> String? {
        do { let value = try maskedCredentialValue(for: id); remember(nil); return value }
        catch { remember(error); return nil }
    }
}

public enum SharedCredentials {
    public static var store: SharedCredentialStore { .shared }
    public static func value(for id: ProviderIdentifier) throws -> String? { try store.credential(for: id) }
    public static func set(_ value: String, for id: ProviderIdentifier) throws { try store.setCredential(value, for: id) }
    public static func delete(_ id: ProviderIdentifier) throws { try store.deleteCredential(for: id) }
    public static func status(_ id: ProviderIdentifier) -> CredentialStatus { store.credentialStatus(for: id) }
    @available(*, deprecated, message: "Use status(_:) to distinguish missing credentials from unavailable storage.")
    public static func has(_ id: ProviderIdentifier) -> Bool { store.hasCredential(for: id) }
    @available(*, deprecated, message: "Use store.maskedCredentialValue(for:) and handle errors.")
    public static func masked(for id: ProviderIdentifier) -> String? { store.maskedCredential(for: id) }
}
