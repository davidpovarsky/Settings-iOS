import iTorahAccountKit
import iTorahAccountUI
import iTorahConduitKit
import SharedSettingsKit
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var model: SettingsModel
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var selection: SettingsRoute?
    @State private var searchText = ""

    private var matchingRoutes: [SettingsRoute] {
        SettingsRoute.allCases.filter {
            $0.matchesSearch(searchText)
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
                    SettingsGroup(routes: [.general], selection: $selection)
                    SettingsGroup(routes: [.ai, .search, .tools], selection: $selection)
                    SettingsGroup(routes: [.mcp, .permissions], selection: $selection)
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
            .navigationTitle(sizeClass == .compact ? SettingsUICatalog.Brand.settingsTitle : "")
            .toolbar(removing: .sidebarToggle)
            .searchable(text: $searchText, prompt: Text(SettingsUICatalog.Copy.searchSettingsPrompt.localized))
            .refreshable { model.refresh() }
        } detail: {
            NavigationStack {
                SettingsDestination(route: selection ?? .itorahAccount)
            }
            .id(selection)
        }
        .accessibilityIdentifier("SettingsList")
        .onAppear {
            if sizeClass != .compact && selection == nil { selection = .itorahAccount }
        }
    }
}

struct SettingsDestination: View {
    @EnvironmentObject private var pushSMCP: ITorahPushSMCPCoordinator
    let route: SettingsRoute

    @ViewBuilder var body: some View {
        switch route {
        case .itorahAccount: ITorahAccountCenter()
        case .accounts: AccountsView()
        case .apps: AppsView()
        case .ai: HanlinAIProvidersView()
        case .search: ProvidersView(category: .search)
        case .tools: ProvidersView(category: .tool)
        case .mcp: ITorahMCPHubView(store: ITorahAccountStore.shared)
        case .permissions:
            ITorahDevicePermissionsView {
                await pushSMCP.enablePushAndRegister()
                await pushSMCP.syncPushToSignedInAccount()
            }
        case .security: ITorahAccountSecurityView()
        case .general: GeneralSettingsView()
        }
    }
}

struct AccountsView: View {
    @EnvironmentObject private var model: SettingsModel

    private var configuredProviders: [ProviderDescriptor] {
        model.providers.filter { !model.accounts(for: $0.id).isEmpty }
    }

    var body: some View {
        CustomList(title: SettingsUICatalog.routeMeta(for: .accounts).title.localized, topPadding: true) {
            Section {
                SLabel("Shared Storage", iconSpec: SettingsUICatalog.Icons.sharedStorage, status: model.storage.title)
            }
            if !configuredProviders.isEmpty {
                Section("Your Accounts") {
                    ForEach(configuredProviders) { provider in
                        providerLink(provider)
                    }
                }
            }
            Section("Add an Account") {
                SLink(SettingsUICatalog.routeMeta(for: .ai).title.localized, iconSpec: SettingsUICatalog.Icons.aiModels) { HanlinAIProvidersView() }
                SLink(SettingsUICatalog.routeMeta(for: .search).title.localized, iconSpec: SettingsUICatalog.Icons.searchProviders) { ProvidersView(category: .search) }
                SLink(SettingsUICatalog.routeMeta(for: .tools).title.localized, iconSpec: SettingsUICatalog.Icons.developerTools) { ProvidersView(category: .tool) }
            }
        }
        .accessibilityIdentifier("screen.accounts")
    }

    private func providerLink(_ provider: ProviderDescriptor) -> some View {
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
        CustomList(title: category.rawValue, topPadding: true) {
            Section {
                if providers.isEmpty {
                    ContentUnavailableView.search(text: searchText)
                        .listRowBackground(Color.clear)
                } else {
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
                        .accessibilityIdentifier(provider.accessibilityID)
                    }
                }
            }
            if category == .ai {
                Section {
                    Button {
                        showingAddProvider = true
                    } label: {
                        Label("Add Compatible Provider", systemImage: "plus")
                    }
                    .accessibilityIdentifier("provider.add")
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
