import Combine
import Foundation
import SharedSettingsKit
import UIKit

@MainActor
final class SettingsModel: ObservableObject {
    @Published private(set) var providers: [ProviderDescriptor] = []
    @Published private(set) var apps: [AppDescriptor] = []
    @Published private(set) var storage = StoragePresentation(isAvailable: false, title: "Checking", detail: "")
    @Published private(set) var isRefreshing = false
    @Published private(set) var defaultAIProviderID = ""
    @Published private(set) var defaultModelID = ""
    @Published private(set) var diagnostics: [DiagnosticPresentation] = []
    @Published private var accountCache: [ProviderIdentifier: [CredentialAccountSummary]] = [:]
    @Published private var providerErrors: [ProviderIdentifier: String] = [:]
    private var registrations: [AppRegistration] = []

    private let preferences: SharedPreferencesStore
    private let accountsStore: SharedAccountStore
    private let credentials: SharedCredentialStore
    private let registry: ProviderRegistry
    private let authentication = BiometricSecurityService()
    private var verifiedThisLaunch = false

    var biometricName: String { authentication.displayName }
    var credentialProtectionDescription: String {
        "Shared credentials stay on this device and are available after the first unlock following a restart. Interactive changes require device authentication."
    }

    init(preferences: SharedPreferencesStore = .shared, accounts: SharedAccountStore = .shared,
         credentials: SharedCredentialStore = .shared, registry: ProviderRegistry = .shared) {
        self.preferences = preferences
        self.accountsStore = accounts
        self.credentials = credentials
        self.registry = registry
    }

    func refresh() {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        // MapKit and Apple Account are not editable password providers. Their
        // native identities are managed by the system/provider, never copied here.
        providers = registry.allProviders().filter { $0.id != .appleAccount }
            .sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
        apps = AppDescriptor.allKnownApps.sorted {
            $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending
        }
        accountCache = [:]
        providerErrors = [:]
        var keychainAvailable = false
        do {
            _ = try credentials.containsCredential(for: ProviderIdentifier(rawValue: "diagnostics.permission-probe"))
            if !verifiedThisLaunch, preferences.isAppGroupAccessible {
                let descriptor = AppDescriptor(id: "settings", displayName: "iTorah Settings",
                    bundleIdentifier: "com.itorah.settings", iconSymbol: "gearshape.fill",
                    summary: "Shared account settings", expectedProviders: providers.map(\.id))
                _ = try SharedAppClient(app: descriptor, credentials: credentials, preferences: preferences)
                    .connect(version: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
                verifiedThisLaunch = true
            }
            keychainAvailable = true
        } catch {
            // Details are safe SDK messages, never Keychain item values.
            diagnostics = [.init(id: "keychain-error", title: "Keychain", value: error.localizedDescription)]
        }
        let available = preferences.isAppGroupAccessible && keychainAvailable
        storage = .init(isAvailable: available,
                        title: available ? "Available" : "Unavailable",
                        detail: available ? "Shared storage is available on this device."
                        : "This app could not access the shared container. Check the app's signed capabilities.")
        if preferences.isAppGroupAccessible {
            do {
                try preferences.registerApp(bundleIdentifier: Bundle.main.bundleIdentifier ?? "com.itorah.settings",
                                            displayName: "iTorah Settings",
                                            version: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
                registrations = try preferences.observedRegisteredApps()
            } catch {
                registrations = []
                storage.detail = error.localizedDescription
            }
        } else {
            registrations = []
        }
        for provider in providers {
            do {
                accountCache[provider.id] = try accountsStore.accounts(for: provider.id).map {
                    .init(id: $0.accountID, displayName: $0.displayName, isDefault: $0.isDefault,
                          modifiedAt: $0.updatedAt, endpoint: $0.endpoint.absoluteString,
                          requiresEndpointConfirmation: $0.requiresEndpointConfirmation)
                }
            } catch {
                providerErrors[provider.id] = error.localizedDescription
            }
        }
        defaultAIProviderID = preferences.defaultAIProvider.rawValue
        defaultModelID = preferences.defaultAIModel
        diagnostics = [
            .init(id: "container", title: "App Group", value: preferences.isAppGroupAccessible ? "Available" : "Unavailable"),
            .init(id: "keychain", title: "Shared Keychain", value: keychainAvailable ? "Available" : "Unavailable"),
            .init(id: "group", title: "App Group Identifier", value: SharedPreferencesStore.defaultAppGroupName),
            .init(id: "version", title: "Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""),
            .init(id: "build", title: "Build", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""),
        ]
    }

    func accounts(for provider: ProviderIdentifier) -> [CredentialAccountSummary] { accountCache[provider] ?? [] }

    func providerStatus(_ id: ProviderIdentifier) -> String {
        if id == .appleMaps { return "Uses App Permissions" }
        if providerErrors[id] != nil { return "Unavailable" }
        if accounts(for: id).contains(where: \.requiresEndpointConfirmation) { return "Endpoint Approval Required" }
        return accounts(for: id).isEmpty ? "Not Configured" : "Configured"
    }

    func appStatus(_ app: AppDescriptor) -> String {
        registrations.contains { $0.bundleIdentifier == app.bundleIdentifier } ? "Last Seen" : "Not Connected"
    }

    func appLastSeen(_ app: AppDescriptor) -> Date? {
        registrations.first { $0.bundleIdentifier == app.bundleIdentifier }?.lastSeenAt
    }

    func effectiveEndpoint(for provider: ProviderDescriptor, accountID: String?) -> String {
        if let accountID, let account = accounts(for: provider.id).first(where: { $0.id == accountID }) {
            return account.endpoint
        }
        return provider.defaultBaseURL?.absoluteString ?? ""
    }

    func revealCredential(provider: ProviderDescriptor, accountID: String) async throws -> String {
        try await authorize()
        let reference = CredentialReference(providerID: provider.id, accountID: accountID)
        if let record = try accountsStore.record(for: reference) { return record.secret }
        throw SharedSettingsError.accountNotFound
    }

    func saveCredential(secret: String, provider: ProviderDescriptor, accountID: String?,
                        accountName: String, endpoint: String) async throws {
        guard let url = URL(string: endpoint) else { throw SharedSettingsError.invalidEndpoint }
        let approved = try EndpointSecurity.validate(url)
        guard !secret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw SharedSettingsError.invalidCredential
        }
        // Endpoint changes require an explicit confirmation in CredentialEditorView.
        try await authorize()
        let reference = CredentialReference(providerID: provider.id, accountID: accountID ?? UUID().uuidString.lowercased())
        do {
            if let existing = try accountsStore.record(for: reference), existing.kind != .apiKey {
                // Re-entering a key must not erase an OAuth refresh token/client binding.
                throw SharedSettingsError.invalidCredential
            }
        } catch SharedSettingsError.legacyCredentialRequiresMigration {
            // An explicitly re-entered replacement may safely upgrade a raw legacy item.
        }
        try accountsStore.save(CredentialRecord(reference: reference, secret: secret, approvedEndpoint: approved),
                               displayName: accountName)
        refresh()
    }

    func confirmLegacyEndpoint(provider: ProviderDescriptor, accountID: String,
                               accountName: String, endpoint: String) async throws {
        guard accountID == "primary" else { throw SharedSettingsError.invalidIdentifier }
        guard let url = URL(string: endpoint) else { throw SharedSettingsError.invalidEndpoint }
        let approved = try EndpointSecurity.validate(url)
        try await authorize()
        try accountsStore.confirmLegacyPrimary(for: provider.id, displayName: accountName,
                                               approvedEndpoint: approved)
        refresh()
    }

    func deleteCredential(provider: ProviderDescriptor, accountID: String) async throws {
        try await authorize()
        try accountsStore.delete(CredentialReference(providerID: provider.id, accountID: accountID))
        refresh()
    }

    func validateCredential(provider: ProviderDescriptor, accountID: String) async throws -> String {
        try await authorize()
        let reference = CredentialReference(providerID: provider.id, accountID: accountID)
        guard let record = try accountsStore.record(for: reference) else { throw SharedSettingsError.accountNotFound }
        // The endpoint is part of the Keychain record; editable shared defaults
        // cannot redirect an existing credential to an unapproved host.
        let secret = try credentials.credential(for: reference, destination: record.approvedEndpoint)
        guard let secret else { throw SharedSettingsError.accountNotFound }
        return try await ProviderValidationService.validate(provider: provider.id, secret: secret,
                                                            endpoint: record.approvedEndpoint)
    }

    func selectDefaultAccount(provider: ProviderDescriptor, accountID: String) async throws {
        try await authorize()
        try accountsStore.setDefaultAccount(CredentialReference(providerID: provider.id, accountID: accountID))
        refresh()
    }

    func addCustomProvider(name: String, endpoint: String) async throws {
        guard let url = URL(string: endpoint) else { throw SharedSettingsError.invalidEndpoint }
        let approved = try EndpointSecurity.validate(url)
        let label = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !label.isEmpty, label.count <= 100 else { throw SharedSettingsError.invalidDisplayName }
        try await authorize()
        // Stable random identifiers avoid collisions between labels and scripts.
        let identifier = ProviderIdentifier(rawValue: "ai.custom.\(UUID().uuidString.lowercased())")
        try registry.registerCustom(ProviderDescriptor(id: identifier, category: .ai, displayName: label,
                    description: "OpenAI-compatible service", symbolName: "server.rack",
                    defaultBaseURL: approved, isCustomBaseURLAllowed: true))
        refresh()
    }

    func saveDefaults(providerID: String, modelID: String) throws {
        let provider = ProviderIdentifier(rawValue: providerID)
        guard providers.contains(where: { $0.id == provider && $0.category == .ai }) else {
            throw SharedSettingsError.invalidIdentifier
        }
        try preferences.setAIDefaults(provider: provider, model: modelID.trimmingCharacters(in: .whitespacesAndNewlines),
                                     fallback: preferences.fallbackAIProvider)
        refresh()
    }

    private func authorize() async throws {
        try Task.checkCancellation()
        try await authentication.authenticate()
        try Task.checkCancellation()
        guard UIApplication.shared.applicationState != .background else { throw CancellationError() }
    }
}
