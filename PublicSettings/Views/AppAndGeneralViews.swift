import iTorahConduitKit
import SharedSettingsKit
import SwiftUI

struct AppsView: View {
    @EnvironmentObject private var model: SettingsModel
    @State private var searchText = ""

    private var filteredApps: [AppDescriptor] {
        model.apps.filter {
            searchText.isEmpty || $0.displayName.localizedStandardContains(searchText)
        }.sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
    }

    private var groupedApps: [String: [AppDescriptor]] {
        Dictionary(grouping: filteredApps) { String($0.displayName.prefix(1)).uppercased() }
    }

    var body: some View {
        CustomList(title: "Apps", topPadding: true) {
            if filteredApps.isEmpty {
                ContentUnavailableView.search(text: searchText)
                    .listRowBackground(Color.clear)
            }
            ForEach(groupedApps.keys.sorted(), id: \.self) { letter in
                Section(letter) {
                    ForEach(groupedApps[letter] ?? []) { app in
                        NavigationLink {
                            AppDetailView(app: app)
                        } label: {
                            Label {
                                LabeledContent {
                                    Text(LocalizedStringKey(model.appStatus(app)))
                                        .foregroundStyle(.placeholder)
                                } label: {
                                    Text(app.displayName)
                                }
                            } icon: {
                                AppBrandIconView(app: app)
                            }
                        }
                        .accessibilityIdentifier("app.\(app.id)")
                    }
                }
                .sectionIndexLabel(letter)
            }
        }
        .searchable(text: $searchText, placement: UIDevice.current.userInterfaceIdiom == .phone ? .automatic : .toolbar, prompt: Text("Search Apps"))
        .scrollIndicators(.hidden)
        .accessibilityIdentifier("screen.apps")
    }
}

struct AppDetailView: View {
    @EnvironmentObject private var model: SettingsModel
    let app: AppDescriptor

    private var providers: [ProviderDescriptor] {
        model.providers.filter { app.expectedProviders.contains($0.id) }
    }

    var body: some View {
        CustomList(title: app.displayName, topPadding: true) {
            Section {
                SLabel("Connection", icon: "network", status: model.appStatus(app))
                if let lastSeen = model.appLastSeen(app) {
                    LabeledContent("Last Seen") {
                        Text(lastSeen, format: .dateTime.day().month().year().hour().minute())
                    }
                }
            }
            if !providers.isEmpty {
                Section("Available Services") {
                    ForEach(providers) { provider in
                        NavigationLink {
                            ProviderDetailView(provider: provider)
                        } label: {
                            Label {
                                LabeledContent {
                                    Text(LocalizedStringKey(model.providerStatus(provider.id)))
                                        .foregroundStyle(.placeholder)
                                } label: {
                                    Text(provider.displayName)
                                }
                            } icon: {
                                ProviderBrandIconView(provider: provider)
                            }
                        }
                    }
                }
            }
            Section {
                SLink("AI Models & Providers", icon: "sparkles") { HanlinAIProvidersView() }
            }
        }
        .accessibilityIdentifier("screen.app.\(app.id)")
    }
}

struct GeneralSettingsView: View {
    @EnvironmentObject private var model: SettingsModel
    @Environment(\.openURL) private var openURL

    private var version: String {
        let info = Bundle.main.infoDictionary ?? [:]
        return "\(info["CFBundleShortVersionString"] as? String ?? "—") (\(info["CFBundleVersion"] as? String ?? "—"))"
    }

    var body: some View {
        CustomList(title: "General", topPadding: true) {
            Section {
                SLink("AI Models & Providers", icon: "sparkles") { HanlinAIProvidersView() }
                SLink("Apps", icon: "square.grid.2x2.fill") { AppsView() }
            }
            Section {
                SLabel("Shared Storage", icon: "externaldrive.fill", status: model.storage.title)
            }
            Section {
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                } label: {
                    Label("Open App Settings", systemImage: "gearshape")
                }
                .accessibilityIdentifier("settings.openSystem")
            }
            Section("About") {
                LabeledContent("App") { Text("iTorah Account") }
                LabeledContent("Version", value: version)
                SLink("Diagnostics", icon: "stethoscope") { DiagnosticsView() }
            }
        }
        .accessibilityIdentifier("screen.general")
    }
}

struct DefaultAISettingsView: View {
    var body: some View {
        HanlinAIProvidersView()
    }
}

struct SecuritySettingsView: View {
    @EnvironmentObject private var model: SettingsModel
    @EnvironmentObject private var pushSMCP: ITorahPushSMCPCoordinator

    var body: some View {
        CustomList(title: "Privacy & Security", topPadding: true) {
            Section {
                SLabel("Authentication", icon: "lock.fill", status: model.biometricName)
            }
            Section {
                SLink("Device Permissions", icon: "hand.raised.app.fill") {
                    ITorahDevicePermissionsView {
                        await pushSMCP.enablePushAndRegister()
                        await pushSMCP.syncPushToSignedInAccount()
                    }
                }
                SLink("Apps", icon: "square.grid.2x2.fill") { AppsView() }
                SLink("Service Accounts & API Keys", icon: "key.fill") { AccountsView() }
            }
        }
        .accessibilityIdentifier("screen.security")
    }
}

struct DiagnosticsView: View {
    @EnvironmentObject private var model: SettingsModel
    @EnvironmentObject private var pushSMCP: ITorahPushSMCPCoordinator

    var body: some View {
        CustomList(title: "Diagnostics", topPadding: true) {
            Section {
                ForEach(model.diagnostics) { diagnostic in
                    LabeledContent {
                        Text(LocalizedStringKey(diagnostic.value))
                            .multilineTextAlignment(.trailing)
                            .textSelection(.enabled)
                    } label: {
                        Text(LocalizedStringKey(diagnostic.title))
                    }
                }
                LabeledContent("Push Status", value: pushSMCP.statusBadge)
                Button("Refresh") { model.refresh() }
                    .disabled(model.isRefreshing)
            }
            Section("App Identifiers") {
                ForEach(model.apps) { app in
                    LabeledContent {
                        Text(app.bundleIdentifier)
                            .font(.caption.monospaced())
                            .textSelection(.enabled)
                            .multilineTextAlignment(.trailing)
                    } label: {
                        Text(app.displayName)
                    }
                }
            }
        }
        .accessibilityIdentifier("screen.diagnostics")
    }
}
