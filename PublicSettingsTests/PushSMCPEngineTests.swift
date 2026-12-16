import BarkNotificationProcessors
import BarkPushEngine
import iTorahAccountKit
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
}
