import HanlinChatUI
import HanlinLocalization
import HanlinPresentationKit
import SharedSettingsKit
import SwiftUI

/// Hosts Hanlin's original model & provider configuration SDK (`HanlinProviderSettingsList`,
/// `HanlinProviderKeyEditor`, `HanlinProviderModelManagementView`, `HanlinAddCustomProviderForm`)
/// directly on top of iTorah's shared Keychain and `SharedPreferencesStore`.
@MainActor
struct HanlinAIProvidersView: View {
    @EnvironmentObject private var model: SettingsModel
    @Environment(\.colorScheme) private var colorScheme
    @State private var editingProvider: ProviderDescriptor?
    @State private var showingAddCustom = false
    @State private var alert: SettingsAlert?

    private var aiProviders: [ProviderDescriptor] {
        model.providers
            .filter { $0.category == .ai }
            .sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
    }

    private var rows: [HanlinProviderSettingsRow] {
        aiProviders.map { provider in
            let accounts = model.accounts(for: provider.id)
            let isConfigured = !accounts.isEmpty
            let isDefault = model.defaultAIProviderID == provider.id.rawValue && isConfigured
            return HanlinProviderSettingsRow(
                id: provider.id.rawValue,
                displayName: provider.displayName,
                iconAssetName: Self.iconAsset(for: provider.id, darkMode: colorScheme == .dark),
                isEditable: true,
                isEnabled: isConfigured,
                isToggleEnabled: isConfigured || isDefault,
                isUpdating: false
            )
        }
    }

    var body: some View {
        HanlinProviderSettingsList(
            providers: rows,
            onEdit: { providerRawID in
                editingProvider = aiProviders.first { $0.id.rawValue == providerRawID }
            },
            onToggle: { providerRawID, enabled in
                guard let provider = aiProviders.first(where: { $0.id.rawValue == providerRawID }) else { return }
                if enabled {
                    if model.accounts(for: provider.id).isEmpty {
                        editingProvider = provider
                    } else {
                        try? model.saveDefaults(providerID: provider.id.rawValue, modelID: model.defaultModelID)
                    }
                } else {
                    editingProvider = provider
                }
            },
            onAdd: {
                showingAddCustom = true
            }
        )
        .navigationTitle(Text("AI Models & Providers"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { model.refresh() }
        .sheet(item: $editingProvider) { provider in
            NavigationStack {
                HanlinProviderEditorHostView(provider: provider)
            }
        }
        .sheet(isPresented: $showingAddCustom) {
            NavigationStack {
                HanlinAddCustomProviderForm(isPresented: $showingAddCustom) { name, apiKey, requestURL in
                    let cleanURL = Self.normalizeBaseURL(requestURL)
                    guard let url = URL(string: cleanURL), url.scheme?.lowercased() == "https" else {
                        return String(localized: "Enter a valid HTTPS URL without credentials, query parameters or fragments.")
                    }
                    Task { @MainActor in
                        do {
                            try await model.addCustomProvider(name: name, endpoint: cleanURL)
                            if let created = model.providers.first(where: { $0.displayName == name.trimmingCharacters(in: .whitespacesAndNewlines) }) {
                                if !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                    try await model.saveCredential(
                                        secret: apiKey.trimmingCharacters(in: .whitespacesAndNewlines),
                                        provider: created,
                                        accountID: nil,
                                        accountName: String(localized: "Personal"),
                                        endpoint: cleanURL
                                    )
                                }
                            }
                            model.refresh()
                        } catch {
                            alert = SettingsAlert(message: error.localizedDescription)
                        }
                    }
                    return nil
                } credentialStorageNotice: {
                    EmptyView()
                }
            }
        }
        .settingsAlert($alert)
        .accessibilityIdentifier("screen.providers.ai")
    }

    static func iconAsset(for id: ProviderIdentifier, darkMode: Bool = false) -> String? {
        switch id {
        case .openAI: return darkMode ? "openai_dark" : "openai"
        case .anthropic: return "claude"
        case .gemini: return "google"
        case .deepSeek: return "deepseek"
        case .zhipuAI, .zhipuSearch: return darkMode ? "zhipuai_dark" : "zhipuai"
        case .qwen: return "qwen"
        case .siliconCloud: return "siliconflow"
        case .ollama: return darkMode ? "lm_studio_dark" : "lm_studio"
        case .tavily: return "tavily"
        case .bochaAI: return "bochaai"
        case .braveSearch: return "brave"
        case .gitHub: return darkMode ? "github_dark" : "github"
        case .appleMaps: return "applemap"
        case .amap: return "amap"
        default: return nil
        }
    }

    static func normalizeBaseURL(_ raw: String) -> String {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        for suffix in ["/v1/chat/completions", "/chat/completions"] {
            if trimmed.hasSuffix(suffix) {
                trimmed = String(trimmed.dropLast(suffix.count))
            }
        }
        return trimmed
    }
}

@MainActor
private struct HanlinProviderEditorHostView: View {
    @EnvironmentObject private var model: SettingsModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    let provider: ProviderDescriptor

    @State private var credential = ""
    @State private var requestURL = ""
    @State private var testModelID = ""
    @State private var isTesting = false
    @State private var testResult: Bool?
    @State private var testMessage: String?
    @State private var showingModels = false
    @State private var alert: SettingsAlert?

    private var primaryAccount: CredentialAccountSummary? {
        let list = model.accounts(for: provider.id)
        return list.first(where: \.isDefault) ?? list.first
    }

    private var canSave: Bool {
        !credential.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !requestURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var apiTestConfig: HanlinProviderKeyEditor<EmptyView>.APITest? {
        guard primaryAccount != nil else { return nil }
        let modelName = model.defaultModelID.isEmpty ? provider.displayName : model.defaultModelID
        let modelID = model.defaultModelID.isEmpty ? "default" : model.defaultModelID
        let item = HanlinProviderKeyEditor<EmptyView>.APITest.Model(id: modelID, displayName: modelName)
        return HanlinProviderKeyEditor<EmptyView>.APITest(
            models: [item],
            selection: $testModelID,
            isRunning: isTesting,
            result: testResult,
            message: testMessage,
            perform: { runTest() }
        )
    }

    private var manageModelsAction: (@MainActor () -> Void)? {
        guard primaryAccount != nil else { return nil }
        return { showingModels = true }
    }

    var body: some View {
        HanlinProviderKeyEditor<EmptyView>(
            providerName: provider.displayName,
            iconAssetName: HanlinAIProvidersView.iconAsset(for: provider.id, darkMode: colorScheme == .dark),
            helpURL: provider.helpURL,
            credential: $credential,
            requestURL: provider.isCustomBaseURLAllowed ? $requestURL : nil,
            apiTest: apiTestConfig,
            balanceInquiry: nil,
            canSave: canSave,
            needsPublicationRetry: false,
            onCancel: { dismiss() },
            onSave: { saveKey() },
            onManageModels: manageModelsAction,
            credentialStorageNotice: { EmptyView() }
        )
        .onAppear {
            requestURL = model.effectiveEndpoint(for: provider, accountID: primaryAccount?.id)
            testModelID = model.defaultModelID.isEmpty ? "default" : model.defaultModelID
        }
        .sheet(isPresented: $showingModels) {
            if let acct = primaryAccount {
                HanlinProviderModelsHostView(provider: provider, account: acct)
            }
        }
        .settingsAlert($alert)
    }

    private func saveKey() {
        Task { @MainActor in
            do {
                let cleanURL = HanlinAIProvidersView.normalizeBaseURL(requestURL)
                try await model.saveCredential(
                    secret: credential.trimmingCharacters(in: .whitespacesAndNewlines),
                    provider: provider,
                    accountID: primaryAccount?.id,
                    accountName: primaryAccount?.displayName ?? String(localized: "Personal"),
                    endpoint: cleanURL
                )
                credential = ""
                dismiss()
            } catch {
                alert = SettingsAlert(message: error.localizedDescription)
            }
        }
    }

    private func runTest() {
        guard let acct = primaryAccount, !isTesting else { return }
        isTesting = true
        testResult = nil
        testMessage = nil
        Task { @MainActor in
            defer { isTesting = false }
            do {
                let msg = try await model.validateCredential(provider: provider, accountID: acct.id)
                testResult = true
                testMessage = msg
            } catch {
                testResult = false
                testMessage = error.localizedDescription
            }
        }
    }
}

@MainActor
private struct HanlinProviderModelsHostView: View {
    @EnvironmentObject private var model: SettingsModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    let provider: ProviderDescriptor
    let account: CredentialAccountSummary

    @State private var autoProbe = false
    @State private var discovered: [HanlinDiscoveredProviderModel] = []
    @State private var added: [HanlinAddedProviderModel] = []
    @State private var isLoading = false

    var body: some View {
        HanlinProviderModelManagementView(
            autoProbeCapabilities: $autoProbe,
            discoveredModels: discovered,
            addedModels: added,
            providerIcon: HanlinAIProvidersView.iconAsset(for: provider.id, darkMode: colorScheme == .dark) ?? "defaultIcon",
            isLoading: isLoading,
            willProbeOnAdd: false,
            refresh: { await fetchModels() },
            addModel: { modelID, _ in
                try? model.saveDefaults(providerID: provider.id.rawValue, modelID: modelID)
                syncAddedList()
            },
            removeDiscoveredModel: { modelID in
                discovered.removeAll { $0.id == modelID }
            },
            close: { dismiss() },
            addedRow: { uuid in
                if let item = added.first(where: { $0.id == uuid }) {
                    HStack {
                        Text(item.displayName)
                            .font(.body)
                        Spacer()
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    }
                }
            }
        )
        .task {
            syncAddedList()
            await fetchModels()
        }
    }

    private func syncAddedList() {
        if model.defaultAIProviderID == provider.id.rawValue, !model.defaultModelID.isEmpty {
            added = [HanlinAddedProviderModel(id: UUID(), name: model.defaultModelID, displayName: model.defaultModelID)]
        } else {
            added = []
        }
        let addedNames = Set(added.map(\.name))
        discovered = discovered.map {
            HanlinDiscoveredProviderModel(id: $0.id, providerTitle: $0.providerTitle, isAdded: addedNames.contains($0.id))
        }
    }

    private func fetchModels() async {
        isLoading = true
        defer { isLoading = false }
        guard let secret = try? await model.revealCredential(provider: provider, accountID: account.id),
              let base = URL(string: account.endpoint) else {
            return
        }
        let modelsURL: URL
        if base.path.hasSuffix("/v1") {
            modelsURL = base.appendingPathComponent("models")
        } else {
            modelsURL = base.appendingPathComponent("v1").appendingPathComponent("models")
        }
        var req = URLRequest(url: modelsURL)
        req.timeoutInterval = 15
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if provider.id == .anthropic {
            req.setValue(secret, forHTTPHeaderField: "x-api-key")
            req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        } else {
            req.setValue("Bearer \(secret)", forHTTPHeaderField: "Authorization")
        }
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard (resp as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) == true,
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let items = obj["data"] as? [[String: Any]] else {
                return
            }
            let addedNames = Set(added.map(\.name))
            let ids = items.compactMap { $0["id"] as? String }.sorted()
            discovered = ids.map {
                HanlinDiscoveredProviderModel(id: $0, providerTitle: provider.displayName, isAdded: addedNames.contains($0))
            }
        } catch {
            // Leave empty on unsupported discovery endpoint.
        }
    }
}
