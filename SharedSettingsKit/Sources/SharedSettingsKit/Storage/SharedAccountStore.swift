import Foundation

/// Coordinates secure records and their nonsecret display metadata. The Keychain is the
/// authority for account existence; metadata cannot fabricate an available account.
public final class SharedAccountStore: @unchecked Sendable {
    public static let shared = SharedAccountStore()
    public let credentials: SharedCredentialStore
    public let preferences: SharedPreferencesStore

    public init(credentials: SharedCredentialStore = .shared, preferences: SharedPreferencesStore = .shared) {
        self.credentials = credentials
        self.preferences = preferences
    }

    private func metadataKey(_ reference: CredentialReference) -> String { "account.metadata.\(reference.id)" }
    private func defaultKey(_ provider: ProviderIdentifier) -> String { "account.default.\(provider.rawValue)" }

    public func accounts(for providerID: ProviderIdentifier) throws -> [CredentialAccount] {
        try preferences.requireAccessible()
        let references = try credentials.references(for: providerID)
        let selected = try preferences.readCodable(CredentialReference.self, key: defaultKey(providerID))
        let effective = references.contains(where: { $0 == selected }) ? selected : references.first
        return try references.map { reference in
            let hint = try preferences.readCodable(CredentialAccount.self, key: metadataKey(reference))
            let name = hint?.displayName ?? (reference.accountID == "primary" ? "Primary" : "Account")
            let result: CredentialAccount
            do {
                guard let record = try credentials.record(for: reference) else { throw SharedSettingsError.accountNotFound }
                // Only the display label comes from preferences. The reference, endpoint,
                // timestamp and binding state always come from the secure Keychain record.
                result = CredentialAccount(reference: reference, displayName: name,
                                           endpoint: record.approvedEndpoint, updatedAt: record.updatedAt,
                                           isDefault: reference == effective)
            } catch SharedSettingsError.legacyCredentialRequiresMigration {
                let endpointHint = preferences.customBaseURL(for: providerID)
                    ?? ProviderRegistry.shared.descriptor(for: providerID)?.defaultBaseURL
                    ?? URL(string: "https://unconfigured.invalid")!
                result = CredentialAccount(reference: reference, displayName: name,
                                           endpoint: endpointHint, updatedAt: .distantPast,
                                           isDefault: reference == effective, requiresEndpointConfirmation: true)
            }
            return result
        }.sorted {
            if $0.isDefault != $1.isDefault { return $0.isDefault }
            return $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending
        }
    }

    public func record(for reference: CredentialReference) throws -> CredentialRecord? {
        try credentials.record(for: reference)
    }

    public func save(_ record: CredentialRecord, displayName: String) throws {
        try record.validate()
        let name = try validatedName(displayName)
        try preferences.withExclusiveAccess {
            // A kit without shared models may have deleted this account and left its models.
            // Clear them before the key exists, so a new account never inherits them.
            if try !credentials.containsCredential(for: record.reference) {
                try removeModelData(for: record.reference)
            }
            try credentials.save(record)
            try saveVerifiedMetadata(for: record, displayName: name)
        }
    }

    internal func saveVerifiedMetadata(for record: CredentialRecord, displayName: String) throws {
        let name = try validatedName(displayName)
        let metadata = CredentialAccount(reference: record.reference, displayName: name,
                                         endpoint: record.approvedEndpoint, updatedAt: record.updatedAt)
        try preferences.writeCodable(metadata, key: metadataKey(record.reference))
        if try preferences.readCodable(CredentialReference.self, key: defaultKey(record.reference.providerID)) == nil {
            try preferences.writeCodable(record.reference, key: defaultKey(record.reference.providerID))
        }
    }

    /// Called only after a user confirms a legacy key's intended destination.
    /// A stale confirmation cannot replace an already-bound API key or OAuth record.
    public func confirmLegacyPrimary(for providerID: ProviderIdentifier, displayName: String,
                                      approvedEndpoint: URL) throws {
        try preferences.withExclusiveAccess {
            let reference = CredentialReference(providerID: providerID)
            do {
                guard try credentials.record(for: reference) == nil else {
                    throw SharedSettingsError.migrationConflict
                }
                throw SharedSettingsError.accountNotFound
            } catch SharedSettingsError.legacyCredentialRequiresMigration {
                // Only an unbound legacy item may enter this explicit migration path.
            }
            guard let value = try credentials.credential(for: providerID) else { throw SharedSettingsError.accountNotFound }
            let record = CredentialRecord(reference: reference, secret: value,
                                          approvedEndpoint: approvedEndpoint)
            // The raw key may have been replaced without this store, so its models are not trusted.
            try removeModelData(for: reference)
            try save(record, displayName: displayName)
        }
    }

    /// Local removal affects this shared item in every app entitled to its group. It is
    /// not remote revocation; the provider's API/dashboard must revoke the credential.
    public func delete(_ reference: CredentialReference) throws {
        try preferences.withExclusiveAccess {
            try credentials.delete(reference)
            try preferences.writeObject(nil, forKey: metadataKey(reference))
            if try preferences.readCodable(CredentialReference.self, key: defaultKey(reference.providerID)) == reference {
                try preferences.writeObject(nil, forKey: defaultKey(reference.providerID))
            }
            try removeModelData(for: reference)
        }
    }

    public func defaultAccount(for providerID: ProviderIdentifier) throws -> CredentialReference? {
        try accounts(for: providerID).first(where: \.isDefault)?.reference
    }

    /// The default a person chose, or nil. `isDefault` and `defaultAccount(for:)` fall back to
    /// the first account; an app that must not pick an account by itself reads this instead.
    public func chosenDefaultAccount(for providerID: ProviderIdentifier) throws -> CredentialReference? {
        try preferences.requireAccessible()
        guard let chosen = try preferences.readCodable(CredentialReference.self, key: defaultKey(providerID)),
              try credentials.containsCredential(for: chosen) else { return nil }
        return chosen
    }

    public func setDefaultAccount(_ reference: CredentialReference) throws {
        try preferences.withExclusiveAccess {
            guard try credentials.containsCredential(for: reference) else { throw SharedSettingsError.accountNotFound }
            try preferences.writeCodable(reference, key: defaultKey(reference.providerID))
        }
    }

    public func rename(_ reference: CredentialReference, displayName: String) throws {
        let name = try validatedName(displayName)
        try preferences.withExclusiveAccess {
            guard var account = try accounts(for: reference.providerID).first(where: { $0.reference == reference }) else {
                throw SharedSettingsError.accountNotFound
            }
            account.displayName = name
            try preferences.writeCodable(account, key: metadataKey(reference))
        }
    }

    private func validatedName(_ value: String) throws -> String {
        let name = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...100).contains(name.count), !name.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else {
            throw SharedSettingsError.invalidDisplayName
        }
        return name
    }
}
