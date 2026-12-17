import BarkNotificationProcessors
import BarkPushEngine
import Foundation
import iTorahAccountKit
import iTorahShortcutsKit
import SwiftUI
import UIKit
import UserNotifications

@MainActor
final class ITorahPushSMCPCoordinator: NSObject, ObservableObject {
    static let shared = ITorahPushSMCPCoordinator()

    @Published private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined
    @Published private(set) var deviceKey: String?
    @Published private(set) var pairingCode: String?
    @Published private(set) var lastError: String?
    @Published private(set) var isRegistering = false
    private(set) var registrationTimedOut = false
    private var apnsTimeout: Task<Void, Never>?
    private var pairingInProgress = false

    private func requestAPNs() {
        guard !isRegistering else { return }
        isRegistering = true
        lastError = nil
        registrationTimedOut = false
        apnsTimeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(30)) } catch { return }
            guard let self, !Task.isCancelled else { return }
            self.handleAPNsRegistrationFailure(URLError(.timedOut))
        }
        UIApplication.shared.registerForRemoteNotifications()
    }

    private var bootstrapped = false
    private var darwinObserverInstalled = false

    var accountStore: ITorahAccountStore { ITorahAccountStore.shared }
    var accountConnected: Bool { accountStore.isSignedIn }
    var connectedAccountName: String? { accountStore.activeAccount?.displayName }

    var statusBadge: String {
        if deviceKey != nil {
            return accountStore.activeSession?.pushLinked == true ? "Connected" : "Push Ready"
        }
        if pairingCode != nil {
            return "Pairing Pending"
        }
        if isRegistering { return "Registering" }
        return lastError == nil ? "Off" : "Unavailable"
    }

    static var connectBaseURL: URL {
        if let configured = Bundle.main.infoDictionary?["iTorahConnectBaseURL"] as? String,
           let url = URL(string: configured),
           url.scheme == "https" {
            return url
        }
        return URL(string: "https://mcp.itorah.pp.ua/connect")!
    }

    static func buildConnectURL(
        pushKey: String?,
        app: String = "smcp",
        mode: String? = nil,
        bundleID: String = ITorahPairingClient.bundleIdentifier
    ) -> URL? {
        var components = URLComponents(url: connectBaseURL, resolvingAgainstBaseURL: false)
        var items = [
            URLQueryItem(name: "app", value: app),
            URLQueryItem(name: "bundle_id", value: bundleID),
            URLQueryItem(name: "redirect_uri", value: "itorahsettings://oauth/callback"),
        ]
        if let mode, mode == "signup" || mode == "signin" {
            items.append(URLQueryItem(name: "mode", value: mode))
        }
        if let pushKey, pushKey.range(of: "^[a-f0-9]{64}$", options: .regularExpression) != nil {
            items.append(URLQueryItem(name: "push_key", value: pushKey))
        }
        components?.queryItems = items
        return components?.url
    }

    func bootstrap() {
        guard !bootstrapped else { return }
        bootstrapped = true
        deviceKey = ITorahPairingClient.cachedDeviceKey()
        accountStore.setPushKeyProvider { [weak self] in
            self?.deviceKey ?? ITorahPairingClient.cachedDeviceKey()
        }
        accountStore.setSMCPTriggerHandler {
            try await ITorahPushSMCPCoordinator.shared.triggerSMCPViaSilentNotification()
        }
        installDarwinBridgeObserver()
        Task {
            await ITorahBridgeRelay.shared.configureHostSubmitHandler { draft in
                try await iTorahHostBridge.submit(draft)
            }
            await refreshState()
            if lastError == nil,
               [.authorized, .provisional, .ephemeral].contains(authorizationStatus) {
                requestAPNs()
            }
            await accountStore.refreshActiveProfile()
            if let key = deviceKey {
                await accountStore.linkPushKeyIfSignedIn(key)
            }
        }
    }

    func refreshOnForeground() {
        Task {
            await refreshState()
            if deviceKey == nil, pairingCode == nil, lastError == nil,
               [.authorized, .provisional, .ephemeral].contains(authorizationStatus) {
                requestAPNs()
            }
            await accountStore.refreshActiveProfile()
            if let key = deviceKey {
                await accountStore.linkPushKeyIfSignedIn(key)
            }
            await ITorahBridgeRelay.drainInbox()
        }
    }

    func refreshState() async {
        authorizationStatus = await iTorahBridge.shared.authorizationStatus()
        deviceKey = ITorahPairingClient.cachedDeviceKey()
    }

    func enablePushAndRegister() async {
        lastError = nil
        do {
            let granted = try await iTorahBridge.shared.requestAuthorization()
            authorizationStatus = await iTorahBridge.shared.authorizationStatus()
            guard granted else {
                lastError = NSLocalizedString("Notification permission was not granted.", comment: "")
                return
            }
            requestAPNs()
        } catch {
            lastError = Self.friendlyError(error)
        }
    }

    func handleAPNsDeviceToken(_ tokenData: Data) {
        apnsTimeout?.cancel()
        let hex = tokenData.map { String(format: "%02x", $0) }.joined()
        Task {
            await registerDeviceToken(hex)
        }
    }

    func handleAPNsRegistrationFailure(_ error: Error) {
        apnsTimeout?.cancel()
        guard !pairingInProgress else { return }
        registrationTimedOut = (error as? URLError)?.code == .timedOut
        isRegistering = false
        lastError = Self.friendlyError(error)
    }

    func registerDeviceToken(_ hexToken: String) async {
        isRegistering = true
        lastError = nil
        registrationTimedOut = false
        pairingInProgress = true
        defer { isRegistering = false; pairingInProgress = false }
        do {
            let key = try await ITorahPairingClient.registeredKey(token: hexToken)
            deviceKey = key
            pairingCode = nil
            await accountStore.linkPushKeyIfSignedIn(key)
            await ITorahBridgeRelay.drainInbox()
            await refreshState()
        } catch ITorahPairingClient.RegistrationError.unsupported {
            await fallbackPairingCodeRegistration(hexToken)
        } catch ITorahPairingClient.RegistrationError.server(let status) where status == 503 || status == 403 {
            await fallbackPairingCodeRegistration(hexToken)
        } catch {
            lastError = Self.friendlyError(error)
        }
    }

    private func fallbackPairingCodeRegistration(_ hexToken: String) async {
        do {
            switch try await ITorahPairingClient.registerWithPairingCode(token: hexToken) {
            case .paired(let key):
                deviceKey = key
                pairingCode = nil
                await accountStore.linkPushKeyIfSignedIn(key)
            case .pending(let code, _):
                pairingCode = code
            }
            await refreshState()
        } catch {
            lastError = Self.friendlyError(error)
        }
    }

    func handleRemoteNotification(_ userInfo: [AnyHashable: Any]) async -> UIBackgroundFetchResult {
        if let del = userInfo["delete"] as? String, del == "1",
           let targetID = userInfo["id"] as? String, !targetID.isEmpty {
            UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [targetID])
            return .newData
        }
        guard ITorahBridgeRelay.persistIncoming(from: userInfo) != nil else {
            return .noData
        }
        await ITorahBridgeRelay.drainInbox()
        await refreshState()
        return .newData
    }

    /// Fires a silent local notification via `iTorahShortcutsKit` (`iTorahHostBridge.submit`)
    /// with `.silent` delivery so the iOS `WFNotificationTrigger` automation on `iTorah SMCP`
    /// runs silently in the background without ever opening Apple's Shortcuts app.
    func triggerSMCPViaSilentNotification() async throws {
        var status = await iTorahBridge.shared.authorizationStatus()
        if status == .notDetermined {
            let granted = try await iTorahBridge.shared.requestAuthorization()
            status = await iTorahBridge.shared.authorizationStatus()
            authorizationStatus = status
            guard granted else {
                throw NSError(
                    domain: "ITorahSMCP",
                    code: 1,
                    userInfo: [NSLocalizedDescriptionKey: NSLocalizedString("Notification permission was not granted.", comment: "")]
                )
            }
            requestAPNs()
        }
        guard [.authorized, .provisional, .ephemeral].contains(status) else {
            throw NSError(
                domain: "ITorahSMCP",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: NSLocalizedString("Enable notifications for iTorah Account in Settings to trigger iTorah SMCP automatically.", comment: "")]
            )
        }

        let draft = BridgeSubmission(
            action: "smcp.sync",
            title: "SMCP: Sync",
            subtitle: "",
            body: "iTorah SMCP",
            agent: "iTorah",
            delivery: .silent,
            sound: false,
            delay: 0.25
        )
        let request = try await iTorahHostBridge.submit(draft)
        if let defaults = UserDefaults(suiteName: "group.com.itorah.shared") {
            defaults.set(request.id, forKey: "itorah.smcp.pendingLocalTriggerID")
        }
        await refreshState()
    }

    func syncPushToSignedInAccount() async {
        guard let key = deviceKey ?? ITorahPairingClient.cachedDeviceKey() else { return }
        await accountStore.linkPushKeyIfSignedIn(key)
        await refreshState()
    }

    static func friendlyError(_ error: Error) -> String {
        if let regError = error as? ITorahPairingClient.RegistrationError {
            switch regError {
            case .unsupported:
                return NSLocalizedString("Automatic App Attest registration is unavailable on this device.", comment: "")
            case .keychain:
                return NSLocalizedString("Unable to save device push credentials in Keychain.", comment: "")
            case .invalidResponse:
                return NSLocalizedString("Unexpected response from the iTorah Push server. Please retry.", comment: "")
            case .server(let code):
                let format = NSLocalizedString("The iTorah Push server returned an error (HTTP %d). Please retry.", comment: "")
                return String(format: format, code)
            }
        }
        return error.localizedDescription
    }

    private func installDarwinBridgeObserver() {
        guard !darwinObserverInstalled else { return }
        darwinObserverInstalled = true
        let name = ITorahBridgeRelay.darwinIncomingName as CFString
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            Unmanaged.passUnretained(self).toOpaque(),
            { _, _, _, _, _ in
                Task {
                    await ITorahBridgeRelay.drainInbox()
                    await ITorahPushSMCPCoordinator.shared.refreshState()
                }
            },
            name,
            nil,
            .deliverImmediately
        )
    }
}

final class ITorahAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        registerBarkNotificationCategories()
        installBarkNotificationSounds()
        Task { @MainActor in
            ITorahPushSMCPCoordinator.shared.bootstrap()
        }
        return true
    }

    private func registerBarkNotificationCategories() {
        let copyAction = UNNotificationAction(
            identifier: "copy",
            title: NSLocalizedString("Copy", comment: ""),
            options: []
        )
        let muteAction = UNNotificationAction(
            identifier: "mute",
            title: NSLocalizedString("Mute Group for 1 Hour", comment: ""),
            options: []
        )
        let category = UNNotificationCategory(
            identifier: "myNotificationCategory",
            actions: [copyAction, muteAction],
            intentIdentifiers: [],
            options: .customDismissAction
        )
        UNUserNotificationCenter.current().setNotificationCategories([category])
    }

    private func installBarkNotificationSounds() {
        Task.detached(priority: .utility) {
            BarkNotificationEngine.installBundledSoundsToSharedGroup(appGroupFallback: "group.com.itorah.shared")
            guard let sharedSounds = BarkSharedGroup.containerURL(fallback: "group.com.itorah.shared")?
                    .appendingPathComponent("Library/Sounds", isDirectory: true),
                  let appLibrary = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first,
                  let files = try? FileManager.default.contentsOfDirectory(at: sharedSounds, includingPropertiesForKeys: nil) else {
                return
            }
            let appSounds = appLibrary.appendingPathComponent("Sounds", isDirectory: true)
            try? FileManager.default.createDirectory(at: appSounds, withIntermediateDirectories: true)
            for file in files where file.pathExtension.lowercased() == "caf" {
                let dest = appSounds.appendingPathComponent(file.lastPathComponent)
                if !FileManager.default.fileExists(atPath: dest.path) {
                    try? FileManager.default.copyItem(at: file, to: dest)
                }
            }
        }
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Task { @MainActor in
            ITorahPushSMCPCoordinator.shared.handleAPNsDeviceToken(deviceToken)
        }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        Task { @MainActor in
            ITorahPushSMCPCoordinator.shared.handleAPNsRegistrationFailure(error)
        }
    }

    func application(
        _ application: UIApplication,
        didReceiveRemoteNotification userInfo: [AnyHashable: Any],
        fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void
    ) {
        Task { @MainActor in
            let result = await ITorahPushSMCPCoordinator.shared.handleRemoteNotification(userInfo)
            completionHandler(result)
        }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        if let options = await iTorahBridge.shared.presentationOptions(for: notification) {
            return options
        }
        return [.banner, .list, .sound, .badge]
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        guard response.actionIdentifier != UNNotificationDismissActionIdentifier else { return }
        let content = response.notification.request.content
        let userInfo = content.userInfo

        switch response.actionIdentifier {
        case "copy":
            if let copyText = userInfo["copy"] as? String, !copyText.isEmpty {
                await MainActor.run { UIPasteboard.general.string = copyText }
            } else {
                var parts: [String] = []
                if !content.title.isEmpty { parts.append(content.title) }
                if !content.subtitle.isEmpty { parts.append(content.subtitle) }
                if !content.body.isEmpty { parts.append(content.body) }
                if let urlStr = userInfo["url"] as? String, !urlStr.isEmpty { parts.append(urlStr) }
                let joined = parts.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                if !joined.isEmpty {
                    await MainActor.run { UIPasteboard.general.string = joined }
                }
            }
            return
        case "mute":
            let group = content.threadIdentifier
            BarkGroupMuteStore.mute(group: group, duration: 3600, appGroupFallback: "group.com.itorah.shared")
            return
        default:
            break
        }

        if let action = userInfo["action"] as? String, action == "none" {
            return
        }
        if let rawURL = userInfo["url"] as? String,
           let targetURL = URL(string: rawURL.trimmingCharacters(in: .whitespacesAndNewlines)),
           let scheme = targetURL.scheme?.lowercased(),
           ["https", "http", "shortcuts", "itorahsettings"].contains(scheme) {
            await MainActor.run {
                UIApplication.shared.open(targetURL)
            }
        }
    }
}
