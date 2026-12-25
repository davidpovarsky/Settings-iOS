import iTorahAccountKit
import iTorahConduitKit
import SwiftUI

@main
struct PublicSettingsApp: App {
    @UIApplicationDelegateAdaptor(ITorahAppDelegate.self) private var appDelegate
    @StateObject private var model = SettingsModel()
    @StateObject private var pushSMCP = ITorahPushSMCPCoordinator.shared
    @Environment(\.scenePhase) private var scenePhase

    init() { AppOpening.shared.install(.signedIn) }

    var body: some Scene {
        WindowGroup {
            root
                .environmentObject(model)
                .environmentObject(pushSMCP)
                .onAppear {
                    model.refresh()
                    pushSMCP.bootstrap()
                    ITorahConduitSyncEngine.shared.configure {
                        ITorahAccountStore.shared.activeSession?.sessionToken
                    }
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        model.refresh()
                        pushSMCP.refreshOnForeground()
                        ITorahConduitSyncEngine.shared.reconcileBackgroundLocation()
                    }
                }
        }
    }

    @ViewBuilder private var root: some View {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--ui-parity-reference") {
            OriginalComponentReferenceView()
        } else if ProcessInfo.processInfo.arguments.contains("--ui-parity-current") {
            CurrentComponentReferenceView()
        } else if let probe = SharingProbeRequest.fromArguments() {
            SharingProbeView(request: probe)
        } else if let index = ProcessInfo.processInfo.arguments.firstIndex(of: "--screen"),
                  ProcessInfo.processInfo.arguments.indices.contains(index + 1),
                  let route = SettingsRoute(rawValue: ProcessInfo.processInfo.arguments[index + 1]) {
            NavigationStack { SettingsDestination(route: route) }
        } else {
            ContentView()
        }
        #else
        ContentView()
        #endif
    }
}
