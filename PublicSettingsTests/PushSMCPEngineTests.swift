import BarkNotificationProcessors
import BarkPushEngine
import Combine
import DeviceCheck
import iTorahAccountKit
import UserNotifications
import XCTest
@testable import iTorahSettings

@MainActor
final class PushSMCPEngineTests: XCTestCase {
    func testPairingClientAndAccountConfigurationReadInfoPlist() {
        XCTAssertEqual(ITorahPairingClient.bundleIdentifier, "com.itorah.settings")
        XCTAssertEqual(ITorahPairingClient.endpoint, "https://api.itorah.pp.ua/itorah-push")
        XCTAssertEqual(ITorahPushSMCPCoordinator.connectBaseURL.absoluteString, "https://mcp.itorah.pp.ua/connect")
        XCTAssertEqual(ITorahAccountConfiguration.defaultBaseURL().absoluteString, "https://mcp.itorah.pp.ua")
    }

    func testConnectURLIncludesValidHexPushKeyAndRejectsMalformedKey() {
        let validKey = String(repeating: "a", count: 64)
        let urlWithKey = ITorahPushSMCPCoordinator.buildConnectURL(pushKey: validKey, app: "account", mode: "signup")
        XCTAssertNotNil(urlWithKey)
        let items = URLComponents(url: urlWithKey!, resolvingAgainstBaseURL: false)?.queryItems ?? []
        XCTAssertEqual(items.first(where: { $0.name == "app" })?.value, "account")
        XCTAssertEqual(items.first(where: { $0.name == "mode" })?.value, "signup")
        XCTAssertEqual(items.first(where: { $0.name == "push_key" })?.value, validKey)

        let urlInvalid = ITorahPushSMCPCoordinator.buildConnectURL(pushKey: "not-hex-key")
        let invalidItems = URLComponents(url: urlInvalid!, resolvingAgainstBaseURL: false)?.queryItems ?? []
        XCTAssertNil(invalidItems.first(where: { $0.name == "push_key" }))
    }

    func testITorahAccountInitialsAndFriendlyErrors() {
        let acct = ITorahAccount(subject: "sub-1", username: "david@itorah.org", displayName: "David Povarsky")
        XCTAssertEqual(acct.initials, "DP")
        let msg = ITorahPushSMCPCoordinator.friendlyError(ITorahPairingClient.RegistrationError.server(503))
        XCTAssertTrue(msg.contains("503"))
    }

    func testBarkNotificationEngineProcessesLevelAndBadgeAndDetectsBridgeEnvelope() async {
        let content = UNMutableNotificationContent()
        content.title = "Test"
        content.body = "Body"
        content.userInfo = [
            "level": "timeSensitive",
            "badge": "7",
            "itorah_bridge": ["id": "req-unit-1", "action": "list_shortcuts"],
        ]
        let processed = await BarkNotificationEngine.process(
            identifier: "unit-notif-1",
            content: content,
            appGroupFallback: "group.com.itorah.shared"
        )
        XCTAssertEqual(processed.interruptionLevel, .timeSensitive)
        XCTAssertEqual(processed.badge, NSNumber(value: 7))
        XCTAssertTrue(BarkNotificationEngine.persistBridgeEnvelopeIfPresent(userInfo: content.userInfo))
        XCTAssertFalse(BarkNotificationEngine.persistBridgeEnvelopeIfPresent(userInfo: ["foo": "bar"]))
    }

    func testHubActivityAttributesRoundTrip() throws {
        let state = HubActivityAttributes.ContentState(shortcuts: ["Morning Routine", "Export Notes"])
        let data = try JSONEncoder().encode(state)
        let decoded = try JSONDecoder().decode(HubActivityAttributes.ContentState.self, from: data)
        XCTAssertEqual(decoded, state)
    }


    func testSMCPBridgeClientEnrichNextJobPayloadAndServerNames() throws {
        let raw = #"{"id":"11111111-2222-3333-4444-555555555555","action":"smcp","server":"Calendar Server","name":"find_events","args":{"days":3}}"#.data(using: .utf8)!
        let enrichedStr = try SMCPBridgeClient.enrichNextJobPayload(raw)
        let parsed = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(enrichedStr.utf8)) as? [String: Any])
        XCTAssertEqual(parsed["hasRequest"] as? Bool, true)
        XCTAssertEqual(parsed["id"] as? String, "11111111-2222-3333-4444-555555555555")
        XCTAssertEqual(parsed["status"] as? String, "pending")
        XCTAssertEqual(parsed["server"] as? String, "Calendar Server")
        let fnCall = try XCTUnwrap(parsed["functionCall"] as? [String: Any])
        XCTAssertEqual(fnCall["name"] as? String, "find_events")
        let args = try XCTUnwrap(fnCall["args"] as? [String: Any])
        XCTAssertEqual(args["days"] as? Int, 3)

        XCTAssertEqual(
            SMCPBridgeClient.parseServerNames(from: #"{"Contacts Server":"true","Calendar Server":"true"}"#),
            ["Calendar Server", "Contacts Server"]
        )
        XCTAssertEqual(
            SMCPBridgeClient.parseServerNames(from: "Calendar Server\nNotes Server\n"),
            ["Calendar Server", "Notes Server"]
        )
    }
}

@MainActor
final class PushRegistrationTests: XCTestCase {
    private typealias Coordinator = ITorahPushSMCPCoordinator
    private typealias RegistrationError = ITorahPairingClient.RegistrationError
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func isolatedDefaults() throws -> UserDefaults {
        let suite = "PushRegistrationTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        return defaults
    }

    private func offlineServices() -> Coordinator.Services {
        Coordinator.Services(
            now: { [start] in start },
            authorization: { .authorized },
            requestPermission: { XCTFail("Unexpected permission request"); return false },
            requestToken: { XCTFail("Unexpected APNs request") },
            cachedKey: { nil },
            register: { _ in XCTFail("Unexpected registration"); throw RegistrationError.invalidResponse },
            pair: { _ in XCTFail("Unexpected pairing"); throw RegistrationError.invalidResponse },
            refreshProfile: {},
            observeAccount: { update in update("first", false); return AnyCancellable {} },
            link: { _ in nil },
            drainInbox: {}
        )
    }

    func testClosedMappingAndRetryPolicy() {
        let unavailable = DCError.Code.serverUnavailable.rawValue
        let invalidKey = DCError.Code.invalidKey.rawValue
        let cases: [(Error, PushRegistrationFailure, Bool)] = [
            (NSError(domain: DCError.errorDomain, code: unavailable),
             .init(.attestation, .deviceCheck, at: start, dcErrorCode: unavailable), true),
            (NSError(domain: DCError.errorDomain, code: invalidKey),
             .init(.attestation, .deviceCheck, at: start, dcErrorCode: invalidKey), false),
            (RegistrationError.unsupported, .init(.attestation, .unsupported, at: start), false),
            (RegistrationError.keychain, .init(.registrationServer, .keychain, at: start), false),
            (RegistrationError.invalidResponse, .init(.registrationServer, .invalidResponse, at: start), false),
            (URLError(.networkConnectionLost), .init(.registrationServer, .network, at: start), true),
            (URLError(.timedOut), .init(.registrationServer, .timedOut, at: start), true),
            (NSError(domain: "other", code: unavailable), .init(.registrationServer, .unknown, at: start), false)
        ]
        for (error, expected, retryable) in cases {
            let failure = PushRegistrationFailure.classify(error, during: .registrationServer, at: start)
            XCTAssertEqual(failure, expected)
            XCTAssertFalse(failure.canRetry(at: start.addingTimeInterval(59)))
            XCTAssertEqual(failure.canRetry(at: start.addingTimeInterval(60)), retryable)
        }
        for status in [400, 401, 403, 408, 429, 500, 502, 503] {
            let failure = PushRegistrationFailure.classify(RegistrationError.server(status),
                                                           during: .registrationServer, at: start)
            XCTAssertEqual(failure, .init(.registrationServer, .http, at: start, httpStatus: status))
            XCTAssertEqual(failure.canRetry(at: .distantFuture), [408, 429, 500, 502, 503].contains(status))
        }
    }

    func testDeviceCheckFailurePersistsOnlyClosedValuesAndRelaunchRetries() async throws {
        let defaults = try isolatedDefaults()
        let secret = "raw-server-text token secret-installation challenge key user@example.invalid"
        let code = DCError.Code.invalidKey.rawValue
        let error = NSError(domain: DCError.errorDomain, code: code,
                            userInfo: [NSLocalizedDescriptionKey: secret, NSUnderlyingErrorKey: URLError(.timedOut)])
        var services = offlineServices()
        services.register = { _ in throw error }
        let coordinator = Coordinator(defaults: defaults, services: services)
        await coordinator.registerDeviceToken(secret)
        let expected = PushRegistrationFailure(.attestation, .deviceCheck, at: start, dcErrorCode: code)
        XCTAssertEqual(coordinator.lastFailure, expected)
        XCTAssertFalse(try XCTUnwrap(coordinator.lastError).contains(secret))
        let stored = try XCTUnwrap(defaults.data(forKey: "itorah.push.registrationFailure.v1"))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: stored) as? [String: Any])
        XCTAssertEqual(Set(json.keys), ["stage", "code", "timestamp", "dcErrorCode"])
        XCTAssertEqual(try JSONDecoder().decode(PushRegistrationFailure.self, from: stored), expected)
        XCTAssertFalse(String(decoding: stored, as: UTF8.self).contains(secret))

        var requests = 0
        services.requestToken = { requests += 1 }
        services.register = { _ in "test-key" }
        services.cachedKey = { "test-key" }
        let restored = Coordinator(defaults: defaults, services: services)
        XCTAssertEqual(restored.lastFailure, expected)
        await restored.refreshRegistration(onLaunch: true)
        await restored.refreshRegistration()
        XCTAssertTrue(restored.isRegistering)
        XCTAssertEqual(requests, 1)
        await restored.registerDeviceToken("test-token")
        XCTAssertNil(restored.lastFailure)
        XCTAssertNil(restored.lastError)
        XCTAssertNil(defaults.object(forKey: "itorah.push.registrationFailure.v1"))
        XCTAssertNil(Coordinator(defaults: defaults, services: services).lastFailure)
    }

    func testPersisted403BlocksForegroundButNotRelaunch() async throws {
        let defaults = try isolatedDefaults()
        var requests = 0
        var services = offlineServices()
        services.requestToken = { requests += 1 }
        services.register = { _ in throw RegistrationError.server(403) }
        services.pair = { _ in throw RegistrationError.server(403) }
        let coordinator = Coordinator(defaults: defaults, services: services)
        await coordinator.registerDeviceToken("test-token")
        await coordinator.refreshRegistration()
        XCTAssertEqual(requests, 0)

        let restored = Coordinator(defaults: defaults, services: services)
        XCTAssertEqual(restored.lastFailure?.httpStatus, 403)
        await restored.refreshRegistration(onLaunch: true)
        XCTAssertEqual(requests, 1)
        await restored.registerDeviceToken("new-token")
        await restored.refreshRegistration()
        XCTAssertEqual(requests, 1)
    }

    func testForegroundRetriesFailedRenewalOnceAfterCooldownEvenWithCachedKey() async throws {
        let defaults = try isolatedDefaults()
        var now = start
        var requests = 0
        var services = offlineServices()
        services.now = { now }
        services.cachedKey = { "cached-key" }
        services.requestToken = { requests += 1 }
        services.register = { _ in throw RegistrationError.server(429) }
        let coordinator = Coordinator(defaults: defaults, services: services)
        await coordinator.registerDeviceToken("test-token")
        now.addTimeInterval(59)
        await coordinator.refreshRegistration()
        XCTAssertEqual(requests, 0)
        now.addTimeInterval(1)
        await coordinator.refreshRegistration()
        await coordinator.refreshRegistration()
        XCTAssertEqual(requests, 1)
        XCTAssertEqual(coordinator.lastFailure?.httpStatus, 429)
        coordinator.handleAPNsRegistrationFailure(URLError(.timedOut))
        XCTAssertEqual(coordinator.lastFailure, .init(.apnsToken, .timedOut, at: now))
        XCTAssertTrue(coordinator.registrationTimedOut)
        await coordinator.refreshRegistration()
        XCTAssertEqual(requests, 1)
        now.addTimeInterval(60)
        await coordinator.refreshRegistration()
        XCTAssertEqual(requests, 2)
        coordinator.handleAPNsRegistrationFailure(NSError(domain: "APNs", code: 3000))
        XCTAssertFalse(coordinator.registrationTimedOut)
        now.addTimeInterval(3600)
        await coordinator.refreshRegistration()
        XCTAssertEqual(requests, 2)
    }

    func testPermissionDenialDoesNotPromptAgainAndSettingsGrantAllowsRegistration() async throws {
        let defaults = try isolatedDefaults()
        var status = UNAuthorizationStatus.notDetermined
        var prompts = 0
        var requests = 0
        var services = offlineServices()
        services.authorization = { status }
        services.requestPermission = { prompts += 1; status = .denied; return false }
        services.requestToken = { requests += 1 }
        let coordinator = Coordinator(defaults: defaults, services: services)
        await coordinator.refreshRegistration()
        XCTAssertEqual(prompts, 0)
        await coordinator.enablePushAndRegister()
        XCTAssertEqual(coordinator.lastFailure, .init(.permission, .denied, at: start))
        await coordinator.refreshRegistration()
        XCTAssertEqual(requests, 0)
        status = .authorized
        await coordinator.refreshRegistration()
        XCTAssertEqual(prompts, 1)
        XCTAssertEqual(requests, 1)
        coordinator.handleAPNsRegistrationFailure(URLError(.timedOut))
    }

    func testUnconfirmedAccountLinkRetriesOnlyLinkAndClears() async throws {
        let defaults = try isolatedDefaults()
        var now = start
        var links = 0
        var services = offlineServices()
        services.now = { now }
        services.cachedKey = { "test-key" }
        services.register = { _ in "test-key" }
        services.link = { _ in links += 1; return links > 1 }
        let coordinator = Coordinator(defaults: defaults, services: services)
        await coordinator.registerDeviceToken("test-token")
        XCTAssertEqual(coordinator.lastFailure, .init(.accountLink, .linkUnconfirmed, at: start))
        await coordinator.refreshRegistration()
        XCTAssertEqual(links, 1)
        now.addTimeInterval(60)
        await coordinator.refreshRegistration()
        XCTAssertEqual(links, 2)
        XCTAssertNil(coordinator.lastFailure)
        XCTAssertNil(Coordinator(defaults: defaults, services: services).lastFailure)
    }

    func testUnconfirmedLinkRetryLimitResetsAtLaunch() async throws {
        let defaults = try isolatedDefaults()
        var now = start
        var links = 0
        var services = offlineServices()
        services.now = { now }
        services.cachedKey = { "test-key" }
        services.link = { _ in links += 1; return false }
        let coordinator = Coordinator(defaults: defaults, services: services)
        await coordinator.refreshRegistration()
        now.addTimeInterval(60)
        await coordinator.refreshRegistration()
        XCTAssertEqual(coordinator.lastFailure?.code, .linkRetryUnconfirmed)
        now.addTimeInterval(3600)
        await coordinator.refreshRegistration()
        XCTAssertEqual(links, 2)

        var requests = 0
        services.requestToken = { requests += 1 }
        services.register = { _ in "test-key" }
        let restored = Coordinator(defaults: defaults, services: services)
        XCTAssertNil(restored.lastFailure)
        XCTAssertNil(defaults.object(forKey: "itorah.push.registrationFailure.v1"))
        await restored.refreshRegistration(onLaunch: true)
        XCTAssertEqual(requests, 1)
        await restored.registerDeviceToken("test-token")
        XCTAssertEqual(restored.lastFailure?.code, .linkUnconfirmed)
        XCTAssertEqual(links, 3)
    }

    func testAccountSwitchAndSignOutClearLinkFailureAndRetryLimit() async throws {
        let defaults = try isolatedDefaults()
        var now = start
        var update: ((String?, Bool) -> Void)?
        var services = offlineServices()
        services.now = { now }
        services.cachedKey = { "test-key" }
        services.observeAccount = { update = $0; return AnyCancellable {} }
        services.link = { _ in false }
        let coordinator = Coordinator(defaults: defaults, services: services)
        let change = try XCTUnwrap(update)
        change("first", false)
        await coordinator.refreshRegistration()
        now.addTimeInterval(60)
        await coordinator.refreshRegistration()
        XCTAssertEqual(coordinator.lastFailure?.code, .linkRetryUnconfirmed)
        change("second", false)
        XCTAssertNil(coordinator.lastFailure)
        await coordinator.refreshRegistration()
        XCTAssertEqual(coordinator.lastFailure?.code, .linkUnconfirmed)
        change(nil, false)
        XCTAssertNil(coordinator.lastFailure)
        XCTAssertNil(defaults.object(forKey: "itorah.push.registrationFailure.v1"))
        await coordinator.refreshRegistration()
        XCTAssertNil(coordinator.lastFailure)
        change("second", false)
        await coordinator.refreshRegistration()
        XCTAssertEqual(coordinator.lastFailure?.code, .linkUnconfirmed)
    }

    func testProfileRefreshClearsLinkFailureWithoutRetry() async throws {
        let defaults = try isolatedDefaults()
        var update: ((String?, Bool) -> Void)?
        var services = offlineServices()
        services.cachedKey = { "test-key" }
        services.observeAccount = { update = $0; $0("first", false); return AnyCancellable {} }
        services.refreshProfile = { update?("first", true) }
        services.register = { _ in "test-key" }
        services.link = { _ in false }
        let coordinator = Coordinator(defaults: defaults, services: services)
        await coordinator.registerDeviceToken("test-token")
        XCTAssertEqual(coordinator.lastFailure?.code, .linkUnconfirmed)
        await coordinator.refreshRegistration()
        XCTAssertNil(coordinator.lastFailure)
        XCTAssertNil(coordinator.lastError)
        XCTAssertNil(defaults.object(forKey: "itorah.push.registrationFailure.v1"))
    }

    func testOverlappingTokenCallbacksKeepNewestResultInEitherCompletionOrder() async throws {
        for olderFinishesFirst in [true, false] {
            let defaults = try isolatedDefaults()
            let (starts, signal) = AsyncStream<CheckedContinuation<String, Error>>.makeStream()
            var iterator = starts.makeAsyncIterator()
            var services = offlineServices()
            services.register = { _ in
                try await withCheckedThrowingContinuation { signal.yield($0) }
            }
            services.cachedKey = { "new-key" }
            let coordinator = Coordinator(defaults: defaults, services: services)
            let older = Task { await coordinator.handleAPNsDeviceToken(Data([1])) }
            let first = await iterator.next()!
            let newer = Task { await coordinator.handleAPNsDeviceToken(Data([2])) }
            let second = await iterator.next()!
            if olderFinishesFirst {
                first.resume(throwing: RegistrationError.server(401))
                await older.value
                XCTAssertTrue(coordinator.isRegistering)
                XCTAssertNil(coordinator.lastFailure)
            }
            second.resume(returning: "new-key")
            await newer.value
            if !olderFinishesFirst {
                first.resume(throwing: RegistrationError.server(401))
                await older.value
            }
            XCTAssertFalse(coordinator.isRegistering)
            XCTAssertEqual(coordinator.deviceKey, "new-key")
            XCTAssertNil(coordinator.lastFailure)
            XCTAssertNil(defaults.object(forKey: "itorah.push.registrationFailure.v1"))
        }
    }

    func testPairingFailureRecordsFinalStatusAndPairedSuccessClearsIt() async throws {
        let defaults = try isolatedDefaults()
        var services = offlineServices()
        services.register = { _ in throw RegistrationError.server(503) }
        services.pair = { _ in throw RegistrationError.server(401) }
        let coordinator = Coordinator(defaults: defaults, services: services)
        await coordinator.registerDeviceToken("test-token")
        XCTAssertEqual(coordinator.lastFailure, .init(.registrationServer, .http, at: start, httpStatus: 401))
        services.pair = { _ in .paired(deviceKey: "paired-key") }
        services.cachedKey = { "paired-key" }
        let restored = Coordinator(defaults: defaults, services: services)
        await restored.registerDeviceToken("test-token")
        XCTAssertEqual(restored.deviceKey, "paired-key")
        XCTAssertNil(restored.lastFailure)
        XCTAssertNil(defaults.object(forKey: "itorah.push.registrationFailure.v1"))
    }

    func testPairingFallbackRemainsPendingWithoutAutomaticRetry() async throws {
        let defaults = try isolatedDefaults()
        for error in [RegistrationError.unsupported, .server(403), .server(503)] {
            var services = offlineServices()
            services.register = { _ in throw error }
            services.pair = { _ in .pending(code: "test-code", expiresIn: 900) }
            let coordinator = Coordinator(defaults: defaults, services: services)
            await coordinator.registerDeviceToken("test-token")
            await coordinator.refreshRegistration(onLaunch: true)
            await coordinator.refreshRegistration()
            XCTAssertEqual(coordinator.pairingCode, "test-code")
            XCTAssertNil(coordinator.lastFailure)
        }
    }

    func testMainAppAloneDeclaresProductionAppAttest() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let key = "com.apple.developer.devicecheck.appattest-environment"
        let main = "PublicSettings/iTorahSettings.entitlements"
        try XCTSkipUnless(FileManager.default.isReadableFile(atPath: #filePath),
                          "Source files unavailable on this device. The pre-build gate also checks these files.")
        for path in [main, "Examples/SharingPeer/SharingPeer.entitlements",
                     "iTorahSettingsWidgets/iTorahSettingsWidgets.entitlements",
                     "iTorahSettingsNotificationService/iTorahSettingsNotificationService.entitlements"] {
            let data = try Data(contentsOf: root.appendingPathComponent(path))
            let plist = try PropertyListSerialization.propertyList(from: data, format: nil)
            let entitlements = try XCTUnwrap(plist as? [String: Any])
            if path == main {
                XCTAssertEqual(entitlements[key] as? String, "production")
            } else {
                XCTAssertNil(entitlements[key], path)
            }
        }
    }
}
