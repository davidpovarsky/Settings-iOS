import SwiftUI

@main
struct PublicSettingsApp: App {
    @StateObject private var model = SettingsModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            root
                .environmentObject(model)
                .onAppear { model.refresh() }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { model.refresh() }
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
