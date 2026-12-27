import BarkNotificationProcessors
import BarkPushEngine
import Combine
import DeviceCheck
import Foundation
import iTorahAccountKit
import iTorahShortcutsKit
import SwiftUI
import UIKit
import UserNotifications

struct PushRegistrationFailure: Codable, Equatable {
    enum Stage: String, Codable {
        case permission, apnsToken, attestation, registrationServer, accountLink
    }

    enum Code: String, Codable {
        case denied, timedOut, network, unsupported, deviceCheck, keychain
        case invalidResponse, http, linkUnconfirmed, linkRetryUnconfirmed, unknown
    }

    let stage: Stage
    let code: Code
    let timestamp: Date
    let dcErrorCode: Int?
    let httpStatus: Int?

    init(_ stage: Stage, _ code: Code, at timestamp: Date, dcErrorCode: Int? = nil, httpStatus: Int? = nil) {
        self.stage = stage
        self.code = code
        self.timestamp = timestamp
        self.dcErrorCode = dcErrorCode
        self.httpStatus = httpStatus
    }

    static func classify(_ error: Error, during stage: Stage, at time: Date) -> Self {
        // Only the domain and numeric code are safe. Even localized descriptions can contain request data.
        let nsError = error as NSError
        if nsError.domain == DCError.errorDomain {
            return Self(.attestation, .deviceCheck, at: time, dcErrorCode: nsError.code)
        }
        if let registration = error as? ITorahPairingClient.RegistrationError {
            switch registration {
            case .unsupported: return Self(.attestation, .unsupported, at: time)
            case .keychain: return Self(stage, .keychain, at: time)
            case .invalidResponse: return Self(stage, .invalidResponse, at: time)
            case .server(let status): return Self(stage, .http, at: time, httpStatus: status)
            }
        }
        if let urlError = error as? URLError {
            switch urlError.code {
            case .timedOut:
                return Self(stage, .timedOut, at: time)
            case .notConnectedToInternet, .networkConnectionLost, .cannotConnectToHost,
                 .cannotFindHost, .dnsLookupFailed, .dataNotAllowed, .internationalRoamingOff:
                return Self(stage, .network, at: time)
            default: break
            }
        }
        return Self(stage, error is DecodingError ? .invalidResponse : .unknown, at: time)
    }

    var message: String {
        switch code {
        case .denied:
            return NSLocalizedString("Notification permission was not granted.", comment: "")
        case .unsupported:
            return NSLocalizedString("Automatic App Attest registration is unavailable on this device.", comment: "")
        case .keychain:
            return NSLocalizedString("Unable to save device push credentials in Keychain.", comment: "")
        case .invalidResponse:
            return NSLocalizedString("Unexpected response from the iTorah Push server. Please retry.", comment: "")
        case .http:
            guard let status = httpStatus else { return code.rawValue }
            let format = NSLocalizedString("The iTorah Push server returned an error (HTTP %d). Please retry.", comment: "")
            return String(format: format, status)
        default:
            return code.rawValue
        }
    }

    /// Closed values only, short enough to read aloud: "attestation-deviceCheck-3".
    var displayCode: String {
        ([stage.rawValue, code.rawValue] + [dcErrorCode ?? httpStatus].compactMap { $0.map(String.init) })
            .joined(separator: "-")
    }

    func canRetry(at now: Date) -> Bool {
        guard now.timeIntervalSince(timestamp) >= 60 else { return false }
        switch code {
        case .timedOut, .network, .linkUnconfirmed:
            return true
        case .deviceCheck:
            return dcErrorCode == DCError.Code.serverUnavailable.rawValue
        case .http:
            guard let status = httpStatus else { return false }
            return status == 408 || status == 429 || (500...599).contains(status)
        default:
            return false
        }
    }
}

@MainActor
final class ITorahPushSMCPCoordinator: NSObject, ObservableObject {
    static let shared = ITorahPushSMCPCoordinator()

    struct Services {
        var now: () -> Date = Date.init
        var authorization: @MainActor () async -> UNAuthorizationStatus = { await iTorahBridge.shared.authorizationStatus() }
        var requestPermission: @MainActor () async throws -> Bool = { try await iTorahBridge.shared.requestAuthorization() }
        var requestToken: @MainActor () -> Void = { UIApplication.shared.registerForRemoteNotifications() }
        var cachedKey: () -> String? = { ITorahPairingClient.cachedDeviceKey() }
        var register: @MainActor (String) async throws -> String = { try await ITorahPairingClient.registeredKey(token: $0) }
        var pair: @MainActor (String) async throws -> ITorahPairingClient.PairingCodeResult = {
            try await ITorahPairingClient.registerWithPairingCode(token: $0)
        }
        var refreshProfile: @MainActor () async -> Void = { await ITorahAccountStore.shared.refreshActiveProfile() }
        var observeAccount: @MainActor (@escaping (String?, Bool) -> Void) -> AnyCancellable = { update in
            ITorahAccountStore.shared.$activeSession.sink { session in
                update(session?.account.subject, session?.pushLinked == true)
            }
        }
        var link: @MainActor (String) async -> Bool? = { key in
            let store = ITorahAccountStore.shared
            guard let subject = store.activeAccount?.subject else { return nil }
            await store.linkPushKeyIfSignedIn(key)
            // AccountKit swallows transport failures. Only report the observable state of the same account.
            guard store.activeAccount?.subject == subject else { return nil }
            return store.activeSession?.pushLinked
        }
        var drainInbox: @MainActor () async -> Void = { await ITorahBridgeRelay.drainInbox() }
    }

    private let services: Services
    private let defaults: UserDefaults
    private static let failureKey = "itorah.push.registrationFailure.v1"

    @Published private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined
    @Published private(set) var deviceKey: String?
    @Published private(set) var pairingCode: String?
    @Published private(set) var lastFailure: PushRegistrationFailure?
    @Published private(set) var lastError: String?
    @Published private(set) var isRegistering = false
    var registrationTimedOut: Bool {
        !isRegistering && lastFailure?.stage == .apnsToken && lastFailure?.code == .timedOut
    }
    private var apnsTimeout: Task<Void, Never>?
    private var registrationID: UUID?
    private var linkID: UUID?
    private var accountObservation: AnyCancellable?
    private var accountSubject: String?
    private var pushLinked = false

    init(defaults: UserDefaults = .standard, services: Services = Services()) {
        self.defaults = defaults
        self.services = services
        super.init()
        if let data = defaults.data(forKey: Self.failureKey),
           let failure = try? JSONDecoder().decode(PushRegistrationFailure.self, from: data) {
            if failure.stage == .accountLink {
                defaults.removeObject(forKey: Self.failureKey)
            } else {
                lastFailure = failure
                lastError = failure.message
            }
        }
        accountObservation = services.observeAccount { [weak self] subject, linked in
            guard let self else { return }
            if subject != self.accountSubject || subject == nil || linked {
                self.linkID = nil
                if self.lastFailure?.stage == .accountLink { self.clearFailure() }
            }
            self.accountSubject = subject
            self.pushLinked = linked
        }
    }

    private func record(_ failure: PushRegistrationFailure) {
        lastFailure = failure
        lastError = failure.message
        defaults.set(try? JSONEncoder().encode(failure), forKey: Self.failureKey)
    }

    private func record(_ error: Error, during stage: PushRegistrationFailure.Stage) {
        record(.classify(error, during: stage, at: services.now()))
    }

    private func clearFailure() {
        lastFailure = nil
        lastError = nil
        defaults.removeObject(forKey: Self.failureKey)
    }

    private func requestAPNs() {
        guard !isRegistering else { return }
        isRegistering = true
        lastError = nil
        apnsTimeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(30)) } catch { return }
            guard let self, !Task.isCancelled else { return }
            self.handleAPNsRegistrationFailure(URLError(.timedOut))
        }
        services.requestToken()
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
        deviceKey = services.cachedKey()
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
            await refreshRegistration(onLaunch: true)
        }
    }

    func refreshOnForeground() {
        Task {
            await refreshRegistration()
            await services.drainInbox()
        }
    }

    private func shouldRequestToken(onLaunch: Bool) -> Bool {
        guard !isRegistering, pairingCode == nil,
              [.authorized, .provisional, .ephemeral].contains(authorizationStatus) else { return false }
        if onLaunch { return true }
        guard let failure = lastFailure else { return deviceKey == nil }
        switch failure.stage {
        case .permission:
            return true // Authorization was granted in Settings.
        case .accountLink:
            return deviceKey == nil
        default:
            // An old cached key does not prove that renewal for the current APNs token succeeded.
            return failure.canRetry(at: services.now())
        }
    }

    func refreshRegistration(onLaunch: Bool = false) async {
        await refreshState()
        let requestingToken = shouldRequestToken(onLaunch: onLaunch)
        if requestingToken { requestAPNs() }
        await services.refreshProfile()
        guard !requestingToken, !isRegistering, linkID == nil, accountSubject != nil, !pushLinked,
              let key = deviceKey, pairingCode == nil else { return }
        if let failure = lastFailure {
            guard failure.stage == .accountLink, failure.canRetry(at: services.now()) else { return }
        }
        await linkAccount(key, retrying: lastFailure != nil)
    }

    func refreshState(forRegistration id: UUID? = nil) async {
        let status = await services.authorization()
        guard id == nil || id == registrationID else { return }
        authorizationStatus = status
        deviceKey = services.cachedKey()
    }

    private func requestPermission() async throws -> Bool {
        do {
            let granted = try await services.requestPermission()
            authorizationStatus = await services.authorization()
            if !granted {
                record(.init(.permission, .denied, at: services.now()))
            }
            return granted
        } catch {
            record(error, during: .permission)
            throw error
        }
    }

    func enablePushAndRegister() async {
        lastError = nil
        if (try? await requestPermission()) == true { requestAPNs() }
    }

    func handleAPNsDeviceToken(_ tokenData: Data) async {
        let hex = tokenData.map { String(format: "%02x", $0) }.joined()
        await registerDeviceToken(hex)
    }

    func handleAPNsRegistrationFailure(_ error: Error) {
        apnsTimeout?.cancel()
        guard registrationID == nil else { return }
        isRegistering = false
        record(error, during: .apnsToken)
    }

    func registerDeviceToken(_ hexToken: String) async {
        apnsTimeout?.cancel()
        let id = UUID()
        registrationID = id
        linkID = nil
        isRegistering = true
        lastError = nil
        defer {
            if registrationID == id {
                registrationID = nil
                isRegistering = false
            }
        }
        do {
            let key = try await services.register(hexToken)
            guard registrationID == id else { return }
            await acceptRegisteredKey(key)
            guard registrationID == id else { return }
            await services.drainInbox()
            await refreshState(forRegistration: id)
        } catch ITorahPairingClient.RegistrationError.unsupported {
            await fallbackPairingCodeRegistration(hexToken, id: id)
        } catch ITorahPairingClient.RegistrationError.server(let status) where status == 503 || status == 403 {
            await fallbackPairingCodeRegistration(hexToken, id: id)
        } catch {
            guard registrationID == id else { return }
            record(error, during: .registrationServer)
        }
    }

    private func fallbackPairingCodeRegistration(_ hexToken: String, id: UUID) async {
        guard registrationID == id else { return }
        do {
            let result = try await services.pair(hexToken)
            guard registrationID == id else { return }
            switch result {
            case .paired(let key):
                await acceptRegisteredKey(key)
            case .pending(let code, _):
                pairingCode = code
                clearFailure()
            }
            await refreshState(forRegistration: id)
        } catch {
            guard registrationID == id else { return }
            record(error, during: .registrationServer)
        }
    }

    private func acceptRegisteredKey(_ key: String) async {
        deviceKey = key
        pairingCode = nil
        clearFailure()
        await linkAccount(key)
    }

    private func linkAccount(_ key: String, retrying: Bool = false) async {
        let id = UUID()
        linkID = id
        defer { if linkID == id { linkID = nil } }
        guard let linked = await services.link(key), linkID == id, deviceKey == key,
              lastFailure == nil || lastFailure?.stage == .accountLink else { return }
        if !linked {
            // AccountKit doesn't distinguish temporary and permanent errors. Retry an unconfirmed link once.
            record(.init(.accountLink, retrying ? .linkRetryUnconfirmed : .linkUnconfirmed, at: services.now()))
        } else if lastFailure?.stage == .accountLink {
            clearFailure()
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
        var status = await services.authorization()
        if status == .notDetermined {
            let granted = try await requestPermission()
            status = authorizationStatus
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
        guard let key = deviceKey ?? services.cachedKey() else { return }
        deviceKey = key
        await linkAccount(key)
        await refreshState()
    }

    static func friendlyError(_ error: Error) -> String {
        PushRegistrationFailure.classify(error, during: .registrationServer, at: Date()).message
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
            await ITorahPushSMCPCoordinator.shared.handleAPNsDeviceToken(deviceToken)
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
