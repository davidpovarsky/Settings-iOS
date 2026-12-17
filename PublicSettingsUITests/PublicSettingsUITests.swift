import XCTest

final class PublicSettingsUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    func testSupportPreviewWithoutTechnicalRoute() {
        let app = XCUIApplication()
        app.launch()
        let general = app.buttons["route.general"]
        XCTAssertTrue(general.waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["route.diagnostics"].exists)
        general.tap()
        let report = app.buttons["settings.supportReport"]
        XCTAssertTrue(report.waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["settings.version"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["screen.diagnostics"].exists)
        report.tap()
        let json = app.staticTexts["host_diagnostics_json"]
        let share = app.buttons["host_diagnostics_share"]
        XCTAssertTrue(json.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["host_diagnostics_preview"].exists)
        XCTAssertFalse(app.staticTexts["host_diagnostics_unavailable"].exists)
        XCTAssertTrue(share.waitForExistence(timeout: 3))
        XCTAssertTrue(share.isEnabled)
        attach(app, "account-direct-report")
        app.buttons["host_diagnostics_cancel"].tap()
        XCTAssertTrue(report.waitForExistence(timeout: 5))
        XCTAssertTrue(report.isHittable)
        XCTAssertFalse(json.exists)
        XCTAssertFalse(share.exists)
    }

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

    /// Run on the dedicated fresh simulator with no existing OpenAI account.
    func testBackgroundingCancelsPendingCredentialSave() {
        let app = XCUIApplication()
        app.launchArguments = ["--screen", "ai", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let provider = app.buttons["provider.openai"]
        XCTAssertTrue(provider.waitForExistence(timeout: 8))
        provider.tap()
        app.buttons["credential.add"].tap()
        let secret = app.secureTextFields["credential.secret"]
        XCTAssertTrue(secret.waitForExistence(timeout: 5))
        secret.tap()
        secret.typeText("synthetic-ui-authentication-probe")
        app.buttons["credential.save"].tap()
        let approve = app.buttons["credential.approveEndpoint"].firstMatch
        XCTAssertTrue(approve.waitForExistence(timeout: 5))
        approve.tap()
        XCUIDevice.shared.press(.home)
        app.activate()
        let save = app.buttons["credential.save"]
        XCTAssertTrue(save.waitForExistence(timeout: 8))
        let disabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == false"), object: save)
        XCTAssertEqual(XCTWaiter.wait(for: [disabled], timeout: 8), .completed)
        if app.alerts.buttons["OK"].exists { app.alerts.buttons["OK"].tap() }
        attach(app, "background-cancelled-credential-save")
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Not Configured"].exists)
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "account.")).count, 0)
    }

    func testTwoSeparateAppsExchangeSharedKeychainAndContainerData() {
        let nonce = UUID().uuidString
        let app = XCUIApplication()
        let peer = XCUIApplication(bundleIdentifier: "com.itorah.settings.qa.peer")
        addTeardownBlock {
            peer.terminate()
            app.terminate()
            app.launchArguments = ["--sharing-cleanup", nonce]
            app.launch()
        }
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

    func testHebrewTabletAppsHeaderIsBelowNavigationBar() {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(he)", "-AppleLocale", "he_IL"]
        app.launch()
        let apps = app.buttons["route.apps"]
        XCTAssertTrue(apps.waitForExistence(timeout: 8))
        apps.tap()
        let header = app.staticTexts["H"]
        XCTAssertTrue(header.waitForExistence(timeout: 5))
        let navigationBar = app.navigationBars["אפליקציות"]
        XCTAssertTrue(navigationBar.exists)
        XCTAssertGreaterThanOrEqual(header.frame.minY, navigationBar.frame.maxY)
        attach(app, "tablet-hebrew-apps-header-corrected")
    }

    func testITorahAccountRegistrationIsNotLive() {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let route = app.buttons["route.itorahAccount"]
        XCTAssertTrue(route.waitForExistence(timeout: 8))
        XCTAssertEqual(app.buttons.matching(identifier: "route.itorahAccount").count, 1)
        XCTAssertFalse(app.buttons["route.account"].exists)
        XCTAssertFalse(app.buttons["route.accounts"].exists)
        attach(app, "single-account-sidebar")
        route.tap()
        let create = app.buttons["itorah.account.create"]
        XCTAssertTrue(create.waitForExistence(timeout: 8))
        attach(app, "itorah-account-signed-out")
        create.tap()
        XCTAssertTrue(app.staticTexts["itorah.account.registrationUnavailable"].waitForExistence(timeout: 8)
                      || app.otherElements["itorah.account.registrationUnavailable"].exists)
        XCTAssertEqual(app.secureTextFields.count, 0)
        XCTAssertEqual(app.textFields.count, 0)
        attach(app, "itorah-account-registration-gated")
        app.buttons["itorah.account.setup.close"].tap()
        XCTAssertTrue(create.waitForExistence(timeout: 5))
    }

    func testITorahAccountProviderManagementIsNested() {
        let app = XCUIApplication()
        app.launchArguments = ["--screen", "itorahAccount", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let providers = app.buttons["itorah.account.providerAccounts"]
        if !providers.isHittable { app.swipeUp() }
        XCTAssertTrue(providers.waitForExistence(timeout: 8))
        XCTAssertTrue(providers.isHittable)
        providers.tap()
        let sharedStorage = app.staticTexts["Shared Storage"]
        XCTAssertTrue(sharedStorage.waitForExistence(timeout: 8))
        attach(app, "nested-service-accounts")
    }

    func testITorahAccountLocalFixtureLifecycle() {
        let app = XCUIApplication()
        app.launchArguments = ["--screen", "itorahAccount", "--itorah-account-fixture",
                               "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let create = app.buttons["itorah.account.create"]
        XCTAssertTrue(create.waitForExistence(timeout: 8))
        create.tap()
        let name = app.textFields["itorah.account.fixture.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        let next = app.buttons["itorah.account.fixture.continue"]
        XCTAssertFalse(next.isEnabled)
        name.tap()
        name.typeText("iTorah QA")
        XCTAssertTrue(next.isEnabled)
        XCTAssertTrue(next.isHittable)
        attach(app, "itorah-account-before-confirmation")
        next.tap()
        let closed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.textFields["itorah.account.fixture.name"])
        let result = XCTWaiter.wait(for: [closed], timeout: 10)
        attach(app, "itorah-account-after-confirmation")
        XCTAssertEqual(result, .completed, "The setup sheet should dismiss on confirmation.")
        XCTAssertTrue(app.staticTexts["itorah.account.name"].waitForExistence(timeout: 8))
        XCTAssertEqual(app.staticTexts["itorah.account.name"].label, "iTorah QA")
        attach(app, "itorah-account-local-fixture")
        let plans = app.buttons["itorah.account.subscriptions"]
        if !plans.isHittable { app.swipeUp() }
        plans.tap()
        XCTAssertTrue(app.staticTexts["iTorah Plus"].waitForExistence(timeout: 5))
        attach(app, "itorah-account-sample-subscription")
    }

    func testITorahAccountHebrewEntry() {
        let app = XCUIApplication()
        app.launchArguments = ["--screen", "itorahAccount", "-AppleLanguages", "(he)", "-AppleLocale", "he_IL"]
        app.launch()
        XCTAssertTrue(app.buttons["itorah.account.create"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["חשבון iTorah"].exists)
        attach(app, "itorah-account-hebrew")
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
