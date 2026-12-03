import Foundation
import XCTest
@testable import SharedSettingsKit

final class SharedContainerPersistenceTests: XCTestCase {
    private var directory: URL!
    private var suite: String!
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        suite = "iTorah.container.tests." + UUID().uuidString
        defaults = UserDefaults(suiteName: suite)!
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        defaults.removePersistentDomain(forName: suite)
        if FileManager.default.fileExists(atPath: directory.path) { try FileManager.default.removeItem(at: directory) }
    }

    func testIndependentStoreInstancesObserveAtomicContainerWrites() throws {
        let first = SharedPreferencesStore(userDefaults: defaults, testingContainerURL: directory)
        let second = SharedPreferencesStore(userDefaults: defaults, testingContainerURL: directory)
        try first.setAIDefaults(provider: .gemini, model: "chosen-model", fallback: .openAI)
        XCTAssertEqual(second.defaultAIProvider, .gemini)
        XCTAssertEqual(second.defaultAIModel, "chosen-model")
        XCTAssertEqual(second.fallbackAIProvider, .openAI)
        try second.setCustomBaseURLValidated(URL(string: "https://custom.example.test"), for: .openAI)
        XCTAssertEqual(first.customBaseURL(for: .openAI), URL(string: "https://custom.example.test"))
    }

    func testConcurrentCooperatingWritersDoNotLoseProviderMetadata() throws {
        let first = SharedPreferencesStore(userDefaults: defaults, testingContainerURL: directory)
        let second = SharedPreferencesStore(userDefaults: defaults, testingContainerURL: directory)
        let resultLock = NSLock()
        var failures: [String] = []
        DispatchQueue.concurrentPerform(iterations: 30) { index in
            do {
                let store = index.isMultiple(of: 2) ? first : second
                try store.setCustomBaseURLValidated(URL(string: "https://provider\(index).example.test")!,
                                                    for: ProviderIdentifier(rawValue: "test.provider.\(index)"))
            } catch {
                resultLock.lock(); failures.append(SharedCredentialStore.safeDescription(error)); resultLock.unlock()
            }
        }
        XCTAssertTrue(failures.isEmpty)
        for index in 0..<30 {
            XCTAssertEqual(first.customBaseURL(for: ProviderIdentifier(rawValue: "test.provider.\(index)"))?.host,
                           "provider\(index).example.test")
        }
        XCTAssertEqual(first.appGroupStatus, .injected, "Filesystem tests are not signed App Group proof")
    }

    func testLegacyNonsecretDefaultsMigrateWithoutImportingUnrelatedKeys() throws {
        defaults.set("old-model", forKey: "ai.defaults.primaryModel")
        defaults.set("do-not-copy", forKey: "legacyApiKey")
        let store = SharedPreferencesStore(userDefaults: defaults, testingContainerURL: directory)
        XCTAssertEqual(store.defaultAIModel, "old-model")
        try store.setCustomBaseURLValidated(URL(string: "https://api.example.test"), for: .openAI)
        let file = directory.appendingPathComponent("SharedSettingsKit/preferences-v2.json")
        let persisted = try String(contentsOf: file, encoding: .utf8)
        XCTAssertTrue(persisted.contains("old-model"))
        XCTAssertFalse(persisted.contains("do-not-copy"))
        XCTAssertEqual(defaults.string(forKey: "legacyApiKey"), "do-not-copy", "Legacy source belongs to host migration")
    }

    func testCorruptMetadataFailsClosedAndIsNotOverwritten() throws {
        let store = SharedPreferencesStore(userDefaults: defaults, testingContainerURL: directory)
        try store.setCustomBaseURLValidated(URL(string: "https://api.example.test"), for: .openAI)
        let file = directory.appendingPathComponent("SharedSettingsKit/preferences-v2.json")
        let invalid = Data("broken-data-retain-for-recovery".utf8)
        try invalid.write(to: file)
        XCTAssertThrowsError(try store.setAIDefaults(provider: .gemini, model: "new-model", fallback: nil))
        XCTAssertEqual(try Data(contentsOf: file), invalid)
        XCTAssertThrowsError(try store.observedRegisteredApps())
    }

    func testAllDefaultFieldsCommitInOneDocument() throws {
        let store = SharedPreferencesStore(userDefaults: defaults, testingContainerURL: directory)
        try store.setAIDefaults(provider: .gemini, model: "model-a", fallback: .openAI)
        let file = directory.appendingPathComponent("SharedSettingsKit/preferences-v2.json")
        let data = try Data(contentsOf: file)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(object["ai.defaults.primaryProvider"] as? String, ProviderIdentifier.gemini.rawValue)
        XCTAssertEqual(object["ai.defaults.primaryModel"] as? String, "model-a")
        XCTAssertEqual(object["ai.defaults.fallbackProvider"] as? String, ProviderIdentifier.openAI.rawValue)
    }
}
