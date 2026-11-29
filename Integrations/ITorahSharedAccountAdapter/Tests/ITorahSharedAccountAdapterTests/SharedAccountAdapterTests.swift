import Foundation
import XCTest
import SharedSettingsKit
@testable import ITorahSharedAccountAdapter

final class SharedAccountAdapterTests: XCTestCase {
    private let endpoint = URL(string: "https://api.example.test/v1")!
    private let otherEndpoint = URL(string: "https://other.example.test/v1")!
    private let work = CredentialReference(providerID: .openAI, accountID: "work")
    private var fixture: Fixture!

    override func setUpWithError() throws {
        fixture = try Fixture()
    }

    override func tearDownWithError() throws {
        fixture?.removePreferences()
        fixture = nil
    }

    func testExplicitSelectionResolvesExactAccountEndpointAndModelWithoutWrites() throws {
        try saveAPIKey("work-secret", reference: work)
        try saveAPIKey("other-secret", reference: CredentialReference(providerID: .openAI))
        let selection = try select(work)
        let writes = fixture.backend.mutations
        let result = try fixture.adapter.resolveAPIKey(selection, expectedProvider: .openAI)

        XCTAssertEqual(result.reference, work)
        XCTAssertEqual(result.endpoint, endpoint)
        XCTAssertEqual(result.modelID, "model-1")
        XCTAssertEqual(result.withAPIKey { $0 }, "work-secret")
        XCTAssertEqual(fixture.backend.mutations, writes)
    }

    func testMismatchedOriginNeverReleasesASelectedCredential() throws {
        try saveAPIKey("work-secret", reference: work)
        let selection = try select(work, endpoint: otherEndpoint)
        let writes = fixture.backend.mutations

        XCTAssertThrowsError(try fixture.adapter.resolveAPIKey(selection, expectedProvider: .openAI)) {
            XCTAssertEqual($0 as? SharedSettingsError, .unapprovedOrigin)
        }
        XCTAssertEqual(fixture.backend.mutations, writes)
    }

    func testDifferentPortIsADifferentOrigin() throws {
        try saveAPIKey("work-secret", reference: work)
        let selection = try select(work, endpoint: URL(string: "https://api.example.test:8443/v1")!)
        XCTAssertThrowsError(try fixture.adapter.resolveAPIKey(selection, expectedProvider: .openAI)) {
            XCTAssertEqual($0 as? SharedSettingsError, .unapprovedOrigin)
        }
    }

    func testHTTPSDefaultPortAndExplicitlySelectedPathKeepSameOrigin() throws {
        try saveAPIKey("work-secret", reference: work)
        let selectedEndpoint = URL(string: "https://API.EXAMPLE.TEST:443/selected-base")!
        let selection = try select(work, endpoint: selectedEndpoint)
        let result = try fixture.adapter.resolveAPIKey(selection, expectedProvider: .openAI)
        XCTAssertEqual(result.endpoint, selectedEndpoint)
        XCTAssertEqual(result.withAPIKey { $0 }, "work-secret")
    }

    func testMissingSelectedAccountDoesNotFallBackToExistingDefault() throws {
        let primary = CredentialReference(providerID: .openAI)
        try saveAPIKey("default-secret", reference: primary)
        try fixture.accounts.setDefaultAccount(primary)
        let selection = try select(work)
        let writes = fixture.backend.mutations

        XCTAssertThrowsError(try fixture.adapter.resolveAPIKey(selection, expectedProvider: .openAI)) {
            XCTAssertEqual($0 as? SharedAccountAdapterError, .accountNotFound)
        }
        XCTAssertEqual(try fixture.accounts.defaultAccount(for: .openAI), primary)
        XCTAssertEqual(fixture.backend.mutations, writes)
    }

    func testNoSelectionDoesNotReadOrChooseAnyAccount() throws {
        try saveAPIKey("default-secret", reference: CredentialReference(providerID: .openAI))
        let reads = fixture.backend.reads
        let writes = fixture.backend.mutations

        XCTAssertThrowsError(try fixture.adapter.resolveAPIKey(nil, expectedProvider: .openAI)) {
            XCTAssertEqual($0 as? SharedAccountAdapterError, .selectionRequired)
        }
        XCTAssertEqual(fixture.backend.reads, reads)
        XCTAssertEqual(fixture.backend.mutations, writes)
    }

    func testProviderMismatchIsRejectedBeforeKeychainRead() throws {
        try saveAPIKey("work-secret", reference: work)
        let selection = try select(work)
        let reads = fixture.backend.reads

        XCTAssertThrowsError(try fixture.adapter.resolveAPIKey(selection, expectedProvider: .anthropic)) {
            XCTAssertEqual($0 as? SharedAccountAdapterError, .providerMismatch)
        }
        XCTAssertEqual(fixture.backend.reads, reads)
    }

    func testLegacyKeyIsNotAutomaticallyConfirmedMigratedOrReplaced() throws {
        try fixture.credentials.setCredential("legacy-private-value", for: .openAI)
        let selection = try select(CredentialReference(providerID: .openAI))
        let writes = fixture.backend.mutations

        XCTAssertThrowsError(try fixture.adapter.resolveAPIKey(selection, expectedProvider: .openAI)) {
            XCTAssertEqual($0 as? SharedSettingsError, .legacyCredentialRequiresMigration)
        }
        XCTAssertEqual(fixture.backend.mutations, writes)
        XCTAssertEqual(try fixture.credentials.credential(for: .openAI), "legacy-private-value")
    }

    func testStorageFailureRemainsDistinctFromMissingAccount() throws {
        try saveAPIKey("work-secret", reference: work)
        fixture.backend.rejectReads = true
        let selection = try select(work)

        XCTAssertThrowsError(try fixture.adapter.resolveAPIKey(selection, expectedProvider: .openAI)) {
            XCTAssertEqual($0 as? Fixture.ReadFailure, .unavailable)
        }
    }

    func testAccountDeletionTakesEffectOnNextResolutionWithoutDefaultFallback() throws {
        try saveAPIKey("work-secret", reference: work)
        try saveAPIKey("default-secret", reference: CredentialReference(providerID: .openAI))
        let selection = try select(work)
        _ = try fixture.adapter.resolveAPIKey(selection, expectedProvider: .openAI)
        try fixture.accounts.delete(work)

        XCTAssertThrowsError(try fixture.adapter.resolveAPIKey(selection, expectedProvider: .openAI)) {
            XCTAssertEqual($0 as? SharedAccountAdapterError, .accountNotFound)
        }
    }

    func testChangedApprovedOriginInvalidatesPreviousSelection() throws {
        try saveAPIKey("work-secret", reference: work)
        let selection = try select(work)
        _ = try fixture.adapter.resolveAPIKey(selection, expectedProvider: .openAI)
        try fixture.accounts.save(CredentialRecord(reference: work, secret: "rotated-secret",
                                                   approvedEndpoint: otherEndpoint), displayName: "Work")

        XCTAssertThrowsError(try fixture.adapter.resolveAPIKey(selection, expectedProvider: .openAI)) {
            XCTAssertEqual($0 as? SharedSettingsError, .unapprovedOrigin)
        }
    }

    func testOAuthCannotBeUsedThroughAPIKeyPath() throws {
        try saveOAuth()
        XCTAssertThrowsError(try fixture.adapter.resolveAPIKey(select(work), expectedProvider: .openAI)) {
            XCTAssertEqual($0 as? SharedSettingsError, .invalidCredential)
        }
    }

    func testOAuthRequiresExactHostClientAndScopes() throws {
        try saveOAuth()
        let selection = try select(work)
        XCTAssertThrowsError(try fixture.adapter.resolveOAuth(selection, expectedProvider: .openAI,
                                                              clientIdentifier: "other-client",
                                                              requiredScopes: ["model.read"])) {
            XCTAssertEqual($0 as? SharedSettingsError, .invalidOAuthClient)
        }
        XCTAssertThrowsError(try fixture.adapter.resolveOAuth(selection, expectedProvider: .openAI,
                                                              clientIdentifier: "host-client",
                                                              requiredScopes: ["admin"])) {
            XCTAssertEqual($0 as? SharedSettingsError, .insufficientScope)
        }
        XCTAssertThrowsError(try fixture.adapter.resolveOAuth(select(work, endpoint: otherEndpoint),
                                                              expectedProvider: .openAI,
                                                              clientIdentifier: "host-client",
                                                              requiredScopes: ["model.read"])) {
            XCTAssertEqual($0 as? SharedSettingsError, .unapprovedOrigin)
        }
    }

    func testExplicitOAuthResolutionRetainsClientScopeAndTokensWithoutWrites() throws {
        try saveOAuth()
        let writes = fixture.backend.mutations
        let result = try fixture.adapter.resolveOAuth(select(work), expectedProvider: .openAI,
                                                       clientIdentifier: "host-client",
                                                       requiredScopes: ["model.read"])
        XCTAssertEqual(result.clientIdentifier, "host-client")
        XCTAssertEqual(result.scopes, ["model.read", "model.write"])
        result.withTokens { access, refresh in
            XCTAssertEqual(access, "access-fixture")
            XCTAssertEqual(refresh, "refresh-fixture")
        }
        XCTAssertEqual(fixture.backend.mutations, writes)
    }

    func testExpiredOAuthDoesNotRefreshOrFallBack() throws {
        let expiry = Date(timeIntervalSince1970: 1_000)
        try saveOAuth(expiresAt: expiry)
        let writes = fixture.backend.mutations
        XCTAssertThrowsError(try fixture.adapter.resolveOAuth(select(work), expectedProvider: .openAI,
                                                              clientIdentifier: "host-client",
                                                              requiredScopes: ["model.read"], now: expiry)) {
            XCTAssertEqual($0 as? SharedSettingsError, .expiredCredential)
        }
        XCTAssertEqual(fixture.backend.mutations, writes)
    }

    func testExpiredAPIKeyDoesNotFallBackToAnotherAccount() throws {
        try fixture.accounts.save(CredentialRecord(reference: work, secret: "expired-fixture",
                                                   approvedEndpoint: endpoint,
                                                   expiresAt: Date(timeIntervalSince1970: 1)), displayName: "Work")
        try saveAPIKey("default-secret", reference: CredentialReference(providerID: .openAI))
        XCTAssertThrowsError(try fixture.adapter.resolveAPIKey(select(work), expectedProvider: .openAI)) {
            XCTAssertEqual($0 as? SharedSettingsError, .expiredCredential)
        }
    }

    func testOAuthAccessAndRefreshTokensAreBothRedactedFromDebugOutput() throws {
        try saveOAuth()
        let result = try fixture.adapter.resolveOAuth(select(work), expectedProvider: .openAI,
                                                       clientIdentifier: "host-client", requiredScopes: ["model.read"])
        var debug = ""
        dump(result, to: &debug)
        for value in [debug, String(reflecting: result), result.description] {
            XCTAssertFalse(value.contains("access-fixture"))
            XCTAssertFalse(value.contains("refresh-fixture"))
            XCTAssertTrue(value.contains("REDACTED"))
        }
    }

    func testSelectionsRejectInsecureEndpointsAndInvalidModelsIncludingDecodedValues() throws {
        for value in ["http://api.example.test/v1", "https://user@api.example.test/v1",
                      "https://api.example.test/v1?secret=fixture", "https://api.example.test/v1#fragment"] {
            XCTAssertThrowsError(try select(work, endpoint: URL(string: value)!))
        }
        for model in ["", "  ", "model\nother", String(repeating: "x", count: 129)] {
            XCTAssertThrowsError(try SharedAccountSelection(reference: work, approvedEndpoint: endpoint, modelID: model)) {
                XCTAssertEqual($0 as? SharedAccountAdapterError, .invalidModel)
            }
        }
        let data = try JSONSerialization.data(withJSONObject: [
            "reference": ["providerID": ["rawValue": ProviderIdentifier.openAI.rawValue], "accountID": "work"],
            "approvedEndpoint": "http://api.example.test/v1", "modelID": "model-1"
        ])
        XCTAssertThrowsError(try JSONDecoder().decode(SharedAccountSelection.self, from: data))
    }

    func testOnlyNonsecretSelectionIsCodableAndConnectionDebugOutputIsRedacted() throws {
        try saveAPIKey("unique-secret-do-not-log", reference: work)
        let selection = try select(work)
        let encoded = try JSONEncoder().encode(selection)
        XCTAssertEqual(try JSONDecoder().decode(SharedAccountSelection.self, from: encoded), selection)
        XCTAssertFalse(String(decoding: encoded, as: UTF8.self).contains("unique-secret-do-not-log"))
        let result = try fixture.adapter.resolveAPIKey(selection, expectedProvider: .openAI)
        var debug = ""
        dump(result, to: &debug)
        XCTAssertFalse(debug.contains("unique-secret-do-not-log"))
        XCTAssertFalse(String(reflecting: result).contains("unique-secret-do-not-log"))
        XCTAssertTrue(debug.contains("REDACTED"))
    }

    private func select(_ reference: CredentialReference, endpoint: URL? = nil) throws -> SharedAccountSelection {
        try SharedAccountSelection(reference: reference, approvedEndpoint: endpoint ?? self.endpoint, modelID: "model-1")
    }

    private func saveAPIKey(_ value: String, reference: CredentialReference) throws {
        try fixture.accounts.save(CredentialRecord(reference: reference, secret: value,
                                                   approvedEndpoint: endpoint), displayName: reference.accountID)
    }

    private func saveOAuth(expiresAt: Date? = nil) throws {
        try fixture.accounts.save(CredentialRecord(reference: work, secret: "access-fixture", kind: .oauthTokens,
                                                   refreshToken: "refresh-fixture", scopes: ["model.read", "model.write"],
                                                   clientIdentifier: "host-client", approvedEndpoint: endpoint,
                                                   expiresAt: expiresAt), displayName: "Work OAuth")
    }
}

private final class Fixture {
    enum ReadFailure: Error, Equatable { case unavailable }

    let suiteName: String
    let backend = ObservedBackend()
    let credentials: SharedCredentialStore
    let accounts: SharedAccountStore
    let adapter: ITorahSharedAccountAdapter

    init() throws {
        suiteName = "ITorahSharedAccountAdapterTests.\(UUID().uuidString)"
        let preferences = SharedPreferencesStore(userDefaults: try XCTUnwrap(UserDefaults(suiteName: suiteName)))
        credentials = SharedCredentialStore(backend: backend, accessGroup: "unit-tests")
        accounts = SharedAccountStore(credentials: credentials, preferences: preferences)
        adapter = ITorahSharedAccountAdapter(accounts: accounts)
    }

    func removePreferences() {
        UserDefaults.standard.removePersistentDomain(forName: suiteName)
    }

    /// Observes actual SDK calls; it does not substitute a fake account resolver.
    final class ObservedBackend: CredentialStorageBackend, @unchecked Sendable {
        private let memory = InMemoryCredentialBackend()
        private let lock = NSLock()
        private var readCount = 0
        private var mutationCount = 0
        private var rejection = false

        var reads: Int { lock.lock(); defer { lock.unlock() }; return readCount }
        var mutations: Int { lock.lock(); defer { lock.unlock() }; return mutationCount }
        var rejectReads: Bool {
            get { lock.lock(); defer { lock.unlock() }; return rejection }
            set { lock.lock(); defer { lock.unlock() }; rejection = newValue }
        }

        func get(key: String, accessGroup: String?) throws -> Data? {
            lock.lock()
            readCount += 1
            let rejected = rejection
            lock.unlock()
            if rejected { throw ReadFailure.unavailable }
            return try memory.get(key: key, accessGroup: accessGroup)
        }

        func set(data: Data, key: String, accessGroup: String?) throws {
            countMutation()
            try memory.set(data: data, key: key, accessGroup: accessGroup)
        }

        func insertIfAbsent(data: Data, key: String, accessGroup: String?) throws -> Bool {
            countMutation()
            return try memory.insertIfAbsent(data: data, key: key, accessGroup: accessGroup)
        }

        func delete(key: String, accessGroup: String?) throws {
            countMutation()
            try memory.delete(key: key, accessGroup: accessGroup)
        }

        func contains(key: String, accessGroup: String?) throws -> Bool {
            try memory.contains(key: key, accessGroup: accessGroup)
        }

        func keys(accessGroup: String?) throws -> [String] {
            try memory.keys(accessGroup: accessGroup)
        }

        private func countMutation() {
            lock.lock(); defer { lock.unlock() }
            mutationCount += 1
        }
    }
}
