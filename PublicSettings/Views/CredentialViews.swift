import SwiftUI
import SharedSettingsKit

struct ProviderDetailView: View {
    @EnvironmentObject private var model: SettingsModel
    let provider: ProviderDescriptor
    @State private var showingAddAccount = false

    private var accounts: [CredentialAccountSummary] { model.accounts(for: provider.id) }

    var body: some View {
        SettingsPage(title: provider.displayName) {
            Section {
                SettingsRow("Status", icon: provider.symbolName, status: provider.id == .appleMaps ? "Uses App Permissions" : model.providerStatus(provider.id))
            }
            if provider.id != .appleMaps {
                Section("Accounts") {
                    ForEach(accounts) { account in
                        SettingsNavigationRow(account.displayName, icon: "key.fill", status: account.requiresEndpointConfirmation ? "Endpoint Approval Required" : account.isDefault ? "Default" : "") {
                            CredentialAccountView(provider: provider, initialAccount: account)
                        }
                        .accessibilityIdentifier("account.\(account.id)")
                    }
                    Button {
                        showingAddAccount = true
                    } label: {
                        Label("Add Account", systemImage: "plus")
                    }
                    .accessibilityIdentifier("credential.add")
                }
            }
            if accounts.isEmpty && provider.id != .appleMaps {
                Section {} footer: {
                    Text("Add an API key to share this service with compatible iTorah apps. Each account has its own approved HTTPS endpoint.")
                }
            }
            Section("About This Service") {
                Text(LocalizedStringKey(provider.description))
                    .foregroundStyle(.secondary)
                if let helpURL = provider.helpURL, helpURL.scheme?.lowercased() == "https" {
                    Link(destination: helpURL) {
                        Label("Provider Documentation", systemImage: "arrow.up.right.square")
                    }
                }
            }
            if !provider.consumingAppIds.isEmpty {
                Section("Compatible Apps") {
                    ForEach(model.apps.filter { provider.consumingAppIds.contains($0.id) }) { app in
                        SettingsNavigationRow(app.displayName, icon: app.iconSymbol, status: model.appStatus(app)) {
                            AppDetailView(app: app)
                        }
                    }
                }
            }
        }
        .onAppear { model.refresh() }
        .sheet(isPresented: $showingAddAccount) {
            NavigationStack { CredentialEditorView(provider: provider, account: nil) }
        }
        .accessibilityIdentifier("screen.provider.\(provider.id.rawValue)")
    }
}

struct CredentialAccountView: View {
    @EnvironmentObject private var model: SettingsModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    let provider: ProviderDescriptor
    let initialAccount: CredentialAccountSummary
    @State private var secret: String?
    @State private var isBusy = false
    @State private var showingEditor = false
    @State private var showingLegacyApproval = false
    @State private var showingDelete = false
    @State private var alert: SettingsAlert?
    @State private var operation: Task<Void, Never>?
    @State private var hideTimer: Task<Void, Never>?
    @State private var sessionID = UUID()

    private var account: CredentialAccountSummary {
        model.accounts(for: provider.id).first { $0.id == initialAccount.id } ?? initialAccount
    }

    var body: some View {
        SettingsPage(title: account.displayName) {
            Section {
                SettingsRow("Service", icon: provider.symbolName, status: provider.displayName)
                if account.requiresEndpointConfirmation {
                    SettingsRow("Status", status: "Endpoint Approval Required")
                    Button("Approve Existing Key Endpoint") {
                        concealSecret()
                        showingLegacyApproval = true
                    }
                    .accessibilityIdentifier("credential.confirmLegacyEndpoint")
                }
                LabeledContent("API Key") {
                    Text(secret ?? "••••••••")
                        .font(.system(.body, design: .monospaced))
                        .multilineTextAlignment(.trailing)
                        .privacySensitive()
                        .accessibilityLabel(secret == nil ? String(localized: "Hidden API key") : String(localized: "Revealed API key"))
                }
                if !account.requiresEndpointConfirmation {
                    Button {
                        if secret != nil { concealSecret() } else { reveal() }
                    } label: {
                        Label(LocalizedStringKey(secret == nil ? "Reveal Key" : "Hide Key"), systemImage: secret == nil ? "eye" : "eye.slash")
                    }
                    .accessibilityIdentifier("credential.reveal")
                }
                Button("Replace Key or Edit Account") {
                    concealSecret()
                    showingEditor = true
                }
                .accessibilityIdentifier("credential.edit")
            } header: {
                Text("Credential")
            } footer: {
                Text("Authentication is required to reveal, change or delete a credential. Revealed keys are hidden when you leave this screen or the app becomes inactive.")
            }

            Section {
                Text(account.endpoint.isEmpty ? String(localized: "No Endpoint Selected") : account.endpoint)
                    .font(.callout)
                    .textSelection(.enabled)
                    .environment(\.layoutDirection, .leftToRight)
                    .accessibilityIdentifier("credential.endpoint")
            } header: {
                Text(LocalizedStringKey(account.requiresEndpointConfirmation ? "Endpoint to Review" : "Approved Endpoint"))
            } footer: {
                Text(LocalizedStringKey(account.requiresEndpointConfirmation
                     ? "This key was saved before endpoint binding was available. Review and approve its server before any app uses it."
                     : "This credential is bound to this HTTPS origin. Changing the endpoint requires your explicit approval and authentication."))
            }

            Section {
                Button {
                    perform {
                        let result = try await model.validateCredential(provider: provider, accountID: account.id)
                        alert = SettingsAlert(title: "Connection Result", message: result)
                    }
                } label: {
                    Label("Test Connection", systemImage: "network")
                }
                .disabled(account.requiresEndpointConfirmation)
                .accessibilityIdentifier("credential.test")
                if account.isDefault && !account.requiresEndpointConfirmation {
                    SettingsRow("Default Account", icon: "checkmark.circle.fill", status: "Selected")
                } else {
                    Button("Use as Default Account") {
                        perform {
                            try await model.selectDefaultAccount(provider: provider, accountID: account.id)
                        }
                    }
                    .disabled(account.requiresEndpointConfirmation)
                    .accessibilityIdentifier("credential.default")
                }
            } footer: {
                Text("Testing sends an authenticated request to the approved service. It does not start a conversation or submit your study content.")
            }

            Section {
                Button("Delete Shared Account", role: .destructive) {
                    concealSecret()
                    showingDelete = true
                }
                .accessibilityIdentifier("credential.delete")
            } footer: {
                Text("Deleting removes this saved account for every app that uses the shared group. It does not revoke the key or sign you out of the provider's website.")
            }
        }
        .disabled(isBusy)
        .overlay { if isBusy { ProgressView().accessibilityLabel(Text("Authenticating")) } }
        .sheet(isPresented: $showingEditor) {
            NavigationStack { CredentialEditorView(provider: provider, account: account) }
        }
        .sheet(isPresented: $showingLegacyApproval) {
            NavigationStack { LegacyEndpointApprovalView(provider: provider, account: account) }
        }
        .confirmationDialog("Delete This Shared Account?", isPresented: $showingDelete, titleVisibility: .visible) {
            Button("Delete Shared Account", role: .destructive) {
                perform {
                    try await model.deleteCredential(provider: provider, accountID: account.id)
                    dismiss()
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("All apps using this shared account will lose access to its saved key. Revoke the key at the provider separately if needed.")
        }
        .settingsAlert($alert)
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { concealSecret() }
            if phase == .background { endSession() }
        }
        .onDisappear { endSession() }
    }

    private func reveal() {
        let requestedSession = sessionID
        perform {
            let result = try await model.revealCredential(provider: provider, accountID: account.id)
            guard !Task.isCancelled, scenePhase == .active, requestedSession == sessionID else { return }
            secret = result
            hideTimer?.cancel()
            hideTimer = Task { @MainActor in
                try? await Task.sleep(for: .seconds(30))
                if !Task.isCancelled { secret = nil }
            }
        }
    }

    private func perform(_ action: @escaping @MainActor () async throws -> Void) {
        guard !isBusy else { return }
        isBusy = true
        operation = Task { @MainActor in
            defer { isBusy = false }
            do {
                try await action()
                if !Task.isCancelled { model.refresh() }
            } catch is CancellationError {
                // Cancelling authentication or leaving the screen is an expected outcome.
            } catch {
                guard !Task.isCancelled, scenePhase == .active else { return }
                alert = SettingsAlert(message: error.localizedDescription)
            }
        }
    }

    private func concealSecret() {
        secret = nil
        hideTimer?.cancel()
        hideTimer = nil
    }

    private func endSession() {
        sessionID = UUID()
        concealSecret()
        operation?.cancel()
        operation = nil
        showingDelete = false
        showingEditor = false
        showingLegacyApproval = false
    }
}

/// Approves a retained legacy key without retrieving that key into any UI state.
struct LegacyEndpointApprovalView: View {
    @EnvironmentObject private var model: SettingsModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    let provider: ProviderDescriptor
    let account: CredentialAccountSummary
    @State private var accountName = ""
    @State private var endpoint = ""
    @State private var approvingEndpoint = false
    @State private var isSaving = false
    @State private var alert: SettingsAlert?
    @State private var saveTask: Task<Void, Never>?

    var body: some View {
        SettingsPage(title: "Approve Existing Key Endpoint") {
            Section {
                SettingsRow("Service", icon: provider.symbolName, status: provider.displayName)
                TextField("Account Name", text: $accountName)
                    .accessibilityIdentifier("legacy.accountName")
            } footer: {
                Text("Your existing key stays in the Keychain. It will be preserved while the approved server is recorded and verified.")
            }
            Section {
                TextField("HTTPS Base URL", text: $endpoint)
                    .keyboardType(.URL)
                    .textContentType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .environment(\.layoutDirection, .leftToRight)
                    .accessibilityIdentifier("legacy.endpoint")
                if let defaultURL = provider.defaultBaseURL {
                    Button("Use Provider Default") { endpoint = defaultURL.absoluteString }
                }
            } header: {
                Text("Service Endpoint")
            } footer: {
                Text("Check the server where this existing key was issued. A suggested provider address is not approved until you confirm it.")
            }
        }
        .disabled(isSaving)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") {
                    saveTask?.cancel()
                    dismiss()
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Continue") { prepareApproval() }
                    .disabled(accountName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || endpoint.isEmpty || isSaving)
                    .accessibilityIdentifier("legacy.continue")
            }
        }
        .overlay { if isSaving { ProgressView().accessibilityLabel(Text("Saving")) } }
        .confirmationDialog("Approve This Service Endpoint?", isPresented: $approvingEndpoint, titleVisibility: .visible) {
            Button("Approve Existing Key") { approve() }
                .accessibilityIdentifier("legacy.approve")
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(String(format: NSLocalizedString("Endpoint Approval Message", comment: "Approved HTTPS service endpoint"), endpoint))
        }
        .settingsAlert($alert)
        .onAppear {
            accountName = account.displayName
            endpoint = model.effectiveEndpoint(for: provider, accountID: account.id)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { approvingEndpoint = false }
            if phase == .background { saveTask?.cancel() }
        }
        .onDisappear { saveTask?.cancel() }
        .accessibilityIdentifier("screen.legacyEndpointApproval")
    }

    private func prepareApproval() {
        endpoint = endpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let parts = URLComponents(string: endpoint), parts.scheme?.lowercased() == "https",
              let host = parts.host, !host.isEmpty,
              parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil else {
            alert = SettingsAlert(message: String(localized: "Enter a valid HTTPS URL without credentials, query parameters or fragments."))
            return
        }
        approvingEndpoint = true
    }

    private func approve() {
        guard !isSaving else { return }
        isSaving = true
        saveTask = Task { @MainActor in
            defer { isSaving = false }
            do {
                try await model.confirmLegacyEndpoint(provider: provider, accountID: account.id,
                                                      accountName: accountName, endpoint: endpoint)
                guard !Task.isCancelled else { return }
                model.refresh()
                dismiss()
            } catch is CancellationError {
                // Cancelling or backgrounding preserves the existing account.
            } catch {
                guard !Task.isCancelled, scenePhase == .active else { return }
                alert = SettingsAlert(message: error.localizedDescription)
            }
        }
    }
}

struct CredentialEditorView: View {
    @EnvironmentObject private var model: SettingsModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    let provider: ProviderDescriptor
    let account: CredentialAccountSummary?
    @State private var accountName = ""
    @State private var secret = ""
    @State private var endpoint = ""
    @State private var isSaving = false
    @State private var approvingEndpoint = false
    @State private var alert: SettingsAlert?
    @State private var saveTask: Task<Void, Never>?

    private var hasValidInput: Bool {
        !accountName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !secret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !endpoint.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        SettingsPage(title: account == nil ? "Add Account" : "Edit Account") {
            Section {
                TextField("Account Name", text: $accountName)
                    .textContentType(.nickname)
                    .accessibilityIdentifier("credential.name")
                SecureField("API Key", text: $secret)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .privacySensitive()
                    .accessibilityIdentifier("credential.secret")
            } header: {
                Text("Account")
            } footer: {
                Text(LocalizedStringKey(account == nil ? "Choose a name that distinguishes this account, such as Personal or Work." : "Enter the new key to save this account. Existing keys are never filled into this form."))
            }
            Section {
                TextField("HTTPS Base URL", text: $endpoint)
                    .keyboardType(.URL)
                    .textContentType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .environment(\.layoutDirection, .leftToRight)
                    .accessibilityIdentifier("credential.endpoint.edit")
                if let defaultURL = provider.defaultBaseURL {
                    Button("Use Provider Default") { endpoint = defaultURL.absoluteString }
                }
            } header: {
                Text("Service Endpoint")
            } footer: {
                Text("Only approve an endpoint you trust. Apps may send this credential to the HTTPS origin shown here. Usernames, passwords, query parameters and fragments are not allowed in the URL.")
            }
            Section {} footer: {
                Text("The key is stored in the shared Keychain. Account labels and endpoint choices are stored separately as preferences.")
            }
        }
        .disabled(isSaving)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { clearAndDismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { prepareSave() }
                    .disabled(!hasValidInput || isSaving)
                    .accessibilityIdentifier("credential.save")
            }
        }
        .overlay { if isSaving { ProgressView().accessibilityLabel(Text("Saving")) } }
        .confirmationDialog("Approve This Service Endpoint?", isPresented: $approvingEndpoint, titleVisibility: .visible) {
            Button("Approve and Save") { save() }
                .accessibilityIdentifier("credential.approveEndpoint")
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(String(format: NSLocalizedString("Endpoint Approval Message", comment: "Approved HTTPS service endpoint"), endpoint))
        }
        .settingsAlert($alert)
        .onAppear {
            accountName = account?.displayName ?? String(localized: "Personal")
            endpoint = model.effectiveEndpoint(for: provider, accountID: account?.id)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                secret = ""
                approvingEndpoint = false
                if phase == .background { saveTask?.cancel() }
            }
        }
        .onDisappear {
            secret = ""
            saveTask?.cancel()
        }
    }

    private func prepareSave() {
        endpoint = endpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let components = URLComponents(string: endpoint),
              components.scheme?.lowercased() == "https",
              let host = components.host, !host.isEmpty,
              components.user == nil, components.password == nil,
              components.query == nil, components.fragment == nil else {
            alert = SettingsAlert(message: String(localized: "Enter a valid HTTPS URL without credentials, query parameters or fragments."))
            return
        }
        if account == nil || endpoint != account?.endpoint { approvingEndpoint = true }
        else { save() }
    }

    private func save() {
        guard !isSaving, hasValidInput else { return }
        isSaving = true
        saveTask = Task { @MainActor in
            defer { isSaving = false }
            do {
                try await model.saveCredential(
                    secret: secret,
                    provider: provider,
                    accountID: account?.id,
                    accountName: accountName,
                    endpoint: endpoint
                )
                secret = ""
                guard !Task.isCancelled else { return }
                model.refresh()
                dismiss()
            } catch is CancellationError {
                secret = ""
            } catch {
                guard !Task.isCancelled, scenePhase == .active else { return }
                alert = SettingsAlert(message: error.localizedDescription)
            }
        }
    }

    private func clearAndDismiss() {
        secret = ""
        saveTask?.cancel()
        dismiss()
    }
}

struct AddProviderView: View {
    @EnvironmentObject private var model: SettingsModel
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var endpoint = ""
    @State private var isSaving = false
    @State private var alert: SettingsAlert?

    var body: some View {
        SettingsPage(title: "Add Compatible Provider") {
            Section {
                TextField("Provider Name", text: $name)
                    .accessibilityIdentifier("provider.name")
                TextField("HTTPS Base URL", text: $endpoint)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .environment(\.layoutDirection, .leftToRight)
                    .accessibilityIdentifier("provider.endpoint")
            } footer: {
                Text("Provider details are saved for your iTorah apps. You will add and approve an account separately.")
            }
        }
        .disabled(isSaving)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Add") {
                    isSaving = true
                    Task { @MainActor in
                        defer { isSaving = false }
                        do {
                            try await model.addCustomProvider(name: name, endpoint: endpoint)
                            model.refresh()
                            dismiss()
                        } catch { alert = SettingsAlert(message: error.localizedDescription) }
                    }
                }
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || endpoint.isEmpty || isSaving)
                .accessibilityIdentifier("provider.save")
            }
        }
        .settingsAlert($alert)
    }
}

struct SettingsAlert: Identifiable {
    let id = UUID()
    var title = "Unable to Complete"
    var message: String
}

private struct SettingsAlertModifier: ViewModifier {
    @Binding var item: SettingsAlert?

    func body(content: Content) -> some View {
        content.alert(
            LocalizedStringKey(item?.title ?? "Unable to Complete"),
            isPresented: Binding(get: { item != nil }, set: { if !$0 { item = nil } }),
            presenting: item
        ) { _ in
            Button("OK", role: .cancel) { item = nil }
        } message: { alert in
            Text(LocalizedStringKey(alert.message))
        }
    }
}

extension View {
    func settingsAlert(_ item: Binding<SettingsAlert?>) -> some View {
        modifier(SettingsAlertModifier(item: item))
    }
}
