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

    /// The providers people defined, in any app, read now. Unlike `providers(in:)` it throws
    /// when they cannot be read, so that "unreadable" is never shown as "there are none".
    public func customProviders() throws -> [ProviderDescriptor] {
        try preferences.allKeys(withPrefix: "customProvider.").compactMap { key in
            guard let descriptor = try preferences.readCodable(ProviderDescriptor.self, key: key) else { return nil }
            try validateCustom(descriptor)
            guard key == "customProvider.\(descriptor.id.rawValue)" else { throw SharedSettingsError.invalidIdentifier }
            return descriptor
        }
    }

    private func refreshCustomProviders() {
        do {
            let saved = try customProviders()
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
        // MARK: - AI Providers
        register(ProviderDescriptor(
            id: .openAI,
            category: .ai,
            displayName: "OpenAI",
            description: "Language, reasoning, and multimodal model APIs.",
            symbolName: "cpu",
            defaultBaseURL: URL(string: "https://api.openai.com/v1"),
            isCustomBaseURLAllowed: true,
            helpURL: URL(string: "https://platform.openai.com/api-keys"),
            consumingAppIds: ["hanlin", "pinkha", "chavrusatext", "maktabah"]
        ))

        register(ProviderDescriptor(
            id: .gemini,
            category: .ai,
            displayName: "Google Gemini",
            description: "High-speed multimodal and deep reasoning models from Google.",
            symbolName: "sparkles",
            defaultBaseURL: URL(string: "https://generativelanguage.googleapis.com"),
            isCustomBaseURLAllowed: true,
            helpURL: URL(string: "https://aistudio.google.com/app/apikey"),
            consumingAppIds: ["hanlin", "pinkha", "chavrusatext"]
        ))

        register(ProviderDescriptor(
            id: .anthropic,
            category: .ai,
            displayName: "Anthropic Claude",
            description: "Claude language, reasoning, and coding model APIs.",
            symbolName: "brain.head.profile",
            defaultBaseURL: URL(string: "https://api.anthropic.com/v1"),
            isCustomBaseURLAllowed: true,
            helpURL: URL(string: "https://console.anthropic.com/settings/keys"),
            consumingAppIds: ["hanlin", "pinkha"]
        ))

        register(ProviderDescriptor(
            id: .deepSeek,
            category: .ai,
            displayName: "DeepSeek",
            description: "Language and reasoning model APIs.",
            symbolName: "waveform.path.ecg",
            defaultBaseURL: URL(string: "https://api.deepseek.com/v1"),
            isCustomBaseURLAllowed: true,
            helpURL: URL(string: "https://platform.deepseek.com/api_keys"),
            consumingAppIds: ["hanlin"]
        ))

        register(ProviderDescriptor(
            id: .zhipuAI,
            category: .ai,
            displayName: "Zhipu AI (GLM)",
            description: "Bilingual GLM reasoning and multimodal foundational models.",
            symbolName: "network",
            defaultBaseURL: URL(string: "https://open.bigmodel.cn/api/paas/v4"),
            isCustomBaseURLAllowed: true,
            helpURL: URL(string: "https://bigmodel.cn/usercenter/proj-mgmt/apikeys"),
            consumingAppIds: ["hanlin"]
        ))

        register(ProviderDescriptor(
            id: .qwen,
            category: .ai,
            displayName: "Qwen (DashScope)",
            description: "Alibaba Cloud large language and visual understanding models.",
            symbolName: "cloud.fill",
            defaultBaseURL: URL(string: "https://dashscope.aliyuncs.com/compatible-mode/v1"),
            isCustomBaseURLAllowed: true,
            helpURL: URL(string: "https://dashscope.console.aliyun.com/apiKey"),
            consumingAppIds: ["hanlin"]
        ))

        register(ProviderDescriptor(
            id: .siliconCloud,
            category: .ai,
            displayName: "SiliconCloud",
            description: "High-throughput cloud inference for open-source AI models.",
            symbolName: "bolt.horizontal.fill",
            defaultBaseURL: URL(string: "https://api.siliconflow.cn/v1"),
            isCustomBaseURLAllowed: true,
            helpURL: URL(string: "https://cloud.siliconflow.cn/account/ak"),
            consumingAppIds: ["hanlin"]
        ))

        register(ProviderDescriptor(
            id: .groq,
            category: .ai,
            displayName: "Groq",
            description: "Ultra-low-latency LPU inference for open models.",
            symbolName: "bolt.fill",
            defaultBaseURL: URL(string: "https://api.groq.com/openai/v1"),
            isCustomBaseURLAllowed: true,
            helpURL: URL(string: "https://console.groq.com/keys"),
            consumingAppIds: ["hanlin"]
        ))

        register(ProviderDescriptor(
            id: .ollama,
            category: .ai,
            displayName: "Ollama (Local)",
            description: "Connect to your own model server using an explicit HTTPS endpoint. Local service addresses are device-specific.",
            symbolName: "desktopcomputer",
            defaultBaseURL: nil,
            isCustomBaseURLAllowed: true,
            helpURL: URL(string: "https://ollama.com"),
            consumingAppIds: ["hanlin"]
        ))

        // MARK: - Search Providers
        register(ProviderDescriptor(
            id: .tavily,
            category: .search,
            displayName: "Tavily Search",
            description: "Search API engineered specifically for AI research and fact-gathering.",
            symbolName: "magnifyingglass.circle",
            defaultBaseURL: URL(string: "https://api.tavily.com"),
            isCustomBaseURLAllowed: true,
            helpURL: URL(string: "https://app.tavily.com/home"),
            consumingAppIds: ["hanlin", "maktabah"]
        ))

        register(ProviderDescriptor(
            id: .bochaAI,
            category: .search,
            displayName: "Bocha AI Search",
            description: "Web search engine API optimized for AI agent applications.",
            symbolName: "globe",
            defaultBaseURL: URL(string: "https://api.bochaai.com/v1"),
            isCustomBaseURLAllowed: true,
            helpURL: URL(string: "https://open.bochaai.com/api-keys"),
            consumingAppIds: ["hanlin"]
        ))

        register(ProviderDescriptor(
            id: .zhipuSearch,
            category: .search,
            displayName: "Zhipu Web Search",
            description: "Integrated search indexing for GLM models.",
            symbolName: "doc.text.magnifyingglass",
            defaultBaseURL: URL(string: "https://open.bigmodel.cn/api/paas/v4/web_search"),
            isCustomBaseURLAllowed: true,
            helpURL: URL(string: "https://bigmodel.cn"),
            consumingAppIds: ["hanlin"]
        ))

        // MARK: - Developer Services
        register(ProviderDescriptor(
            id: .gitHub,
            category: .tool,
            displayName: "GitHub",
            description: "Personal access tokens for source code search and repository tools.",
            symbolName: "hammer",
            defaultBaseURL: URL(string: "https://api.github.com"),
            isCustomBaseURLAllowed: true,
            helpURL: URL(string: "https://github.com/settings/tokens"),
            consumingAppIds: ["hanlin"]
        ))

        register(ProviderDescriptor(
            id: .appleMaps,
            category: .tool,
            displayName: "Apple Maps",
            description: "Native MapKit uses the app's platform permissions; no personal API key is required.",
            symbolName: "map",
            defaultBaseURL: nil,
            isCustomBaseURLAllowed: false,
            helpURL: nil,
            consumingAppIds: ["hanlin"]
        ))

        register(ProviderDescriptor(
            id: .amap,
            category: .tool,
            displayName: "Amap (AutoNavi)",
            description: "Location and map services for regional navigation.",
            symbolName: "location.north.circle",
            defaultBaseURL: URL(string: "https://restapi.amap.com"),
            isCustomBaseURLAllowed: true,
            helpURL: URL(string: "https://console.amap.com"),
            consumingAppIds: ["hanlin"]
        ))

        // MARK: - Accounts
        register(ProviderDescriptor(
            id: .appleAccount,
            category: .account,
            displayName: "Apple Account / iCloud",
            description: "Sign in through Apple's system authentication in each participating app. Apple Account passwords are not collected or shared.",
            symbolName: "applelogo",
            consumingAppIds: ["hanlin", "pinkha", "chavrusatext", "maktabah"]
        ))
    }
}
