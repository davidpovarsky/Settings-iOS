import Foundation
import XCTest
@testable import SharedSettingsKit

final class SharedAccountSecurityTests: XCTestCase {
    private var backend: InMemoryCredentialBackend!
    private var credentials: SharedCredentialStore!
    private var preferences: SharedPreferencesStore!
    private var accounts: SharedAccountStore!
    private var defaults: UserDefaults!
    private var suite: String!

    override func setUp() {
        super.setUp()
        suite = "iTorah.security.tests." + UUID().uuidString
        defaults = UserDefaults(suiteName: suite)!
        backend = InMemoryCredentialBackend()
        credentials = SharedCredentialStore(backend: backend, accessGroup: "TEST.shared")
        preferences = SharedPreferencesStore(userDefaults: defaults)
        accounts = SharedAccountStore(credentials: credentials, preferences: preferences)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func record(_ id: String = "primary", secret: String = "test-secret-only",
                        endpoint: String = "https://api.example.test/v1") -> CredentialRecord {
        CredentialRecord(reference: CredentialReference(providerID: .openAI, accountID: id),
                         secret: secret, approvedEndpoint: URL(string: endpoint)!)
    }

    func testMultipleAccountsStaySeparateAndSelectionPersists() throws {
        let first = record("personal", secret: "personal-test")
        let second = record("work", secret: "work-test")
        try accounts.save(first, displayName: "Personal")
        try accounts.save(second, displayName: "Work")
        try accounts.setDefaultAccount(second.reference)
        let relaunched = SharedAccountStore(credentials: credentials, preferences: SharedPreferencesStore(userDefaults: defaults))
        XCTAssertEqual(try relaunched.accounts(for: .openAI).count, 2)
        XCTAssertEqual(try relaunched.defaultAccount(for: .openAI), second.reference)
        XCTAssertEqual(try credentials.credential(for: first.reference, destination: URL(string: "https://api.example.test/models")!), "personal-test")
        try relaunched.rename(second.reference, displayName: "Office")
        XCTAssertEqual(try relaunched.accounts(for: .openAI).first?.displayName, "Office")
        try relaunched.delete(first.reference)
        XCTAssertNil(try credentials.record(for: first.reference))
        XCTAssertNotNil(try credentials.record(for: second.reference))
    }

    func testMetadataNeverContainsRawOrRefreshTokens() throws {
        let oauth = CredentialRecord(reference: CredentialReference(providerID: .gemini, accountID: "oauth"),
                                     secret: "secret-access-token-fixture", kind: .oauthTokens,
                                     refreshToken: "secret-refresh-token-fixture", scopes: ["read"],
                                     clientIdentifier: "expected-client",
                                     approvedEndpoint: URL(string: "https://accounts.example.test")!)
        try accounts.save(oauth, displayName: "Signed-in account")
        let values = defaults.dictionaryRepresentation()
        let raw = String(describing: values)
        XCTAssertFalse(raw.contains(oauth.secret))
        XCTAssertFalse(raw.contains(oauth.refreshToken!))
        for value in values.values {
            if let string = value as? String, let data = Data(base64Encoded: string) {
                let decoded = String(data: data, encoding: .utf8) ?? ""
                XCTAssertFalse(decoded.contains(oauth.secret))
                XCTAssertFalse(decoded.contains(oauth.refreshToken!))
            }
        }
        XCTAssertFalse(String(describing: oauth).contains(oauth.secret))
        XCTAssertFalse(String(reflecting: oauth).contains(oauth.refreshToken!))
    }

    func testOriginChangeRequiresSavingAnExplicitlyApprovedRecord() throws {
        let saved = record()
        try accounts.save(saved, displayName: "Primary")
        try preferences.setCustomBaseURLValidated(URL(string: "https://different.example.test/v1"), for: .openAI)
        XCTAssertThrowsError(try credentials.credential(for: saved.reference, destination: URL(string: "https://different.example.test/models")!)) {
            XCTAssertEqual($0 as? SharedSettingsError, .unapprovedOrigin)
        }
        XCTAssertEqual(try credentials.credential(for: saved.reference, destination: URL(string: "https://api.example.test/v2/models")!), saved.secret)
    }

    func testEndpointRejectsInsecureCredentialURLsAndAmbiguousInputs() throws {
        let invalid = ["http://localhost:11434/v1", "https://name:password@example.test/v1",
                       "https://example.test?key=secret", "https://example.test/#fragment",
                       "file:///tmp/key", "https://example.test.:443/v1"]
        for string in invalid {
            XCTAssertThrowsError(try EndpointSecurity.validate(URL(string: string)!), string)
        }
        XCTAssertEqual(try EndpointSecurity.origin(for: URL(string: "https://EXAMPLE.test/v1")!),
                       try EndpointSecurity.origin(for: URL(string: "https://example.test:443/v2")!))
        XCTAssertThrowsError(try EndpointSecurity.requireSameOrigin(URL(string: "https://example.test:8443")!,
                                                                   approvedEndpoint: URL(string: "https://example.test")!))
        XCTAssertThrowsError(try EndpointSecurity.requireSameOrigin(URL(string: "https://sub.example.test")!,
                                                                   approvedEndpoint: URL(string: "https://example.test")!))
    }

    func testLegacyRawCredentialCannotBeUsedForNetworkUntilConfirmed() throws {
        try credentials.setCredential("legacy-fixture", for: .openAI)
        let primary = CredentialReference(providerID: .openAI)
        XCTAssertEqual(try credentials.credential(for: .openAI), "legacy-fixture")
        XCTAssertTrue(try accounts.accounts(for: .openAI).first!.requiresEndpointConfirmation)
        XCTAssertThrowsError(try credentials.credential(for: primary, destination: URL(string: "https://api.openai.com/v1/models")!)) {
            XCTAssertEqual($0 as? SharedSettingsError, .legacyCredentialRequiresMigration)
        }
        try accounts.confirmLegacyPrimary(for: .openAI, displayName: "Primary",
                                          approvedEndpoint: URL(string: "https://api.openai.com/v1")!)
        XCTAssertEqual(try credentials.credential(for: primary, destination: URL(string: "https://api.openai.com/v1/models")!), "legacy-fixture")
    }

    func testLegacySetterPreservesBoundEnvelope() throws {
        let first = record()
        try accounts.save(first, displayName: "Primary")
        try credentials.setCredential("replacement-fixture", for: .openAI)
        let retained = try XCTUnwrap(credentials.record(for: first.reference))
        XCTAssertEqual(retained.approvedEndpoint, first.approvedEndpoint)
        XCTAssertEqual(retained.secret, "replacement-fixture")
        XCTAssertThrowsError(try credentials.credential(for: first.reference, destination: URL(string: "https://other.example.test")!))
    }

    func testKeychainExistenceIsAuthoritativeOverMetadataFlag() throws {
        preferences.setIsConfigured(true, for: .openAI)
        XCTAssertEqual(credentials.credentialStatus(for: .openAI), .missing)
        XCTAssertTrue(try accounts.accounts(for: .openAI).isEmpty)
        let report = DiagnosticsService(credentialStore: credentials, preferencesStore: preferences,
                                        registry: ProviderRegistry(preferences: preferences)).generateReport()
        XCTAssertEqual(report.configuredProviders[ProviderIdentifier.openAI.rawValue], false)
    }

    func testMissingMetadataAfterInterruptedSaveIsRecoverable() throws {
        let orphan = record("orphan")
        try credentials.save(orphan)
        let recovered = try accounts.accounts(for: .openAI)
        XCTAssertEqual(recovered.count, 1)
        XCTAssertEqual(recovered[0].reference, orphan.reference)
        XCTAssertEqual(recovered[0].endpoint, orphan.approvedEndpoint)
    }

    func testMetadataCannotChangeCredentialIdentityOrApprovedEndpoint() throws {
        let saved = record()
        try accounts.save(saved, displayName: "Primary")
        let forged = CredentialAccount(reference: CredentialReference(providerID: .gemini, accountID: "other"),
            displayName: "Label", endpoint: URL(string: "https://unapproved.example.test")!,
            updatedAt: .distantFuture, requiresEndpointConfirmation: true)
        try preferences.writeCodable(forged, key: "account.metadata.\(saved.reference.id)")
        let actual = try XCTUnwrap(accounts.accounts(for: .openAI).first)
        XCTAssertEqual(actual.reference, saved.reference)
        XCTAssertEqual(actual.endpoint, saved.approvedEndpoint)
        XCTAssertEqual(actual.updatedAt, saved.updatedAt)
        XCTAssertFalse(actual.requiresEndpointConfirmation)
    }

    func testMissingKeychainItemIsNeverAdvertisedByStaleMetadata() throws {
        let saved = record()
        try accounts.save(saved, displayName: "Primary")
        try credentials.delete(saved.reference)
        XCTAssertTrue(try accounts.accounts(for: .openAI).isEmpty)
        XCTAssertNil(try accounts.defaultAccount(for: .openAI))
    }

    func testOAuthClientScopeAndExpiryAreEnforced() throws {
        let reference = CredentialReference(providerID: .gemini, accountID: "login")
        let record = CredentialRecord(reference: reference, secret: "access-fixture", kind: .oauthTokens,
                                      refreshToken: "refresh-fixture", scopes: ["read"],
                                      clientIdentifier: "client-a", approvedEndpoint: URL(string: "https://oauth.example.test")!,
                                      expiresAt: Date(timeIntervalSince1970: 2000))
        try accounts.save(record, displayName: "Account")
        let endpoint = URL(string: "https://oauth.example.test/resource")!
        XCTAssertNotNil(try credentials.oauthRecord(for: reference, destination: endpoint,
                                                    clientIdentifier: "client-a", requiredScopes: ["read"],
                                                    now: Date(timeIntervalSince1970: 1000)))
        XCTAssertThrowsError(try credentials.oauthRecord(for: reference, destination: endpoint, clientIdentifier: "client-b"))
        XCTAssertThrowsError(try credentials.oauthRecord(for: reference, destination: endpoint,
                                                         clientIdentifier: "client-a", requiredScopes: ["write"],
                                                         now: Date(timeIntervalSince1970: 1000)))
        XCTAssertThrowsError(try credentials.oauthRecord(for: reference, destination: endpoint,
                                                         clientIdentifier: "client-a", now: Date(timeIntervalSince1970: 3000)))
        XCTAssertThrowsError(try credentials.credential(for: reference, destination: endpoint))
    }

    func testCustomProvidersSurviveRestartAndDoNotCollideByDisplayName() throws {
        let registry = ProviderRegistry(preferences: preferences)
        let a = ProviderIdentifier.customAI()
        let b = ProviderIdentifier.customAI()
        XCTAssertNotEqual(a, b)
        for id in [a, b] {
            try registry.registerCustom(ProviderDescriptor(id: id, category: .ai, displayName: "My endpoint",
                description: "Test", symbolName: "server.rack", defaultBaseURL: URL(string: "https://models.example.test/v1")))
        }
        let relaunched = ProviderRegistry(preferences: SharedPreferencesStore(userDefaults: defaults))
        XCTAssertNotNil(relaunched.descriptor(for: a))
        XCTAssertNotNil(relaunched.descriptor(for: b))
        try relaunched.removeCustom(a)
        XCTAssertNil(registry.descriptor(for: a))
        XCTAssertNotNil(registry.descriptor(for: b))
    }

    func testInjectedDefaultsAreNotProofOfAppGroupEntitlement() {
        XCTAssertEqual(preferences.appGroupStatus, .injected)
        XCTAssertFalse(preferences.isAppGroupAccessible)
    }

    func testPersistedCustomDescriptorCannotReplaceStandardProvider() throws {
        let malicious = ProviderDescriptor(id: .openAI, category: .ai, displayName: "Wrong provider",
            description: "Fixture", symbolName: "cpu", defaultBaseURL: URL(string: "https://other.example.test"))
        try preferences.writeCodable(malicious, key: "customProvider.ai.custom.forged")
        let registry = ProviderRegistry(preferences: preferences)
        XCTAssertEqual(registry.descriptor(for: .openAI)?.defaultBaseURL, URL(string: "https://api.openai.com/v1"))
        XCTAssertNotNil(registry.lastPersistenceFailure)
    }

    func testClearAllPreservesUnrelatedHostPreferences() {
        defaults.set("keep", forKey: "otherApp.unrelated")
        preferences.defaultAIModel = "test-model"
        preferences.clearAll()
        XCTAssertEqual(defaults.string(forKey: "otherApp.unrelated"), "keep")
        XCTAssertEqual(preferences.defaultAIModel, "")
    }

    func testIdentifierEncodingPreventsConcatenationCollisions() throws {
        let a = CredentialReference(providerID: ProviderIdentifier(rawValue: "a.b"), accountID: "c")
        let b = CredentialReference(providerID: ProviderIdentifier(rawValue: "a"), accountID: "b.c")
        XCTAssertNotEqual(a.id, b.id)
        XCTAssertNotEqual(a.storageKey, b.storageKey)
        let invalid = CredentialReference(providerID: .openAI, accountID: "")
        XCTAssertThrowsError(try credentials.containsCredential(for: invalid))
    }

    func testActualConnectionProbeRegistersOnlyAfterKeychainAccess() throws {
        let client = SharedAppClient(app: .hanlin, credentials: credentials, preferences: preferences)
        let receipt = try client.connect(version: "test-1", actualBundleIdentifier: AppDescriptor.hanlin.bundleIdentifier)
        XCTAssertNotNil(receipt.keychainVerifiedAt)
        XCTAssertEqual(try preferences.observedRegisteredApps().count, 1)
        XCTAssertTrue(try backend.keys(accessGroup: "TEST.shared").isEmpty, "Temporary probe must be removed")
        XCTAssertThrowsError(try client.connect(version: "test-1", actualBundleIdentifier: "other.app"))
    }

    func testAccountMetadataCannotSelectAnAbsentCredential() throws {
        XCTAssertThrowsError(try accounts.setDefaultAccount(CredentialReference(providerID: .openAI, accountID: "missing")))
    }

    func testPinkhaRequiresCurrentSignedHostAndKeepsLegacyReceiptSeparate() throws {
        let client = SharedAppClient(app: .pinkha, credentials: credentials, preferences: preferences)
        let current = "io.anytype.app.NA6HPWARQ2"
        for other in ["com.itorah.chavrusanotes", current + ".AnytypeShareExtension"] {
            XCTAssertThrowsError(try client.connect(version: "fixture", actualBundleIdentifier: other))
        }
        XCTAssertTrue(try preferences.observedRegisteredApps().isEmpty)
        let receipt = try client.connect(version: "fixture", actualBundleIdentifier: current)
        XCTAssertEqual(receipt.bundleIdentifier, current)
        XCTAssertNotNil(receipt.keychainVerifiedAt)
        XCTAssertEqual(try preferences.observedRegisteredApps().map { $0.bundleIdentifier }, [current])
        XCTAssertTrue(try backend.keys(accessGroup: "TEST.shared").isEmpty)
    }

    func testAppCatalogUsesUniqueSigningIdentities() {
        let ids = AppDescriptor.allKnownApps.map(\.bundleIdentifier)
        XCTAssertEqual(Set(ids).count, ids.count)
        let allIDs = ITorahBrandCatalog.allApps.map(\.bundleIdentifier)
        XCTAssertEqual(Set(allIDs).count, allIDs.count)
        XCTAssertEqual(ITorahBrandCatalog.maayanotApp.name.localized(for: "he"), "מעיינות")
        XCTAssertEqual(ITorahBrandCatalog.maayanotApp.name.localized(for: "en"), "Maayanot")
        XCTAssertEqual(ITorahBrandCatalog.hanlinApp.name.localized(for: "en"), "Hanlin AI")
        XCTAssertEqual(ITorahBrandCatalog.pinkhaApp.name.localized(for: "en"), "Pinkha Notes")
        XCTAssertEqual(ITorahBrandCatalog.pinkhaApp.name.localized(for: "he"), "פנקחא")
        XCTAssertTrue(AppDescriptor.maktabah.matchesSearch("מעיינות"))
        XCTAssertTrue(AppDescriptor.maktabah.matchesSearch("Maayanot"))
        XCTAssertTrue(AppDescriptor.maktabah.matchesSearch("maktabah"))
    }

    func testSecretMaskerHandlesUntrustedLengthArguments() {
        XCTAssertEqual(SecretMasker.fullMask("fixture", count: -1), "")
        XCTAssertFalse(SecretMasker.mask("a-long-secret-value", visiblePrefix: -2, visibleSuffix: 100).contains("a-long-secret-value"))
    }

    #if canImport(Security)
    func testMissingAccessGroupFailsBeforeCallingKeychain() {
        let store = SharedCredentialStore(backend: KeychainCredentialBackend(), accessGroup: nil)
        XCTAssertThrowsError(try store.containsCredential(for: .openAI)) {
            XCTAssertEqual($0 as? SharedSettingsError, .missingKeychainAccessGroup)
        }
        XCTAssertThrowsError(try store.setCredential("test-fixture", for: .openAI))
        let unresolved = SharedCredentialStore(backend: KeychainCredentialBackend(), accessGroup: "$(AppIdentifierPrefix)group")
        XCTAssertThrowsError(try unresolved.containsCredential(for: .openAI))
    }
    #endif
}
