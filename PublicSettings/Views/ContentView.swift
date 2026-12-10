import SwiftUI
import SharedSettingsKit

struct ContentView: View {
    @EnvironmentObject private var model: SettingsModel
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.scenePhase) private var scenePhase
    @State private var selection: SettingsRoute?
    @State private var searchText = ""

    private var matchingRoutes: [SettingsRoute] {
        SettingsRoute.allCases.filter {
            NSLocalizedString($0.title, comment: "Settings route").localizedStandardContains(searchText)
        }
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                if searchText.isEmpty {
                    Section {
                        NavigationLink(value: SettingsRoute.itorahAccount) {
                            ITorahAccountSectionLabel()
                        }
                        .accessibilityIdentifier("route.itorahAccount")
                    }
                    Section {
                        NavigationLink(value: SettingsRoute.accounts) {
                            AccountSectionLabel()
                        }
                        .accessibilityIdentifier("route.account")
                    }
                    SettingsGroup(routes: [.general, .ai, .search, .tools], selection: $selection)
                    SettingsGroup(routes: [.security], selection: $selection)
                    SettingsGroup(routes: [.apps], selection: $selection)
                } else {
                    if matchingRoutes.isEmpty {
                        ContentUnavailableView.search(text: searchText)
                            .listRowBackground(Color.clear)
                    } else {
                        SettingsGroup(routes: matchingRoutes, selection: $selection)
                    }
                }
            }
            .navigationTitle(sizeClass == .compact ? String(localized: "Settings") : "")
            .toolbar(removing: .sidebarToggle)
            .searchable(text: $searchText, prompt: Text("Search Settings"))
            .refreshable { model.refresh() }
        } detail: {
            NavigationStack {
                SettingsDestination(route: selection ?? .general)
            }
            .id(selection)
        }
        .accessibilityIdentifier("SettingsList")
        .onAppear {
            model.refresh()
            if sizeClass != .compact && selection == nil { selection = .general }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { model.refresh() }
        }
    }
}

struct SettingsDestination: View {
    let route: SettingsRoute

    @ViewBuilder var body: some View {
        switch route {
        case .itorahAccount: ITorahAccountCenter()
        case .accounts: AccountsView()
        case .apps: AppsView()
        case .ai: ProvidersView(category: .ai)
        case .search: ProvidersView(category: .search)
        case .tools: ProvidersView(category: .tool)
        case .security: SecuritySettingsView()
        case .general: GeneralSettingsView()
        case .diagnostics: DiagnosticsView()
        }
    }
}

/// The original AppleAccountSection HStack, image size and text styles, with iTorah content.
private struct AccountSectionLabel: View {
    var body: some View {
        HStack {
            Image(systemName: "person.crop.circle.fill")
                .resizable()
                .scaledToFit()
                .foregroundStyle(.blue)
                .frame(width: 60, height: 60)
                .accessibilityHidden(true)
            VStack(alignment: .leading) {
                Text("Accounts & API Keys")
                    .bold()
                    .font(.title3)
                Text("Manage the service accounts shared by your iTorah apps.")
                    .foregroundStyle(.secondary)
                    .font(.footnote)
            }
            .padding(.leading, 0)
        }
    }
}

struct AccountsView: View {
    @EnvironmentObject private var model: SettingsModel
    @State private var showingTitle = true

    private var configuredProviders: [ProviderDescriptor] {
        model.providers.filter { !model.accounts(for: $0.id).isEmpty }
    }

    var body: some View {
        CustomList(title: showingTitle ? "Accounts & API Keys" : "") {
            Section {
                Placard(
                    title: "Accounts & API Keys",
                    icon: "person.crop.circle.fill",
                    description: "Manage service credentials on this device and choose which account your iTorah apps use.",
                    isVisible: $showingTitle
                )
            }
            Section {
                SLabel("Shared Storage", icon: "key.fill", status: model.storage.title)
            } footer: {
                Text(LocalizedStringKey(model.storage.detail))
            }
            if configuredProviders.isEmpty {
                Section {
                    Text("No shared accounts yet")
                        .foregroundStyle(.secondary)
                } footer: {
                    Text("Add a service account below. Your existing app accounts are kept until their app verifies a migration.")
                }
            } else {
                Section("Your Accounts") {
                    ForEach(configuredProviders) { provider in
                        providerLink(provider)
                    }
                }
            }
            Section("Add an Account") {
                SLink("AI Providers", icon: "sparkles") { ProvidersView(category: .ai) }
                SLink("Search Providers", icon: "magnifyingglass") { ProvidersView(category: .search) }
                SLink("Developer & Tools", icon: "wrench.and.screwdriver.fill") { ProvidersView(category: .tool) }
            }
            Section {} footer: {
                Text("These are your shared service accounts. Signing in to Apple, Google or another app is handled by that provider's official sign-in flow. This app does not ask for your Apple Account password.")
            }
        }
        .accessibilityIdentifier("screen.accounts")
    }

    private func providerLink(_ provider: ProviderDescriptor) -> some View {
        SLink(provider.displayName, icon: provider.symbolName, status: model.providerStatus(provider.id)) {
            ProviderDetailView(provider: provider)
        }
        .accessibilityIdentifier(provider.accessibilityID)
    }
}

struct ProvidersView: View {
    @EnvironmentObject private var model: SettingsModel
    let category: ProviderCategory
    @State private var searchText = ""
    @State private var showingAddProvider = false

    private var providers: [ProviderDescriptor] {
        model.providers.filter {
            $0.category == category && (searchText.isEmpty || $0.displayName.localizedStandardContains(searchText))
        }.sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
    }

    var body: some View {
        CustomList(title: category.rawValue) {
            if category == .ai && searchText.isEmpty {
                Section {
                    SLink("Default AI & Model", icon: "slider.horizontal.3") { DefaultAISettingsView() }
                }
            }
            Section {
                if providers.isEmpty {
                    ContentUnavailableView.search(text: searchText)
                        .listRowBackground(Color.clear)
                } else {
                    ForEach(providers) { provider in
                        SLink(provider.displayName, icon: provider.symbolName, status: model.providerStatus(provider.id)) {
                            ProviderDetailView(provider: provider)
                        }
                        .accessibilityIdentifier(provider.accessibilityID)
                    }
                }
            } footer: {
                Text("Credentials are available only to apps signed and configured for your shared iTorah Keychain group.")
            }
            if category == .ai {
                Section {
                    Button {
                        showingAddProvider = true
                    } label: {
                        Label("Add Compatible Provider", systemImage: "plus")
                    }
                    .accessibilityIdentifier("provider.add")
                } footer: {
                    Text("Use an HTTPS endpoint for a provider that supports the OpenAI API format.")
                }
            }
        }
        .searchable(text: $searchText, prompt: Text("Search Providers"))
        .sheet(isPresented: $showingAddProvider) {
            NavigationStack { AddProviderView() }
        }
        .accessibilityIdentifier("screen.providers.\(category == .ai ? "ai" : category == .search ? "search" : "tools")")
    }
}

extension ProviderDescriptor {
    var accessibilityID: String {
        if id == .openAI { return "provider.openai" }
        return "provider.\(id.rawValue)"
    }
}
