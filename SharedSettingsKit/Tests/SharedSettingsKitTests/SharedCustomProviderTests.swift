import Foundation
import XCTest
@testable import SharedSettingsKit

final class SharedCustomProviderTests: XCTestCase {
    private var directory: URL!
    private var suite: String!
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        suite = "iTorah.custom.tests." + UUID().uuidString
        defaults = UserDefaults(suiteName: suite)!
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        defaults.removePersistentDomain(forName: suite)
        try FileManager.default.removeItem(at: directory)
    }

    private func makePreferences() -> SharedPreferencesStore {
        SharedPreferencesStore(userDefaults: defaults, testingContainerURL: directory)
    }

    private func provider(_ api: ProviderAPI?) -> ProviderDescriptor {
        ProviderDescriptor(id: .customAI(identifier: UUID()), category: .ai, displayName: "Example", description: "",
                           symbolName: "server.rack", defaultBaseURL: URL(string: "https://example.test/v1"), api: api)
    }

    func testAnotherAppSeesTheProviderWithItsAPI() throws {
        let appA = ProviderRegistry(preferences: makePreferences())
        let appB = ProviderRegistry(preferences: makePreferences())
        let added = provider(.anthropic)
        try appA.registerCustom(added)
        XCTAssertEqual(try appB.customProviders(), [added])
        try appB.removeCustom(added.id)
        XCTAssertEqual(try appA.customProviders(), [])
    }

    /// The descriptor as older kits know it, without `api`.
    private struct OlderDescriptor: Codable, Equatable {
        var id: ProviderIdentifier
        var category: ProviderCategory
        var displayName, description, symbolName: String
        var defaultBaseURL: URL?
        var isCustomBaseURLAllowed: Bool
        var helpURL: URL?
        var consumingAppIds: [String]
    }

    func testOlderAndNewerKitsReadEachOther() throws {
        let preferences = makePreferences()
        let registry = ProviderRegistry(preferences: preferences)
        let id = ProviderIdentifier.customAI(identifier: UUID())
        let older = OlderDescriptor(id: id, category: .ai, displayName: "Old", description: "", symbolName: "server.rack",
            defaultBaseURL: URL(string: "https://example.test/v1"), isCustomBaseURLAllowed: true, consumingAppIds: [])
        try preferences.writeCodable(older, key: "customProvider.\(id.rawValue)")
        XCTAssertNil(try XCTUnwrap(registry.customProviders().first).api)

        // A format this kit does not know must not hide the other providers.
        let newer = provider(ProviderAPI(rawValue: "future-format"))
        try registry.registerCustom(newer)
        XCTAssertEqual(try registry.customProviders().count, 2)
        XCTAssertEqual(try preferences.readCodable(OlderDescriptor.self, key: "customProvider.\(newer.id.rawValue)")?.displayName, "Example")
    }

    func testUnreadableListIsAnErrorAndNotAnEmptyList() throws {
        let preferences = makePreferences()
        let registry = ProviderRegistry(preferences: preferences)
        try registry.registerCustom(provider(nil))
        try Data("not json".utf8).write(to: directory.appendingPathComponent("SharedSettingsKit/preferences-v2.json"))
        XCTAssertThrowsError(try registry.customProviders())
        let missing = SharedPreferencesStore(appGroupName: "group.invalid.test.missing")
        guard missing.appGroupStatus == .unavailable else { return } // macOS hands out a folder for any name.
        XCTAssertThrowsError(try ProviderRegistry(preferences: missing).customProviders())
    }

    func testReferenceReadsBackItsIdentifier() {
        let reference = CredentialReference(providerID: .gemini, accountID: "a/b \"c\"")
        XCTAssertEqual(CredentialReference(id: reference.id), reference)
        for text in ["", "primary", Data("[\"one\"]".utf8).base64EncodedString(), Data("[\"\",\"a\"]".utf8).base64EncodedString()] {
            XCTAssertNil(CredentialReference(id: text))
        }
    }

    func testOnlyAChosenDefaultIsReported() throws {
        let store = SharedAccountStore(credentials: SharedCredentialStore(backend: InMemoryCredentialBackend(), accessGroup: "TEST"),
                                       preferences: makePreferences())
        let references = ["a", "b", "c"].map { CredentialReference(providerID: .openAI, accountID: $0) }
        XCTAssertNil(try store.chosenDefaultAccount(for: .openAI))
        for reference in references {
            try store.save(CredentialRecord(reference: reference, secret: "made-up-secret",
                approvedEndpoint: URL(string: "https://example.test/v1")!), displayName: reference.accountID)
        }
        XCTAssertEqual(try store.chosenDefaultAccount(for: .openAI), references[0])
        try store.delete(references[0])
        XCTAssertNil(try store.chosenDefaultAccount(for: .openAI))
        XCTAssertEqual(try store.defaultAccount(for: .openAI), references[1])
    }
}
