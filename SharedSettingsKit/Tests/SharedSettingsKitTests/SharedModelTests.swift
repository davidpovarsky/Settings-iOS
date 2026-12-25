import Foundation
import XCTest
@testable import SharedSettingsKit

final class SharedModelTests: XCTestCase {
    private var directory: URL!
    private var suite: String!
    private var defaults: UserDefaults!
    private var credentials: SharedCredentialStore!
    /// Two independent stores over one container and one Keychain stand in for two apps.
    private var appA: SharedAccountStore!
    private var appB: SharedAccountStore!

    private let work = CredentialReference(providerID: .openAI, accountID: "work")
    private let personal = CredentialReference(providerID: .openAI, accountID: "personal")
    private let a = "com.example.test.a"
    private let b = "com.example.test.b"
    private let secret = "made-up-secret-value"
    private let refreshToken = "made-up-refresh-value"

    override func setUpWithError() throws {
        suite = "iTorah.models.tests." + UUID().uuidString
        defaults = UserDefaults(suiteName: suite)!
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        credentials = SharedCredentialStore(backend: InMemoryCredentialBackend(), accessGroup: "TEST.shared")
        appA = makeApp()
        appB = makeApp()
        try addAccount(work)
        try addAccount(personal)
    }

    override func tearDownWithError() throws {
        defaults.removePersistentDomain(forName: suite)
        try FileManager.default.removeItem(at: directory)
    }

    private func makeApp() -> SharedAccountStore {
        SharedAccountStore(credentials: credentials,
                           preferences: SharedPreferencesStore(userDefaults: defaults, testingContainerURL: directory))
    }

    private func addAccount(_ reference: CredentialReference) throws {
        try appA.save(CredentialRecord(reference: reference, secret: secret, kind: .oauthTokens,
                                       refreshToken: refreshToken, clientIdentifier: "test-client",
                                       approvedEndpoint: URL(string: "https://api.example.test/v1")!),
                      displayName: reference.accountID)
    }

    private func selection(_ reference: CredentialReference, _ model: String) -> SharedModelSelection {
        SharedModelSelection(reference: reference, modelID: model)
    }

    private func modelsKey(_ reference: CredentialReference) -> String { "account.models.\(reference.id)" }

    // MARK: Models

    func testModelsRoundTripBetweenApps() throws {
        XCTAssertNil(try appB.modelList(for: work))
        let models = [SharedModel(id: "m-2", displayName: "Model Two", companyKey: "acme", isEnabled: false),
                      SharedModel(id: "m-1")]
        let date = Date(timeIntervalSinceReferenceDate: 1_000)
        try appA.saveModels(models + [SharedModel(id: "m-1", displayName: "Repeated")], for: work, refreshedAt: date)
        let list = try XCTUnwrap(appB.modelList(for: work))
        XCTAssertEqual(list.reference, work)
        XCTAssertEqual(list.models, models)
        XCTAssertEqual(list.models[1].displayName, "m-1")
        XCTAssertEqual(list.refreshedAt, date)
        XCTAssertNil(try appB.modelList(for: personal), "Models belong to one account, not to its provider")
    }

    func testRefreshKeepsUserChoiceAndKnownCompany() throws {
        try appA.saveModels([SharedModel(id: "m-1", companyKey: "acme"), SharedModel(id: "old")], for: work)
        try appB.setModelEnabled(false, modelID: "m-1", for: work)
        try appA.saveModels([SharedModel(id: "m-1", displayName: "Renamed"), SharedModel(id: "new")], for: work)
        XCTAssertEqual(try appB.modelList(for: work)?.models, [
            SharedModel(id: "m-1", displayName: "Renamed", companyKey: "acme", isEnabled: false), SharedModel(id: "new")
        ])
    }

    func testAddingAModelKeepsTheOthersAndTheirState() throws {
        try appB.addModels([SharedModel(id: "typed")], for: work)
        XCTAssertEqual(try appA.modelList(for: work)?.refreshedAt, .distantPast)
        let date = Date(timeIntervalSinceReferenceDate: 1_000)
        try appA.saveModels([SharedModel(id: "one"), SharedModel(id: "two")], for: work, refreshedAt: date)
        try appA.setModelEnabled(false, modelID: "two", for: work)
        try appB.addModels([SharedModel(id: "two", displayName: "Other"), SharedModel(id: "three")], for: work)
        let list = try XCTUnwrap(appA.modelList(for: work))
        XCTAssertEqual(list.models, [SharedModel(id: "one"), SharedModel(id: "two", isEnabled: false), SharedModel(id: "three")])
        XCTAssertEqual(list.refreshedAt, date)
        XCTAssertThrowsError(try appA.addModels([SharedModel(id: "x")],
            for: CredentialReference(providerID: .openAI, accountID: "missing")))
    }

    func testInvalidInputIsRejectedWithoutChangingTheList() throws {
        try appA.saveModels([SharedModel(id: "m-1")], for: work)
        for id in ["", " m", "line\nbreak", String(repeating: "x", count: 129)] {
            XCTAssertThrowsError(try appA.saveModels([SharedModel(id: id)], for: work), id)
        }
        XCTAssertThrowsError(try appA.setModelEnabled(false, modelID: "missing", for: work))
        let unknown = CredentialReference(providerID: .openAI, accountID: "unknown")
        XCTAssertThrowsError(try appA.saveModels([SharedModel(id: "m-1")], for: unknown)) {
            XCTAssertEqual($0 as? SharedSettingsError, .accountNotFound)
        }
        XCTAssertEqual(try appA.modelList(for: work)?.models.map(\.id), ["m-1"])
    }

    func testConcurrentWritersLoseNothing() throws {
        let ids = (0..<30).map { "m-\($0)" }
        try appA.saveModels(ids.map { SharedModel(id: $0) }, for: work)
        let stores = [appA!, appB!]
        let lock = NSLock()
        var failures: [String] = []
        DispatchQueue.concurrentPerform(iterations: 30) { index in
            do {
                let store = stores[index % 2]
                try store.setModelEnabled(false, modelID: "m-\(index)", for: work)
                let reference = CredentialReference(providerID: .gemini, accountID: "parallel-\(index)")
                try store.save(CredentialRecord(reference: reference, secret: secret,
                                                approvedEndpoint: URL(string: "https://api.example.test")!),
                               displayName: "Parallel")
                try store.saveModels([SharedModel(id: "p-\(index)")], for: reference)
                try store.recordLastUsedModel(SharedModelSelection(reference: reference, modelID: "p-\(index)"),
                                              appID: "app.\(index)")
            } catch {
                lock.lock(); failures.append("\(error)"); lock.unlock()
            }
        }
        XCTAssertEqual(failures, [])
        XCTAssertEqual(try appA.modelList(for: work)?.models.filter(\.isEnabled), [])
        for index in 0..<30 {
            XCTAssertEqual(try appA.lastUsedModel(appID: "app.\(index)")?.modelID, "p-\(index)")
        }
    }

    // MARK: Compatibility

    func testUnknownFieldsAndNewerVersionSurviveWrites() throws {
        let store = appA.preferences
        try store.writeObject(SharedPreferencesStore.encodeFields([
            "version": 7, "refreshedAt": 5.0, "futureList": "keep",
            "models": [["id": "m-1", "name": "One", "enabled": true, "futureModel": ["keep": 1]]]
        ]), forKey: modelsKey(work))
        try store.writeObject(SharedPreferencesStore.encodeFields(["version": 7, "futureUse": "keep"]),
                              forKey: "account.lastModel.shared")

        try appA.setModelEnabled(false, modelID: "m-1", for: work)
        try appA.setModelEnabled(true, modelID: "m-1", for: work)
        try appA.saveModels([SharedModel(id: "m-1", displayName: "Uno")], for: work)
        try appA.recordLastUsedModel(selection(work, "m-1"), appID: a)

        let list = try XCTUnwrap(store.readFields(key: modelsKey(work)))
        XCTAssertEqual(list["version"] as? Int, 7)
        XCTAssertEqual(list["futureList"] as? String, "keep")
        let model = try XCTUnwrap((list["models"] as? [[String: Any]])?.first)
        XCTAssertEqual(model["name"] as? String, "Uno")
        XCTAssertEqual(model["futureModel"] as? [String: Int], ["keep": 1])
        let shared = try XCTUnwrap(store.readFields(key: "account.lastModel.shared"))
        XCTAssertEqual(shared["version"] as? Int, 7)
        XCTAssertEqual(shared["futureUse"] as? String, "keep")
    }

    func testExistingDocumentKeysAreUntouched() throws {
        try appA.preferences.setAIDefaults(provider: .gemini, model: "default-model", fallback: nil)
        let before = try appA.accounts(for: .openAI)
        try appA.saveModels([SharedModel(id: "m-1")], for: work)
        try appA.recordLastUsedModel(selection(work, "m-1"), appID: a)
        XCTAssertEqual(appB.preferences.defaultAIProvider, .gemini)
        XCTAssertEqual(appB.preferences.defaultAIModel, "default-model")
        XCTAssertEqual(try appB.accounts(for: .openAI), before)
    }

    func testCorruptModelsFailClosedButDoNotBlockAccountRemoval() throws {
        try appA.preferences.writeObject("not-base64!", forKey: modelsKey(work))
        try appA.preferences.writeObject("not-base64!", forKey: "account.lastModel.app.\(b)")
        XCTAssertThrowsError(try appA.modelList(for: work))
        XCTAssertThrowsError(try appA.saveModels([SharedModel(id: "m-1")], for: work))
        XCTAssertThrowsError(try appA.lastUsedModel(appID: b))
        XCTAssertEqual(try appA.preferences.readObject(forKey: modelsKey(work)) as? String, "not-base64!")
        try appA.delete(work)
        XCTAssertFalse(try credentials.containsCredential(for: work))
        XCTAssertNil(try appA.preferences.readObject(forKey: modelsKey(work)))
    }

    // MARK: Last used

    func testAppRemembersItsOwnModelAndOthersFollowTheShared() throws {
        try appA.saveModels([SharedModel(id: "m-1"), SharedModel(id: "m-2")], for: work)
        XCTAssertNil(try appA.lastUsedModel(appID: a))
        try appA.recordLastUsedModel(selection(work, "m-1"), appID: a)
        XCTAssertEqual(try appB.lastUsedModel(appID: b), selection(work, "m-1"))
        try appB.recordLastUsedModel(selection(work, "m-2"), appID: b)
        XCTAssertEqual(try appA.lastUsedModel(appID: a), selection(work, "m-1"))
        XCTAssertEqual(try appA.lastUsedModel(appID: "com.example.test.new"), selection(work, "m-2"))
        try appA.clearLastUsedModel(appID: a)
        XCTAssertEqual(try appA.lastUsedModel(appID: a), selection(work, "m-2"))
    }

    func testMissingOrDisabledModelMeansNone() throws {
        try appA.saveModels([SharedModel(id: "m-1"), SharedModel(id: "m-2")], for: work)
        try appA.recordLastUsedModel(selection(work, "m-1"), appID: a)
        try appB.recordLastUsedModel(selection(work, "m-2"), appID: b)
        try appA.setModelEnabled(false, modelID: "m-1", for: work)
        XCTAssertNil(try appA.lastUsedModel(appID: a), "Must not move on to the shared model")
        XCTAssertThrowsError(try appA.recordLastUsedModel(selection(work, "m-1"), appID: a))
        try appA.saveModels([SharedModel(id: "m-1")], for: work)
        XCTAssertNil(try appB.lastUsedModel(appID: b))
    }

    // MARK: Removed accounts

    func testRemovingAccountClearsItsModelsAndNeverSelectsAnother() throws {
        for reference in [work, personal] { try appA.saveModels([SharedModel(id: "m-1")], for: reference) }
        try appA.recordLastUsedModel(selection(work, "m-1"), appID: a)
        try appB.recordLastUsedModel(selection(personal, "m-1"), appID: b)
        try appB.delete(work)

        XCTAssertNil(try appA.preferences.readObject(forKey: modelsKey(work)))
        XCTAssertNil(try appA.lastUsedModel(appID: a), "The shared model belongs to a different account")
        XCTAssertEqual(try appB.lastUsedModel(appID: b), selection(personal, "m-1"))
        XCTAssertEqual(try appA.modelList(for: personal)?.models.map(\.id), ["m-1"])

        try addAccount(work)
        try appA.saveModels([SharedModel(id: "m-1")], for: work)
        XCTAssertNil(try appA.lastUsedModel(appID: a), "A new account with the same identifier is not the old choice")
        try appA.recordLastUsedModel(selection(personal, "m-1"), appID: a)
        XCTAssertEqual(try appA.lastUsedModel(appID: a), selection(personal, "m-1"))
    }

    func testAccountRemovedByOlderKitLeavesNothingForItsSuccessor() throws {
        try appA.saveModels([SharedModel(id: "m-1")], for: work)
        try appA.recordLastUsedModel(selection(work, "m-1"), appID: a)
        try credentials.delete(work) // An older kit knows nothing about models.
        XCTAssertNil(try appA.modelList(for: work))
        XCTAssertNil(try appA.lastUsedModel(appID: a))
        try addAccount(work)
        XCTAssertNil(try appA.modelList(for: work))
        XCTAssertNil(try appA.lastUsedModel(appID: a))
    }

    func testReplacingAKeyKeepsModels() throws {
        try appA.saveModels([SharedModel(id: "m-1")], for: work)
        try appA.recordLastUsedModel(selection(work, "m-1"), appID: a)
        try addAccount(work)
        XCTAssertEqual(try appA.lastUsedModel(appID: a), selection(work, "m-1"))
    }

    // MARK: Secrets

    func testNoCredentialReachesTheContainer() throws {
        try appA.saveModels([SharedModel(id: "m-1", companyKey: "acme")], for: work)
        try appA.recordLastUsedModel(selection(work, "m-1"), appID: a)
        var sawModel = false
        let files = try FileManager.default.subpathsOfDirectory(atPath: directory.path)
        for file in files {
            guard let data = FileManager.default.contents(atPath: directory.appendingPathComponent(file).path) else { continue }
            var texts = [String(decoding: data, as: UTF8.self)]
            if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                texts += object.values.compactMap { ($0 as? String).flatMap { Data(base64Encoded: $0) } }
                    .map { String(decoding: $0, as: UTF8.self) }
            }
            for text in texts {
                XCTAssertFalse(text.contains(secret), file)
                XCTAssertFalse(text.contains(refreshToken), file)
                if text.contains("acme") { sawModel = true }
            }
        }
        XCTAssertTrue(sawModel, "The scan must actually reach the stored models")
        XCTAssertFalse(appA.preferences.changeSignalName.contains(secret))
    }

    // MARK: Change signal

    func testChangesInOneAppSignalTheOther() async throws {
        let changed = expectation(description: "signal")
        changed.assertForOverFulfill = false
        let stream = appB.preferences.changes()
        let task = Task { for await _ in stream { changed.fulfill() } }
        try appA.saveModels([SharedModel(id: "m-1")], for: work)
        await fulfillment(of: [changed], timeout: 30)
        task.cancel()
    }

    func testRepeatingTheSameWriteDoesNotSignal() async throws {
        try appA.saveModels([SharedModel(id: "m-1")], for: work)
        try appA.recordLastUsedModel(selection(work, "m-1"), appID: a)
        let changed = expectation(description: "signal")
        changed.isInverted = true
        let stream = appB.preferences.changes()
        let task = Task { for await _ in stream { changed.fulfill() } }
        try appA.recordLastUsedModel(selection(work, "m-1"), appID: a)
        await fulfillment(of: [changed], timeout: 2)
        task.cancel()
    }
}
