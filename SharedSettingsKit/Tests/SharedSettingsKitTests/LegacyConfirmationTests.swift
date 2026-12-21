import Foundation
import XCTest
@testable import SharedSettingsKit

/// A confirmation sheet can outlive another client's migration or account update.
/// Its legacy action must never replace an already-bound secure envelope.
final class LegacyConfirmationTests: XCTestCase {
    private var backend: InMemoryCredentialBackend!
    private var credentials: SharedCredentialStore!
    private var accounts: SharedAccountStore!
    private var defaults: UserDefaults!
    private var suite: String!
    private let reference = CredentialReference(providerID: .openAI)
    private let originalEndpoint = URL(string: "https://api.example.test/v1")!
    private let changedEndpoint = URL(string: "https://other.example.test/v1")!

    override func setUp() {
        super.setUp()
        suite = "iTorah.legacy.confirmation.tests." + UUID().uuidString
        defaults = UserDefaults(suiteName: suite)!
        backend = InMemoryCredentialBackend()
        credentials = SharedCredentialStore(backend: backend, accessGroup: "TEST.shared")
        accounts = SharedAccountStore(credentials: credentials,
                                      preferences: SharedPreferencesStore(userDefaults: defaults))
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func confirmChangedEndpoint() throws {
        try accounts.confirmLegacyPrimary(for: .openAI, displayName: "Stale sheet",
                                          approvedEndpoint: changedEndpoint)
    }

    func testStaleConfirmationPreservesBoundAPIKeyAndAccountMetadata() throws {
        let original = CredentialRecord(reference: reference, secret: "fixture-bound-key",
                                        approvedEndpoint: originalEndpoint, expiresAt: .distantFuture,
                                        updatedAt: Date(timeIntervalSince1970: 1_700_000_000))
        try accounts.save(original, displayName: "Current account")
        let secureBefore = try credentials.rawData(for: reference)
        let metadataBefore = try accounts.accounts(for: .openAI)

        XCTAssertThrowsError(try confirmChangedEndpoint()) {
            XCTAssertEqual($0 as? SharedSettingsError, .migrationConflict)
        }

        XCTAssertEqual(try credentials.rawData(for: reference), secureBefore)
        XCTAssertEqual(try credentials.record(for: reference), original)
        XCTAssertEqual(try accounts.accounts(for: .openAI), metadataBefore)
        XCTAssertEqual(try credentials.credential(for: reference, destination: originalEndpoint), original.secret)
        XCTAssertThrowsError(try credentials.credential(for: reference, destination: changedEndpoint)) {
            XCTAssertEqual($0 as? SharedSettingsError, .unapprovedOrigin)
        }
    }

    func testStaleConfirmationPreservesOAuthKindClientScopesAndRefreshToken() throws {
        let original = CredentialRecord(reference: reference, secret: "fixture-access-token",
                                        kind: .oauthTokens, refreshToken: "fixture-refresh-token",
                                        scopes: ["read", "profile"], clientIdentifier: "fixture-original-client",
                                        approvedEndpoint: originalEndpoint, expiresAt: .distantFuture,
                                        updatedAt: Date(timeIntervalSince1970: 1_700_000_000))
        try accounts.save(original, displayName: "OAuth account")
        let secureBefore = try credentials.rawData(for: reference)
        let metadataBefore = try accounts.accounts(for: .openAI)

        XCTAssertThrowsError(try confirmChangedEndpoint()) {
            XCTAssertEqual($0 as? SharedSettingsError, .migrationConflict)
        }

        XCTAssertEqual(try credentials.rawData(for: reference), secureBefore)
        XCTAssertEqual(try accounts.accounts(for: .openAI), metadataBefore)
        XCTAssertEqual(try credentials.oauthRecord(for: reference, destination: originalEndpoint,
                                                  clientIdentifier: "fixture-original-client",
                                                  requiredScopes: ["read", "profile"]), original)
    }

    func testCompletedLegacyConfirmationCannotBeReplayedToAnotherOrigin() throws {
        try credentials.setCredential("fixture-legacy-key", for: .openAI)
        try accounts.confirmLegacyPrimary(for: .openAI, displayName: "Confirmed",
                                          approvedEndpoint: originalEndpoint)
        let secureBefore = try credentials.rawData(for: reference)
        let metadataBefore = try accounts.accounts(for: .openAI)

        XCTAssertThrowsError(try confirmChangedEndpoint()) {
            XCTAssertEqual($0 as? SharedSettingsError, .migrationConflict)
        }

        XCTAssertEqual(try credentials.rawData(for: reference), secureBefore)
        XCTAssertEqual(try accounts.accounts(for: .openAI), metadataBefore)
        XCTAssertEqual(try credentials.credential(for: reference, destination: originalEndpoint),
                       "fixture-legacy-key")
    }

    func testMalformedEnvelopeIsPreservedAndNeverTreatedAsLegacy() throws {
        let malformed = Data("iTorahCredential.v2\n{\"schemaVersion\":2}".utf8)
        try backend.set(data: malformed, key: reference.storageKey, accessGroup: "TEST.shared")
        let metadataBefore = defaults.persistentDomain(forName: suite) ?? [:]

        XCTAssertThrowsError(try confirmChangedEndpoint()) {
            XCTAssertEqual($0 as? SharedSettingsError, .invalidCredential)
        }

        XCTAssertEqual(try credentials.rawData(for: reference), malformed)
        XCTAssertTrue(NSDictionary(dictionary: metadataBefore).isEqual(
            to: defaults.persistentDomain(forName: suite) ?? [:]))
    }

    func testMissingPrimaryCannotCreateAnAccountFromConfirmation() throws {
        let metadataBefore = defaults.persistentDomain(forName: suite) ?? [:]

        XCTAssertThrowsError(try confirmChangedEndpoint()) {
            XCTAssertEqual($0 as? SharedSettingsError, .accountNotFound)
        }

        XCTAssertNil(try credentials.rawData(for: reference))
        XCTAssertTrue(try accounts.accounts(for: .openAI).isEmpty)
        XCTAssertTrue(NSDictionary(dictionary: metadataBefore).isEqual(
            to: defaults.persistentDomain(forName: suite) ?? [:]))
    }
}
