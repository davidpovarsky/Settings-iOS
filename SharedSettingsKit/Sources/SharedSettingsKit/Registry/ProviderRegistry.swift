import Foundation

/// Central registry mapping stable `ProviderIdentifier`s to rich provider metadata.
public final class ProviderRegistry: @unchecked Sendable {
    public static let shared = ProviderRegistry()

    private let lock = NSLock()
    private var providers: [ProviderIdentifier: ProviderDescriptor] = [:]
    private let preferences: SharedPreferencesStore
    private var registryFailure: String?

    public init(preferences: SharedPreferencesStore = .shared) {
        self.preferences = preferences
        registerDefaultProviders()
        refreshCustomProviders()
    }

    public var lastPersistenceFailure: String? {
        lock.lock(); defer { lock.unlock() }
        return registryFailure
    }

    /// Call for user-created providers. It persists across launches and participating apps.
    public func registerCustom(_ descriptor: ProviderDescriptor) throws {
        try validateCustom(descriptor)
        try preferences.writeCodable(descriptor, key: "customProvider.\(descriptor.id.rawValue)")
        register(descriptor)
    }

    private func validateCustom(_ descriptor: ProviderDescriptor) throws {
        guard descriptor.id.rawValue.hasPrefix("ai.custom."), descriptor.category == .ai,
              descriptor.id.rawValue.count > "ai.custom.".count,
              !descriptor.displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              descriptor.displayName.count <= 100, let endpoint = descriptor.defaultBaseURL else {
            throw SharedSettingsError.invalidIdentifier
        }
        try CredentialReference(providerID: descriptor.id).validate()
        _ = try EndpointSecurity.validate(endpoint)
    }

    public func removeCustom(_ id: ProviderIdentifier) throws {
        guard id.rawValue.hasPrefix("ai.custom.") else { throw SharedSettingsError.invalidIdentifier }
        try preferences.writeObject(nil, forKey: "customProvider.\(id.rawValue)")
        lock.lock(); defer { lock.unlock() }
        providers.removeValue(forKey: id)
    }

    private func refreshCustomProviders() {
        do {
            let saved: [ProviderDescriptor] = try preferences.allKeys(withPrefix: "customProvider.").compactMap { key in
                guard let descriptor = try preferences.readCodable(ProviderDescriptor.self, key: key) else { return nil }
                try validateCustom(descriptor)
                guard key == "customProvider.\(descriptor.id.rawValue)" else { throw SharedSettingsError.invalidIdentifier }
                return descriptor
            }
            lock.lock(); defer { lock.unlock() }
            providers = providers.filter { !$0.key.rawValue.hasPrefix("ai.custom.") }
            for descriptor in saved { providers[descriptor.id] = descriptor }
            registryFailure = nil
        } catch {
            lock.lock(); defer { lock.unlock() }
            registryFailure = SharedCredentialStore.safeDescription(error)
        }
    }

    public func register(_ descriptor: ProviderDescriptor) {
        lock.lock()
        defer { lock.unlock() }
        providers[descriptor.id] = descriptor
    }

    public func descriptor(for id: ProviderIdentifier) -> ProviderDescriptor? {
        if id.rawValue.hasPrefix("ai.custom.") { refreshCustomProviders() }
        lock.lock()
        defer { lock.unlock() }
        return providers[id]
    }

    public func allProviders() -> [ProviderDescriptor] {
        refreshCustomProviders()
        lock.lock()
        defer { lock.unlock() }
        return Array(providers.values)
    }

    public func providers(in category: ProviderCategory) -> [ProviderDescriptor] {
        refreshCustomProviders()
        lock.lock()
        defer { lock.unlock() }
        return providers.values
            .filter { $0.category == category }
            .sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
    }

    private func registerDefaultProviders() {
        for entry in ITorahBrandCatalog.providers {
            register(entry.makeDescriptor())
        }
    }
}
