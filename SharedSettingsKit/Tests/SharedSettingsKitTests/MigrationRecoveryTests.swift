import Foundation
import XCTest
@testable import SharedSettingsKit

private final class FaultBackend: CredentialStorageBackend, @unchecked Sendable {
    let memory = InMemoryCredentialBackend()
    var denied = false
    var droppedWrites = false
    var failingKey: String?
    var failRead = false

    func get(key: String, accessGroup: String?) throws -> Data? {
        if denied { throw KeychainError.unhandledStatus(-34018) }
        if failRead { throw KeychainError.unhandledStatus(-25308) }
        return try memory.get(key: key, accessGroup: accessGroup)
    }
    func set(data: Data, key: String, accessGroup: String?) throws {
        if denied || key == failingKey { throw KeychainError.unhandledStatus(-34018) }
        if !droppedWrites { try memory.set(data: data, key: key, accessGroup: accessGroup) }
    }
    func insertIfAbsent(data: Data, key: String, accessGroup: String?) throws -> Bool {
        if denied || key == failingKey { throw KeychainError.unhandledStatus(-34018) }
        if droppedWrites { return true }
        return try memory.insertIfAbsent(data: data, key: key, accessGroup: accessGroup)
    }
    func delete(key: String, accessGroup: String?) throws {
        if denied { throw KeychainError.unhandledStatus(-34018) }
        try memory.delete(key: key, accessGroup: accessGroup)
    }
    func contains(key: String, accessGroup: String?) throws -> Bool {
        if denied { throw KeychainError.unhandledStatus(-34018) }
        return try memory.contains(key: key, accessGroup: accessGroup)
    }
    func keys(accessGroup: String?) throws -> [String] {
        if denied { throw KeychainError.unhandledStatus(-34018) }
        return try memory.keys(accessGroup: accessGroup)
    }
}

private final class LegacySource: LegacyCredentialSource {
    let migrationIdentifier = "host-private-storage.v2"
    var entries: [LegacyCredentialEntry]
    var refuseCleanup = false
    var removed: [String] = []
    init(_ entries: [LegacyCredentialEntry]) { self.entries = entries }
    func readEntries() throws -> [LegacyCredentialEntry] { entries }
    func removeIfUnchanged(_ entry: LegacyCredentialEntry) throws -> Bool {
        guard !refuseCleanup, let index = entries.firstIndex(where: {
            $0.sourceID == entry.sourceID && $0.record == entry.record
        }) else { return false }
        removed.append(entry.sourceID)
        entries.remove(at: index)
        return true
    }
}

final class MigrationRecoveryTests: XCTestCase {
    private var backend: FaultBackend!
    private var credentials: SharedCredentialStore!
    private var preferences: SharedPreferencesStore!
    private var accounts: SharedAccountStore!
    private var suite: String!

    override func setUp() {
        super.setUp()
        suite = "iTorah.migration.tests." + UUID().uuidString
        backend = FaultBackend()
        credentials = SharedCredentialStore(backend: backend, accessGroup: "test.shared")
        preferences = SharedPreferencesStore(userDefaults: UserDefaults(suiteName: suite)!)
        accounts = SharedAccountStore(credentials: credentials, preferences: preferences)
    }
    override func tearDown() {
        UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        super.tearDown()
    }
    private func entry(_ provider: ProviderIdentifier, secret: String = "fixture") -> LegacyCredentialEntry {
        LegacyCredentialEntry(sourceID: provider.rawValue,
            record: CredentialRecord(reference: CredentialReference(providerID: provider),
                secret: secret, approvedEndpoint: URL(string: "https://api.example.test")!),
            displayName: "Primary")
    }

    func testEntitlementAndLockedErrorsDoNotBecomeMissingCredentials() throws {
        backend.denied = true
        XCTAssertThrowsError(try credentials.containsCredential(for: .openAI))
        guard case .unavailable = credentials.credentialStatus(for: .openAI) else {
            return XCTFail("Access denied must not be reported as missing")
        }
        XCTAssertThrowsError(try accounts.accounts(for: .openAI))
        let report = DiagnosticsService(credentialStore: credentials, preferencesStore: preferences,
            registry: ProviderRegistry(preferences: preferences)).generateReport()
        XCTAssertNotNil(report.providerErrors[ProviderIdentifier.openAI.rawValue])
        XCTAssertTrue(report.formattedText().contains("UNAVAILABLE"))
    }

    func testFailedSecureWriteCannotCommitConfiguredMetadata() throws {
        backend.droppedWrites = true
        let source = entry(.openAI)
        XCTAssertThrowsError(try accounts.save(source.record, displayName: source.displayName))
        XCTAssertTrue(try preferences.allKeys(withPrefix: "account.metadata.").isEmpty)
        XCTAssertFalse(preferences.isConfigured(for: .openAI))
    }

    func testMigrationResumesAfterPartialFailureWithoutDeletingSources() throws {
        let source = LegacySource([entry(.openAI), entry(.gemini)])
        let coordinator = MigrationCoordinator(credentialStore: credentials, preferencesStore: preferences)
        backend.failingKey = ProviderIdentifier.gemini.rawValue
        XCTAssertThrowsError(try coordinator.migrate(source: source))
        XCTAssertNotNil(try credentials.record(for: CredentialReference(providerID: .openAI)))
        XCTAssertEqual(source.entries.count, 2)
        XCTAssertFalse(preferences.isMigrationCompleted(identifier: source.migrationIdentifier + ".copy"))
        backend.failingKey = nil
        let result = try coordinator.migrate(source: source)
        XCTAssertEqual(result.migratedCount, 1)
        XCTAssertEqual(result.skippedCount, 1)
        XCTAssertEqual(source.entries.count, 2)
        XCTAssertTrue(try coordinator.migrate(source: source).wasAlreadyCompleted)
    }

    func testMigrationDoesNotOverwriteDifferentSharedCredential() throws {
        let original = entry(.openAI, secret: "newer-shared-value")
        try accounts.save(original.record, displayName: "Current")
        let source = LegacySource([entry(.openAI, secret: "older-local-value")])
        let coordinator = MigrationCoordinator(credentialStore: credentials, preferencesStore: preferences)
        XCTAssertThrowsError(try coordinator.migrate(source: source, removeLegacyAfterVerification: true)) {
            XCTAssertEqual($0 as? SharedSettingsError, .migrationConflict)
        }
        XCTAssertEqual(try credentials.record(for: original.record.reference)?.secret, "newer-shared-value")
        XCTAssertEqual(source.entries.count, 1)
        XCTAssertTrue(source.removed.isEmpty)
    }

    func testCleanupRequiresDestinationReadbackAndUnchangedOriginal() throws {
        let source = LegacySource([entry(.openAI)])
        source.refuseCleanup = true
        let coordinator = MigrationCoordinator(credentialStore: credentials, preferencesStore: preferences)
        XCTAssertThrowsError(try coordinator.migrate(source: source, removeLegacyAfterVerification: true))
        XCTAssertEqual(source.entries.count, 1)
        XCTAssertFalse(preferences.isMigrationCompleted(identifier: source.migrationIdentifier + ".copy-and-remove"))
        source.refuseCleanup = false
        let result = try coordinator.migrate(source: source, removeLegacyAfterVerification: true)
        XCTAssertEqual(result.removedLegacyCount, 1)
        XCTAssertTrue(source.entries.isEmpty)
        XCTAssertNotNil(try credentials.record(for: CredentialReference(providerID: .openAI)))
    }

    func testMigrationReadbackFailurePreservesSourceAndCompletionState() throws {
        backend.droppedWrites = true
        let source = LegacySource([entry(.openAI)])
        let coordinator = MigrationCoordinator(credentialStore: credentials, preferencesStore: preferences)
        XCTAssertThrowsError(try coordinator.migrate(source: source, removeLegacyAfterVerification: true))
        XCTAssertEqual(source.entries.count, 1)
        XCTAssertTrue(source.removed.isEmpty)
        XCTAssertFalse(preferences.isMigrationCompleted(identifier: source.migrationIdentifier + ".copy-and-remove"))
    }

    func testMigrationRejectsDuplicateAccountReferencesBeforeWriting() throws {
        let source = LegacySource([entry(.openAI), entry(.openAI, secret: "different")])
        let coordinator = MigrationCoordinator(credentialStore: credentials, preferencesStore: preferences)
        XCTAssertThrowsError(try coordinator.migrate(source: source))
        XCTAssertTrue(try backend.memory.keys(accessGroup: "test.shared").isEmpty)
    }

    func testFailedConnectionDoesNotPublishGreenAppReceipt() throws {
        backend.denied = true
        let client = SharedAppClient(app: .hanlin, credentials: credentials, preferences: preferences)
        XCTAssertThrowsError(try client.connect(version: "test", actualBundleIdentifier: AppDescriptor.hanlin.bundleIdentifier))
        XCTAssertTrue(try preferences.observedRegisteredApps().isEmpty)
    }

    func testDamagedEnvelopeIsNotTreatedAsUsableRawSecret() throws {
        try backend.memory.set(data: Data("iTorahCredential.v2\ninvalid-json".utf8),
                               key: ProviderIdentifier.openAI.rawValue, accessGroup: "test.shared")
        XCTAssertThrowsError(try credentials.credential(for: .openAI))
        XCTAssertThrowsError(try credentials.record(for: CredentialReference(providerID: .openAI)))
    }

    func testAtomicCreateNeverClobbersExistingData() throws {
        let first = entry(.openAI, secret: "first").record
        let second = entry(.openAI, secret: "second").record
        XCTAssertTrue(try credentials.insertIfAbsent(first))
        XCTAssertFalse(try credentials.insertIfAbsent(second))
        XCTAssertEqual(try credentials.record(for: first.reference)?.secret, "first")
    }
}
