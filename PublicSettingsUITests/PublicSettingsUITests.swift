import XCTest

final class PublicSettingsUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    func testNativeNavigationAndProviderEditor() {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        attach(app, "public-main-iphone-en")
        let ai = app.buttons["route.ai"]
        XCTAssertTrue(ai.waitForExistence(timeout: 8))
        ai.tap()
        let provider = app.buttons["provider.openai"]
        XCTAssertTrue(provider.waitForExistence(timeout: 5))
        provider.tap()
        XCTAssertTrue(app.buttons["credential.add"].waitForExistence(timeout: 5))
        app.buttons["credential.add"].tap()
        XCTAssertTrue(app.secureTextFields.firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["credential.save"].isEnabled)
        attach(app, "provider-empty-editor")
    }

    func testIndependentOriginalAndCurrentComponentsNavigate() {
        let app = XCUIApplication()
        for flag in ["--ui-parity-reference", "--ui-parity-current"] {
            app.launchArguments = [flag, "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
            app.launch()
            let link = app.buttons["parity.link"]
            XCTAssertTrue(link.waitForExistence(timeout: 8))
            attach(app, flag)
            link.tap()
            XCTAssertTrue(app.staticTexts["parity.destination"].waitForExistence(timeout: 5))
        }
    }

    func testTwoSeparateAppsExchangeSharedKeychainAndContainerData() {
        let nonce = UUID().uuidString
        let app = XCUIApplication()
        let peer = XCUIApplication(bundleIdentifier: "com.itorah.settings.qa.peer")
        app.launchArguments = ["--sharing-write", nonce]
        app.launch()
        assertLabel(app.staticTexts["sharing.result"], equals: "write-passed")
        app.terminate()
        peer.launchArguments = ["--sharing-reply", nonce]
        peer.launch()
        assertLabel(peer.staticTexts["sharing.peer.result"], equals: "peer-passed")
        peer.terminate()
        app.launchArguments = ["--sharing-verify", nonce]
        app.launch()
        assertLabel(app.staticTexts["sharing.result"], equals: "cross-app-passed")
        attach(app, "cross-app-verification")
        app.terminate()
        app.launchArguments = ["--sharing-cleanup", nonce]
        app.launch()
        assertLabel(app.staticTexts["sharing.result"], equals: "cleanup-passed")
    }

    func testHebrewRTLAndAccessibilityText() {
        let app = XCUIApplication()
        app.launchArguments = ["--screen", "security", "-AppleLanguages", "(he)", "-AppleLocale", "he_IL",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        XCTAssertTrue(app.otherElements["screen.security"].waitForExistence(timeout: 8)
                      || app.collectionViews["screen.security"].exists)
        let authentication = app.staticTexts["אימות זהות"]
        if !authentication.exists { app.swipeUp() }
        XCTAssertTrue(authentication.exists)
        attach(app, "hebrew-accessibility-security")
    }

    func testHebrewAccessibilityComponentParity() {
        let app = XCUIApplication()
        for flag in ["--ui-parity-reference", "--ui-parity-current"] {
            app.launchArguments = [flag, "-AppleLanguages", "(he)", "-AppleLocale", "he_IL",
                                   "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
            app.launch()
            XCTAssertTrue(app.buttons["parity.link"].waitForExistence(timeout: 8))
            attach(app, "hebrew-accessibility-\(flag)")
        }
    }

    func testHebrewTabletSidebarAndComponentParity() {
        let app = XCUIApplication()
        for flag in ["--ui-parity-reference", "--ui-parity-current"] {
            app.launchArguments = [flag, "-AppleLanguages", "(he)", "-AppleLocale", "he_IL"]
            app.launch()
            XCTAssertTrue(app.buttons["parity.link"].waitForExistence(timeout: 8))
            attach(app, "tablet-hebrew-\(flag)")
        }
        app.launchArguments = ["-AppleLanguages", "(he)", "-AppleLocale", "he_IL"]
        app.launch()
        let apps = app.buttons["route.apps"]
        XCTAssertTrue(apps.waitForExistence(timeout: 8))
        attach(app, "tablet-hebrew-main")
        apps.tap()
        XCTAssertTrue(app.buttons["app.hanlin"].waitForExistence(timeout: 5))
        attach(app, "tablet-hebrew-apps-selection")
    }

    private func assertLabel(_ element: XCUIElement, equals expected: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 8), file: file, line: line)
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", expected), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 8), .completed,
                       "Expected \(expected); got \(element.label)", file: file, line: line)
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
