import AuthenticationServices
import BarkPushEngine
import Foundation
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
    @Published private(set) var isConnectingAccount = false
    @Published private(set) var accountConnected = false
    @Published private(set) var diagnostics: [String] = []

    private var bootstrapped = false
    private var darwinObserverInstalled = false
    private var authSession: ASWebAuthenticationSession?

    var statusBadge: String {
        if deviceKey != nil {
            return accountConnected ? "Connected" : "Push Ready"
        }
        if pairingCode != nil {
            return "Pairing Pending"
        }
        return authorizationStatus == .authorized ? "Registering" : "Off"
    }

    static var connectBaseURL: URL {
        if let configured = Bundle.main.infoDictionary?["iTorahConnectBaseURL"] as? String,
           let url = URL(string: configured),
           url.scheme == "https" {
            return url
        }
        return URL(string: "https://api.itorah.pp.ua/connect")!
    }

    static func buildConnectURL(pushKey: String?, bundleID: String = ITorahPairingClient.bundleIdentifier) -> URL? {
        var components = URLComponents(url: connectBaseURL, resolvingAgainstBaseURL: false)
        var items = [
            URLQueryItem(name: "app", value: "smcp"),
            URLQueryItem(name: "bundle_id", value: bundleID),
            URLQueryItem(name: "redirect_uri", value: "itorahsettings://oauth/callback"),
        ]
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
        installDarwinBridgeObserver()
        Task {
            await ITorahBridgeRelay.shared.configureHostSubmitHandler { draft in
                try await iTorahHostBridge.submit(draft)
            }
            await refreshState()
            if authorizationStatus == .authorized || authorizationStatus == .provisional {
                UIApplication.shared.registerForRemoteNotifications()
            }
        }
    }

    func refreshOnForeground() {
        Task {
            await refreshState()
            await ITorahBridgeRelay.drainInbox()
        }
    }

    func refreshState() async {
        authorizationStatus = await iTorahBridge.shared.authorizationStatus()
        deviceKey = ITorahPairingClient.cachedDeviceKey()
        if let logs = try? await iTorahBridge.shared.logs() {
            diagnostics = logs.suffix(12).map { "\($0.message)" }
        }
    }

    func enablePushAndRegister() async {
        lastError = nil
        do {
            let granted = try await iTorahBridge.shared.requestAuthorization()
            authorizationStatus = await iTorahBridge.shared.authorizationStatus()
            guard granted else {
                lastError = "Notification permission was not granted."
                return
            }
            isRegistering = true
            UIApplication.shared.registerForRemoteNotifications()
        } catch {
            lastError = error.localizedDescription
        }
    }

    func handleAPNsDeviceToken(_ tokenData: Data) {
        let hex = tokenData.map { String(format: "%02x", $0) }.joined()
        Task {
            await registerDeviceToken(hex)
        }
    }

    func handleAPNsRegistrationFailure(_ error: Error) {
        isRegistering = false
        lastError = error.localizedDescription
    }

    func registerDeviceToken(_ hexToken: String) async {
        isRegistering = true
        lastError = nil
        defer { isRegistering = false }
        do {
            let key = try await ITorahPairingClient.registeredKey(token: hexToken)
            deviceKey = key
            pairingCode = nil
            await ITorahBridgeRelay.drainInbox()
            await refreshState()
        } catch ITorahPairingClient.RegistrationError.unsupported {
            await fallbackPairingCodeRegistration(hexToken)
        } catch ITorahPairingClient.RegistrationError.server(let status) where status == 503 || status == 403 {
            await fallbackPairingCodeRegistration(hexToken)
        } catch {
            lastError = error.localizedDescription
        }
    }

    private func fallbackPairingCodeRegistration(_ hexToken: String) async {
        do {
            switch try await ITorahPairingClient.registerWithPairingCode(token: hexToken) {
            case .paired(let key):
                deviceKey = key
                pairingCode = nil
            case .pending(let code, _):
                pairingCode = code
            }
            await refreshState()
        } catch {
            lastError = error.localizedDescription
        }
    }

    func handleRemoteNotification(_ userInfo: [AnyHashable: Any]) async -> UIBackgroundFetchResult {
        guard ITorahBridgeRelay.persistIncoming(from: userInfo) != nil else {
            return .noData
        }
        await ITorahBridgeRelay.drainInbox()
        await refreshState()
        return .newData
    }

    func startZeroCopyAccountConnect() {
        guard let url = Self.buildConnectURL(pushKey: deviceKey) else {
            lastError = "Invalid iTorah connect URL."
            return
        }
        isConnectingAccount = true
        lastError = nil
        let session = ASWebAuthenticationSession(
            url: url,
            callbackURLScheme: "itorahsettings"
        ) { [weak self] callbackURL, error in
            Task { @MainActor in
                guard let self else { return }
                self.isConnectingAccount = false
                self.authSession = nil
                if let error {
                    let nsError = error as NSError
                    if nsError.domain == ASWebAuthenticationSessionErrorDomain,
                       nsError.code == ASWebAuthenticationSessionError.canceledLogin.rawValue {
                        return
                    }
                    self.lastError = error.localizedDescription
                    return
                }
                if callbackURL != nil {
                    self.accountConnected = true
                    await ITorahBridgeRelay.drainInbox()
                    await self.refreshState()
                }
            }
        }
        session.presentationContextProvider = self
        session.prefersEphemeralWebBrowserSession = false
        authSession = session
        session.start()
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

extension ITorahPushSMCPCoordinator: ASWebAuthenticationPresentationContextProviding {
    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            if let keyWindow = scenes.flatMap(\.windows).first(where: \.isKeyWindow) {
                return keyWindow
            }
            if let window = scenes.first?.windows.first {
                return window
            }
            return ASPresentationAnchor()
        }
    }
}

final class ITorahAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        Task { @MainActor in
            ITorahPushSMCPCoordinator.shared.bootstrap()
        }
        return true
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
        return [.banner, .sound, .badge]
    }
}
