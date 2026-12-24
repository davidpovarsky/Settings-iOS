import Foundation

/// Only the owning app can read its private legacy storage. Values are passed directly
/// into this coordinator in memory; they must never be exported to shared preferences.
public struct LegacyCredentialEntry: Sendable {
    public let sourceID: String
    public let record: CredentialRecord
    public let displayName: String

    public init(sourceID: String, record: CredentialRecord, displayName: String) {
        self.sourceID = sourceID
        self.record = record
        self.displayName = displayName
    }
}

public protocol LegacyCredentialSource {
    var migrationIdentifier: String { get }
    func readEntries() throws -> [LegacyCredentialEntry]
    /// Re-read the owning app's source and remove only if it still matches this entry.
    /// Return false if the original changed; never delete a newer credential.
    func removeIfUnchanged(_ entry: LegacyCredentialEntry) throws -> Bool
}

/// Crash-resumable, read-back-verified migration. A completed marker is written only
/// after every requested copy and optional source cleanup succeeds. Unverified sources
/// remain; already copied destinations are reused on the next attempt.
public final class MigrationCoordinator: @unchecked Sendable {
    private let credentialStore: SharedCredentialStore
    private let preferencesStore: SharedPreferencesStore
    private let accounts: SharedAccountStore

    public init(credentialStore: SharedCredentialStore = .shared, preferencesStore: SharedPreferencesStore = .shared) {
        self.credentialStore = credentialStore
        self.preferencesStore = preferencesStore
        self.accounts = SharedAccountStore(credentials: credentialStore, preferences: preferencesStore)
    }

    public struct MigrationResult: Equatable, Sendable {
        public let migratedCount: Int
        public let skippedCount: Int
        public let wasAlreadyCompleted: Bool
        public let removedLegacyCount: Int
    }

    @discardableResult
    public func migrate(source: LegacyCredentialSource, removeLegacyAfterVerification: Bool = false) throws -> MigrationResult {
        let identifier = source.migrationIdentifier + (removeLegacyAfterVerification ? ".copy-and-remove" : ".copy")
        return try preferencesStore.withExclusiveAccess {
            try validateIdentifier(identifier)
            if try preferencesStore.migrationCompleted(identifier: identifier) {
                return MigrationResult(migratedCount: 0, skippedCount: 0, wasAlreadyCompleted: true, removedLegacyCount: 0)
            }
            let entries = try source.readEntries()
            try validateEntries(entries)
            var copied = 0
            var reused = 0
            var removed = 0
            for entry in entries {
                if try copyVerified(entry, overwriteExisting: false) { copied += 1 } else { reused += 1 }
                if removeLegacyAfterVerification {
                    guard let verified = try credentialStore.record(for: entry.record.reference),
                          equivalentCredential(verified, entry.record) else { throw SharedSettingsError.verificationFailed }
                    guard try source.removeIfUnchanged(entry) else { throw SharedSettingsError.migrationConflict }
                    removed += 1
                }
            }
            try preferencesStore.finishMigration(identifier: identifier)
            return MigrationResult(migratedCount: copied, skippedCount: reused, wasAlreadyCompleted: false, removedLegacyCount: removed)
        }
    }

    /// Compatibility adapter for an app-owned batch. The source is never deleted here.
    /// Explicit caller endpoints (or a standard provider's documented default) are bound
    /// into each secure record. Unknown/unbound endpoints require user confirmation.
    @discardableResult
    public func migrateLegacyEntries(
        migrationIdentifier: String,
        entries: [(providerId: ProviderIdentifier, secret: String, endpoint: URL?)],
        overwriteExisting: Bool = false
    ) throws -> MigrationResult {
        try preferencesStore.withExclusiveAccess {
            try validateIdentifier(migrationIdentifier)
            if try preferencesStore.migrationCompleted(identifier: migrationIdentifier) {
                return MigrationResult(migratedCount: 0, skippedCount: entries.count, wasAlreadyCompleted: true, removedLegacyCount: 0)
            }
            var candidates: [LegacyCredentialEntry] = []
            var skipped = 0
            for entry in entries {
                guard !entry.secret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { skipped += 1; continue }
                guard let endpoint = entry.endpoint ?? ProviderRegistry.shared.descriptor(for: entry.providerId)?.defaultBaseURL else {
                    throw SharedSettingsError.legacyCredentialRequiresMigration
                }
                let record = CredentialRecord(reference: CredentialReference(providerID: entry.providerId),
                                              secret: entry.secret, approvedEndpoint: endpoint)
                candidates.append(LegacyCredentialEntry(sourceID: entry.providerId.rawValue, record: record, displayName: "Primary"))
            }
            try validateEntries(candidates)
            var migrated = 0
            for candidate in candidates {
                if try copyVerified(candidate, overwriteExisting: overwriteExisting) { migrated += 1 } else { skipped += 1 }
            }
            try preferencesStore.finishMigration(identifier: migrationIdentifier)
            return MigrationResult(migratedCount: migrated, skippedCount: skipped, wasAlreadyCompleted: false, removedLegacyCount: 0)
        }
    }

    private func copyVerified(_ entry: LegacyCredentialEntry, overwriteExisting: Bool) throws -> Bool {
        let reference = entry.record.reference
        // Same reason as SharedAccountStore.save: a new account must not inherit leftovers.
        if try !credentialStore.containsCredential(for: reference) {
            try accounts.removeModelData(for: reference)
        }
        let created = try credentialStore.insertIfAbsent(entry.record)
        var actualRecord = entry.record
        var needsWrite = false
        if !created {
            do {
                guard let existing = try credentialStore.record(for: reference) else { throw SharedSettingsError.verificationFailed }
                if !equivalentCredential(existing, entry.record) && !overwriteExisting { throw SharedSettingsError.migrationConflict }
                if overwriteExisting && !equivalentCredential(existing, entry.record) { needsWrite = true }
                else { actualRecord = existing }
            } catch SharedSettingsError.legacyCredentialRequiresMigration {
                guard reference.accountID == "primary",
                      let legacyValue = try credentialStore.credential(for: reference.providerID),
                      legacyValue == entry.record.secret || overwriteExisting else { throw SharedSettingsError.migrationConflict }
                needsWrite = true
            }
        }
        // Also completes missing metadata after an interrupted successful Keychain insert.
        if needsWrite { try credentialStore.save(entry.record) }
        guard let verified = try credentialStore.record(for: reference), equivalentCredential(verified, entry.record) else {
            throw SharedSettingsError.verificationFailed
        }
        try accounts.saveVerifiedMetadata(for: actualRecord, displayName: entry.displayName)
        return created
    }

    private func equivalentCredential(_ a: CredentialRecord, _ b: CredentialRecord) -> Bool {
        a.reference == b.reference && a.kind == b.kind && a.secret == b.secret && a.refreshToken == b.refreshToken
            && Set(a.scopes) == Set(b.scopes) && a.clientIdentifier == b.clientIdentifier
            && a.approvedEndpoint == b.approvedEndpoint && a.expiresAt == b.expiresAt
    }

    private func validateIdentifier(_ identifier: String) throws {
        guard !identifier.isEmpty, identifier.count <= 200,
              !identifier.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else {
            throw SharedSettingsError.invalidIdentifier
        }
    }

    private func validateEntries(_ entries: [LegacyCredentialEntry]) throws {
        var references = Set<CredentialReference>()
        var sourceIDs = Set<String>()
        for entry in entries {
            try entry.record.validate()
            guard references.insert(entry.record.reference).inserted, sourceIDs.insert(entry.sourceID).inserted,
                  !entry.sourceID.isEmpty else { throw SharedSettingsError.migrationConflict }
        }
    }
}
