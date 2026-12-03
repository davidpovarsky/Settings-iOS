import SwiftUI
import SharedSettingsKit

struct AppsView: View {
    @EnvironmentObject private var model: SettingsModel
    @State private var searchText = ""

    private struct DirectorySection: Identifiable {
        let id: String
        let apps: [AppDescriptor]
    }

    private var directory: [DirectorySection] {
        let matches = model.apps.filter { app in
            searchText.isEmpty ||
                app.displayName.localizedStandardContains(searchText) ||
                NSLocalizedString(app.summary, comment: "App summary").localizedStandardContains(searchText)
        }
        let groups = Dictionary(grouping: matches) { app in
            String(app.displayName.prefix(1)).uppercased()
        }
        return groups.sorted { $0.key < $1.key }.map { letter, apps in
            DirectorySection(id: letter, apps: apps.sorted {
                $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending
            })
        }
    }

    var body: some View {
        let sections = directory
        SettingsPage(title: "Apps") {
            if sections.isEmpty {
                ContentUnavailableView.search(text: searchText)
                    .listRowBackground(Color.clear)
            }
            ForEach(sections) { section in
                Section {
                    ForEach(section.apps) { app in
                        SettingsNavigationRow(app.displayName, icon: app.iconSymbol, status: model.appStatus(app)) {
                            AppDetailView(app: app)
                        }
                        .accessibilityIdentifier("app.\(app.id)")
                    }
                } header: {
                    Text(section.id)
                        .font(.headline)
                        .foregroundStyle(.indigo)
                }
                .sectionIndexLabel(section.id)
            }
            Section {} footer: {
                Text("An app appears as connected only after it has registered with the shared settings on this device.")
            }
        }
        .searchable(text: $searchText, placement: .automatic, prompt: Text("Search Apps"))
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
        SettingsPage(title: app.displayName) {
            Section {
                SettingsOverview(symbol: app.iconSymbol, summary: app.summary)
            }
            Section {
                SettingsRow("Connection", icon: "network", status: model.appStatus(app))
                if let lastSeen = model.appLastSeen(app) {
                    LabeledContent("Last Seen") {
                        Text(lastSeen, format: .dateTime.day().month().year().hour().minute())
                    }
                }
            } header: {
                Text("Shared Settings")
            } footer: {
                Text("Connection records confirm that an app has accessed the shared container. Each app must also verify its Keychain access before using a credential.")
            }
            Section("Available Services") {
                ForEach(providers) { provider in
                    SettingsNavigationRow(provider.displayName, icon: provider.symbolName, status: model.providerStatus(provider.id)) {
                        ProviderDetailView(provider: provider)
                    }
                }
            }
            Section {
                SettingsNavigationRow("Default AI & Model", icon: "slider.horizontal.3") { DefaultAISettingsView() }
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
        SettingsPage(title: "General") {
            Section {
                SettingsOverview(symbol: "slider.horizontal.3", summary: "Manage shared preferences for your iTorah apps.")
            }
            Section {
                SettingsNavigationRow("Default AI & Model", icon: "sparkles") { DefaultAISettingsView() }
                SettingsNavigationRow("Apps", icon: "square.grid.2x2.fill") { AppsView() }
            }
            Section {
                SettingsRow("Shared Storage", icon: "externaldrive.fill", status: model.storage.title)
            } footer: {
                Text(LocalizedStringKey(model.storage.detail))
            }
            Section {
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                } label: {
                    Label("Open App Settings", systemImage: "gearshape")
                }
                .accessibilityIdentifier("settings.openSystem")
            } footer: {
                Text("Manage this app's language and system permissions in Settings.")
            }
            Section("About") {
                LabeledContent("App", value: "iTorah Settings")
                LabeledContent("Version", value: version)
                SettingsNavigationRow("Privacy & Security", icon: "hand.raised.fill") { SecuritySettingsView() }
                SettingsNavigationRow("Diagnostics", icon: "stethoscope") { DiagnosticsView() }
            }
        }
        .accessibilityIdentifier("screen.general")
    }
}

struct DefaultAISettingsView: View {
    @EnvironmentObject private var model: SettingsModel
    @State private var providerID = ""
    @State private var modelID = ""
    @State private var alert: SettingsAlert?
    @State private var saved = false

    private var providers: [ProviderDescriptor] {
        model.providers.filter { $0.category == .ai }
            .sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
    }

    var body: some View {
        SettingsPage(title: "Default AI & Model") {
            Section {
                Picker("Provider", selection: $providerID) {
                    Text("Choose a Provider").tag("")
                    ForEach(providers) { provider in
                        Text(provider.displayName).tag(provider.id.rawValue)
                    }
                }
                .accessibilityIdentifier("defaults.provider")
                TextField("Model Identifier", text: $modelID)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("defaults.model")
            } footer: {
                Text("Use a model identifier supported by your provider and account. Each app can choose a different model for a specific task.")
            }
            Section {
                Button("Save Shared Defaults") {
                    do {
                        try model.saveDefaults(providerID: providerID, modelID: modelID)
                        saved = true
                    } catch { alert = SettingsAlert(message: error.localizedDescription) }
                }
                .disabled(providerID.isEmpty || modelID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityIdentifier("defaults.save")
                if saved { Label("Saved", systemImage: "checkmark.circle") }
            }
        }
        .onAppear {
            providerID = model.defaultAIProviderID
            modelID = model.defaultModelID
        }
        .onChange(of: providerID) { _, _ in saved = false }
        .onChange(of: modelID) { _, _ in saved = false }
        .settingsAlert($alert)
        .accessibilityIdentifier("screen.defaults")
    }
}

struct SecuritySettingsView: View {
    @EnvironmentObject private var model: SettingsModel

    var body: some View {
        SettingsPage(title: "Privacy & Security") {
            Section {
                SettingsOverview(symbol: "lock.shield", summary: "Control access to the accounts shared by your iTorah apps.")
            }
            Section("Credential Protection") {
                SettingsRow("Authentication", icon: "lock.fill", status: model.biometricName)
                Text("Reveal, replace, delete and connection tests require device-owner authentication.")
                    .foregroundStyle(.secondary)
                Text(LocalizedStringKey(model.credentialProtectionDescription))
                    .foregroundStyle(.secondary)
            }
            Section {
                SettingsNavigationRow("Apps", icon: "square.grid.2x2.fill") { AppsView() }
            } header: {
                Text("App Access")
            } footer: {
                Text("Only apps signed with the permitted Keychain access group can use these credentials. App Group preferences do not grant Keychain access by themselves.")
            }
            Section("When You Leave the App") {
                Text("Revealed credentials and unsaved key fields are cleared when the app becomes inactive. Revealed keys also hide automatically after 30 seconds.")
            }
            Section {
                SettingsNavigationRow("Accounts & API Keys", icon: "key.fill") { AccountsView() }
            } header: {
                Text("Removing Access")
            } footer: {
                Text("Delete a shared account here to remove its saved credential from this device. To revoke a key or end a provider session, use that provider's account controls.")
            }
            Section("Across Devices") {
                Text("The shared App Group is local to this device. It does not synchronize passwords or sign-ins through iCloud.")
            }
        }
        .accessibilityIdentifier("screen.security")
    }
}

struct DiagnosticsView: View {
    @EnvironmentObject private var model: SettingsModel

    var body: some View {
        SettingsPage(title: "Diagnostics") {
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
                Button("Refresh") { model.refresh() }
                    .disabled(model.isRefreshing)
            } footer: {
                Text("Diagnostics show configuration and access results only. API keys, tokens and account passwords are never included.")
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
