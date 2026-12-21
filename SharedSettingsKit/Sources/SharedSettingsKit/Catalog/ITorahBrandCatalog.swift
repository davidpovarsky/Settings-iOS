import Foundation

// MARK: - Localized Brand Text

/// Bilingual (English + Hebrew) value stored directly in the central catalog so any
/// app name, description, title, or label can be updated in a single line.
public struct ITorahLocalizedText: Hashable, Codable, Sendable {
    public let en: String
    public let he: String

    public init(en: String, he: String) {
        self.en = en
        self.he = he
    }

    public init(universal: String) {
        self.en = universal
        self.he = universal
    }

    /// Resolves to Hebrew when the app's active localization is Hebrew, otherwise English.
    public var localized: String {
        let preferred = Bundle.main.preferredLocalizations.first
            ?? Locale.preferredLanguages.first
            ?? "en"
        return localized(for: preferred)
    }

    /// Deterministic lookup for tests or explicit locale rendering.
    public func localized(for languageCode: String) -> String {
        let lower = languageCode.lowercased()
        if lower.hasPrefix("he") || lower.hasPrefix("iw") {
            return he
        }
        return en
    }

    /// Returns true if either English or Hebrew matches a user search query.
    public func matchesSearch(_ query: String) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }
        return en.localizedStandardContains(trimmed) || he.localizedStandardContains(trimmed)
    }
}

// MARK: - Semantic Badge Colors & Image Assets

/// Semantic Apple system badge palette (pure Foundation so SharedSettingsKit stays UI-framework-free).
public enum ITorahSystemBadgeColor: String, Hashable, Codable, Sendable, CaseIterable {
    case blue
    case indigo
    case purple
    case teal
    case cyan
    case green
    case orange
    case red
    case gray
}

/// Unified icon/image source for apps and providers in the central catalog.
public enum ITorahBrandAsset: Hashable, Codable, Sendable {
    /// Image set in the host app's `Assets.xcassets` (e.g. `"AppIconPinkha"`, `"AppIconMaktabah"`).
    case appAsset(String)
    /// Image set in `HanlinAssets` (supports optional dark-mode variant).
    case hanlinAsset(light: String, dark: String? = nil)
    /// Flat Apple iOS Settings-style SF Symbol badge.
    case systemBadge(symbol: String, color: ITorahSystemBadgeColor)
}

// MARK: - Central Brand, Apps & Providers Catalog

/// **Single Source of Truth** for every iTorah app identity, description, icon, brand image,
/// and provider definition across `SharedSettingsKit` and `iTorahSettings`.
///
/// Edit any name, Hebrew/English copy, description, bundle ID, icon, or image asset here once
/// and every screen in the app updates automatically.
public enum ITorahBrandCatalog {

    // MARK: Host App (Account / Settings App)

    public struct HostAppIdentity: Hashable, Sendable {
        public let id: String
        public let bundleIdentifier: String
        public let displayName: ITorahLocalizedText
        public let settingsTitle: ITorahLocalizedText
        public let tagline: ITorahLocalizedText
        public let appIconAssetName: String
        public let systemSymbol: String
        public let badgeColor: ITorahSystemBadgeColor
    }

    public static let hostApp = HostAppIdentity(
        id: "settings",
        bundleIdentifier: "com.itorah.settings",
        displayName: ITorahLocalizedText(en: "iTorah Account", he: "חשבון iTorah"),
        settingsTitle: ITorahLocalizedText(en: "Settings", he: "הגדרות"),
        tagline: ITorahLocalizedText(
            en: "One account for your iTorah apps and services.",
            he: "חשבון אחד לכל האפליקציות והשירותים של iTorah."
        ),
        appIconAssetName: "AppIcon",
        systemSymbol: "gearshape.fill",
        badgeColor: .gray
    )

    // MARK: Family Apps Catalog

    public struct AppEntry: Identifiable, Hashable, Sendable {
        public let id: String
        public let legacyIDs: [String]
        public let bundleIdentifier: String
        public let name: ITorahLocalizedText
        public let summary: ITorahLocalizedText
        public let icon: ITorahBrandAsset
        public let fallbackSymbol: String
        public let fallbackColor: ITorahSystemBadgeColor
        public let expectedProviders: [ProviderIdentifier]
        /// Flip to `true` / `false` in one line to show or hide an app in the Apps directory.
        public let showInAppsDirectory: Bool

        public init(
            id: String,
            legacyIDs: [String] = [],
            bundleIdentifier: String,
            name: ITorahLocalizedText,
            summary: ITorahLocalizedText,
            icon: ITorahBrandAsset,
            fallbackSymbol: String,
            fallbackColor: ITorahSystemBadgeColor,
            expectedProviders: [ProviderIdentifier],
            showInAppsDirectory: Bool = true
        ) {
            self.id = id
            self.legacyIDs = legacyIDs
            self.bundleIdentifier = bundleIdentifier
            self.name = name
            self.summary = summary
            self.icon = icon
            self.fallbackSymbol = fallbackSymbol
            self.fallbackColor = fallbackColor
            self.expectedProviders = expectedProviders
            self.showInAppsDirectory = showInAppsDirectory
        }

        public func makeDescriptor() -> AppDescriptor {
            AppDescriptor(
                id: id,
                displayName: name.en,
                bundleIdentifier: bundleIdentifier,
                iconSymbol: fallbackSymbol,
                summary: summary.en,
                expectedProviders: expectedProviders
            )
        }
    }

    // Individual app entries — edit names, descriptions, icons, or visibility here in one place.

    public static let hanlinApp = AppEntry(
        id: "hanlin",
        legacyIDs: ["chavrusachat"],
        bundleIdentifier: "com.itorah.chavrusachat",
        name: ITorahLocalizedText(en: "Hanlin AI", he: "Hanlin AI"),
        summary: ITorahLocalizedText(
            en: "AI Torah study partner & agent assistant.",
            he: "שותף ללימוד תורה ועוזר מבוסס בינה מלאכותית."
        ),
        icon: .hanlinAsset(light: "hanlin"),
        fallbackSymbol: "bubble.left.and.bubble.right.fill",
        fallbackColor: .blue,
        expectedProviders: [
            .openAI, .gemini, .anthropic, .deepSeek, .zhipuAI, .qwen, .siliconCloud,
            .tavily, .bochaAI, .gitHub, .appleMaps, .amap
        ],
        showInAppsDirectory: true
    )

    public static let pinkhaApp = AppEntry(
        id: "pinkha",
        legacyIDs: ["chavrusanotes"],
        bundleIdentifier: "io.anytype.app.NA6HPWARQ2",
        name: ITorahLocalizedText(en: "Pinkha Notes", he: "פנקחא"),
        summary: ITorahLocalizedText(
            en: "Torah notebook, inspector & study companion.",
            he: "מחברת תורנית וכלי עזר ללימוד ולעיון."
        ),
        icon: .appAsset("AppIconPinkha"),
        fallbackSymbol: "note.text",
        fallbackColor: .orange,
        expectedProviders: [.openAI, .gemini, .anthropic],
        showInAppsDirectory: true
    )

    public static let maayanotApp = AppEntry(
        id: "maktabah",
        legacyIDs: ["chavrusatext", "maayanot"],
        bundleIdentifier: "com.davidpovarsky.chavrusatext",
        name: ITorahLocalizedText(en: "Maayanot", he: "מעיינות"),
        summary: ITorahLocalizedText(
            en: "Offline Jewish library & Torah study database.",
            he: "ספריית ספרי קודש מלאה ללימוד ועיון גם ללא חיבור לרשת."
        ),
        icon: .appAsset("AppIconMaktabah"),
        fallbackSymbol: "books.vertical.fill",
        fallbackColor: .indigo,
        expectedProviders: [.openAI, .tavily],
        showInAppsDirectory: true
    )

    public static let zmanimApp = AppEntry(
        id: "zmanim",
        bundleIdentifier: "com.itorah.zmanim",
        name: ITorahLocalizedText(en: "iTorah Zmanim", he: "זמני היום iTorah"),
        summary: ITorahLocalizedText(
            en: "Halachic times, calendars, and live widgets.",
            he: "זמני הלכה, לוח עברי ווידג׳טים חיים."
        ),
        icon: .systemBadge(symbol: "sun.horizon.fill", color: .orange),
        fallbackSymbol: "sun.horizon.fill",
        fallbackColor: .orange,
        expectedProviders: [],
        showInAppsDirectory: true
    )

    public static let nivKeyboardApp = AppEntry(
        id: "niv",
        bundleIdentifier: "com.itorah.niv",
        name: ITorahLocalizedText(en: "Niv Keyboard", he: "מקלדת ניב"),
        summary: ITorahLocalizedText(
            en: "Smart Hebrew keyboard with AI actions.",
            he: "מקלדת עברית חכמה עם פעולות בינה מלאכותית."
        ),
        icon: .systemBadge(symbol: "keyboard.fill", color: .indigo),
        fallbackSymbol: "keyboard.fill",
        fallbackColor: .indigo,
        expectedProviders: [.openAI, .gemini, .anthropic],
        showInAppsDirectory: true
    )

    public static let hanlinMiniAppsApp = AppEntry(
        id: "hanlinminiapps",
        bundleIdentifier: "com.itorah.hanlinminiapps",
        name: ITorahLocalizedText(en: "Hanlin MiniApps", he: "מיני־אפליקציות Hanlin"),
        summary: ITorahLocalizedText(
            en: "Interactive mini-apps and automations.",
            he: "מיני־אפליקציות אינטראקטיביות ואוטומציות."
        ),
        icon: .systemBadge(symbol: "square.grid.2x2.fill", color: .purple),
        fallbackSymbol: "square.grid.2x2.fill",
        fallbackColor: .purple,
        expectedProviders: [.openAI, .gemini, .anthropic],
        showInAppsDirectory: true
    )

    public static let vreaderApp = AppEntry(
        id: "vreader",
        bundleIdentifier: "com.itorah.vreader",
        name: ITorahLocalizedText(en: "VReader iTorah", he: "VReader iTorah"),
        summary: ITorahLocalizedText(
            en: "Document and book reader for iTorah.",
            he: "קורא מסמכים וספרים מבית iTorah."
        ),
        icon: .systemBadge(symbol: "book.pages.fill", color: .teal),
        fallbackSymbol: "book.pages.fill",
        fallbackColor: .teal,
        expectedProviders: [],
        showInAppsDirectory: false
    )

    public static let cherriApp = AppEntry(
        id: "cherri",
        bundleIdentifier: "com.davidpovarsky.cherri",
        name: ITorahLocalizedText(en: "iTorah Cherri", he: "iTorah Cherri"),
        summary: ITorahLocalizedText(
            en: "Shortcuts compiler and automation toolkit.",
            he: "מהדר קיצורי דרך וכלי אוטומציה."
        ),
        icon: .systemBadge(symbol: "bolt.horizontal.circle.fill", color: .red),
        fallbackSymbol: "bolt.horizontal.circle.fill",
        fallbackColor: .red,
        expectedProviders: [],
        showInAppsDirectory: false
    )

    public static let oneBusAwayApp = AppEntry(
        id: "onebusaway",
        legacyIDs: ["lykta"],
        bundleIdentifier: "com.davidpovarsky.onebusawayisrael",
        name: ITorahLocalizedText(en: "OneBusAway Israel", he: "תחבורה ציבורית"),
        summary: ITorahLocalizedText(
            en: "Real-time Israeli public transit arrivals and routes.",
            he: "זמני הגעה ומסלולי תחבורה ציבורית בזמן אמת."
        ),
        icon: .systemBadge(symbol: "tram.fill", color: .green),
        fallbackSymbol: "tram.fill",
        fallbackColor: .green,
        expectedProviders: [],
        showInAppsDirectory: false
    )

    public static let purelineApp = AppEntry(
        id: "pureline",
        bundleIdentifier: "com.davidpovarsky.pureline",
        name: ITorahLocalizedText(en: "Pureline", he: "Pureline"),
        summary: ITorahLocalizedText(
            en: "Content filtering and safe browsing protection.",
            he: "שירות סינון תכנים וגלישה בטוחה."
        ),
        icon: .systemBadge(symbol: "shield.lefthalf.filled", color: .green),
        fallbackSymbol: "shield.lefthalf.filled",
        fallbackColor: .green,
        expectedProviders: [],
        showInAppsDirectory: false
    )

    public static let conduitApp = AppEntry(
        id: "conduit",
        bundleIdentifier: "com.itorah.conduit.companion",
        name: ITorahLocalizedText(en: "iTorah Conduit", he: "iTorah Conduit"),
        summary: ITorahLocalizedText(
            en: "Location and device context bridge for AI agents.",
            he: "גשר מיקום והקשר מכשיר עבור סוכני AI."
        ),
        icon: .systemBadge(symbol: "location.fill", color: .blue),
        fallbackSymbol: "location.fill",
        fallbackColor: .blue,
        expectedProviders: [],
        showInAppsDirectory: false
    )

    public static let notebookHebrewApp = AppEntry(
        id: "notebookhebrew",
        bundleIdentifier: "com.davidpovarsky.NotebookHebrew",
        name: ITorahLocalizedText(en: "Notebook Hebrew", he: "מחברת עברית"),
        summary: ITorahLocalizedText(
            en: "Hebrew handwriting and study notebook.",
            he: "מחברת כתיבה ולימוד בעברית."
        ),
        icon: .systemBadge(symbol: "book.closed.fill", color: .orange),
        fallbackSymbol: "book.closed.fill",
        fallbackColor: .orange,
        expectedProviders: [],
        showInAppsDirectory: false
    )

    public static let gsdApp = AppEntry(
        id: "gsd",
        bundleIdentifier: "com.itorah.gsd",
        name: ITorahLocalizedText(en: "GSD Tasks", he: "משימות GSD"),
        summary: ITorahLocalizedText(
            en: "Task management synced with iTorah Account.",
            he: "ניהול משימות מסונכרן עם חשבון iTorah."
        ),
        icon: .systemBadge(symbol: "checkmark.circle.fill", color: .teal),
        fallbackSymbol: "checkmark.circle.fill",
        fallbackColor: .teal,
        expectedProviders: [],
        showInAppsDirectory: false
    )

    public static let lorvexApp = AppEntry(
        id: "lorvex",
        bundleIdentifier: "com.itorah.lorvex",
        name: ITorahLocalizedText(en: "Lorvex AI Planner", he: "Lorvex AI Planner"),
        summary: ITorahLocalizedText(
            en: "AI daily planner and calendar assistant.",
            he: "מתכנן יומי ועוזר יומן מבוסס AI."
        ),
        icon: .systemBadge(symbol: "calendar.badge.clock", color: .blue),
        fallbackSymbol: "calendar.badge.clock",
        fallbackColor: .blue,
        expectedProviders: [],
        showInAppsDirectory: false
    )

    /// Every known app in the iTorah ecosystem.
    public static let allApps: [AppEntry] = [
        hanlinApp,
        pinkhaApp,
        maayanotApp,
        zmanimApp,
        nivKeyboardApp,
        hanlinMiniAppsApp,
        vreaderApp,
        cherriApp,
        oneBusAwayApp,
        purelineApp,
        conduitApp,
        notebookHebrewApp,
        gsdApp,
        lorvexApp,
    ]

    /// Apps currently surfaced in the Account app's Apps directory.
    public static var visibleApps: [AppEntry] {
        allApps.filter(\.showInAppsDirectory)
    }

    public static func app(id: String) -> AppEntry? {
        let lower = id.lowercased()
        return allApps.first { entry in
            entry.id.lowercased() == lower || entry.legacyIDs.contains { $0.lowercased() == lower }
        }
    }

    public static func app(bundleIdentifier: String) -> AppEntry? {
        allApps.first { $0.bundleIdentifier == bundleIdentifier }
    }

    // MARK: Service Providers Catalog

    public struct ProviderEntry: Identifiable, Hashable, Sendable {
        public let id: ProviderIdentifier
        public let category: ProviderCategory
        public let name: ITorahLocalizedText
        public let description: ITorahLocalizedText
        public let brandAsset: ITorahBrandAsset?
        public let fallbackSymbol: String
        public let fallbackColor: ITorahSystemBadgeColor
        public let defaultBaseURL: String?
        public let helpURL: String?
        public let isCustomBaseURLAllowed: Bool
        public let consumingAppIds: [String]

        public func makeDescriptor() -> ProviderDescriptor {
            ProviderDescriptor(
                id: id,
                category: category,
                displayName: name.en,
                description: description.en,
                symbolName: fallbackSymbol,
                defaultBaseURL: defaultBaseURL.flatMap(URL.init(string:)),
                isCustomBaseURLAllowed: isCustomBaseURLAllowed,
                helpURL: helpURL.flatMap(URL.init(string:)),
                consumingAppIds: consumingAppIds
            )
        }
    }

    public static let providers: [ProviderEntry] = [
        // MARK: AI Providers
        ProviderEntry(
            id: .openAI,
            category: .ai,
            name: ITorahLocalizedText(universal: "OpenAI"),
            description: ITorahLocalizedText(
                en: "Language, reasoning, and multimodal model APIs.",
                he: "ממשקי API למודלי שפה, חשיבה והבנת תוכן רב־אופני."
            ),
            brandAsset: .hanlinAsset(light: "openai", dark: "openai_dark"),
            fallbackSymbol: "cpu",
            fallbackColor: .indigo,
            defaultBaseURL: "https://api.openai.com/v1",
            helpURL: "https://platform.openai.com/api-keys",
            isCustomBaseURLAllowed: true,
            consumingAppIds: ["hanlin", "pinkha", "chavrusatext", "maktabah", "niv", "hanlinminiapps"]
        ),
        ProviderEntry(
            id: .gemini,
            category: .ai,
            name: ITorahLocalizedText(universal: "Google Gemini"),
            description: ITorahLocalizedText(
                en: "High-speed multimodal and deep reasoning models from Google.",
                he: "מודלים של Google להבנת תוכן רב־אופני ולחשיבה מעמיקה."
            ),
            brandAsset: .hanlinAsset(light: "google"),
            fallbackSymbol: "sparkles",
            fallbackColor: .blue,
            defaultBaseURL: "https://generativelanguage.googleapis.com",
            helpURL: "https://aistudio.google.com/app/apikey",
            isCustomBaseURLAllowed: true,
            consumingAppIds: ["hanlin", "pinkha", "chavrusatext", "niv", "hanlinminiapps"]
        ),
        ProviderEntry(
            id: .anthropic,
            category: .ai,
            name: ITorahLocalizedText(universal: "Anthropic Claude"),
            description: ITorahLocalizedText(
                en: "Claude language, reasoning, and coding model APIs.",
                he: "ממשקי API של Claude לשפה, חשיבה ותכנות."
            ),
            brandAsset: .hanlinAsset(light: "claude"),
            fallbackSymbol: "brain.head.profile",
            fallbackColor: .orange,
            defaultBaseURL: "https://api.anthropic.com/v1",
            helpURL: "https://console.anthropic.com/settings/keys",
            isCustomBaseURLAllowed: true,
            consumingAppIds: ["hanlin", "pinkha", "niv", "hanlinminiapps"]
        ),
        ProviderEntry(
            id: .deepSeek,
            category: .ai,
            name: ITorahLocalizedText(universal: "DeepSeek"),
            description: ITorahLocalizedText(
                en: "Language and reasoning model APIs.",
                he: "ממשקי API למודלי שפה וחשיבה."
            ),
            brandAsset: .hanlinAsset(light: "deepseek"),
            fallbackSymbol: "waveform.path.ecg",
            fallbackColor: .blue,
            defaultBaseURL: "https://api.deepseek.com/v1",
            helpURL: "https://platform.deepseek.com/api_keys",
            isCustomBaseURLAllowed: true,
            consumingAppIds: ["hanlin"]
        ),
        ProviderEntry(
            id: .zhipuAI,
            category: .ai,
            name: ITorahLocalizedText(universal: "Zhipu AI (GLM)"),
            description: ITorahLocalizedText(
                en: "Bilingual GLM reasoning and multimodal foundational models.",
                he: "מודלים מסדרת GLM לחשיבה ולהבנת תוכן רב־אופני."
            ),
            brandAsset: .hanlinAsset(light: "zhipuai", dark: "zhipuai_dark"),
            fallbackSymbol: "network",
            fallbackColor: .cyan,
            defaultBaseURL: "https://open.bigmodel.cn/api/paas/v4",
            helpURL: "https://bigmodel.cn/usercenter/proj-mgmt/apikeys",
            isCustomBaseURLAllowed: true,
            consumingAppIds: ["hanlin"]
        ),
        ProviderEntry(
            id: .qwen,
            category: .ai,
            name: ITorahLocalizedText(universal: "Qwen (DashScope)"),
            description: ITorahLocalizedText(
                en: "Alibaba Cloud large language and visual understanding models.",
                he: "מודלי שפה והבנה חזותית של Alibaba Cloud."
            ),
            brandAsset: .hanlinAsset(light: "qwen"),
            fallbackSymbol: "cloud.fill",
            fallbackColor: .purple,
            defaultBaseURL: "https://dashscope.aliyuncs.com/compatible-mode/v1",
            helpURL: "https://dashscope.console.aliyun.com/apiKey",
            isCustomBaseURLAllowed: true,
            consumingAppIds: ["hanlin"]
        ),
        ProviderEntry(
            id: .siliconCloud,
            category: .ai,
            name: ITorahLocalizedText(universal: "SiliconCloud"),
            description: ITorahLocalizedText(
                en: "High-throughput cloud inference for open-source AI models.",
                he: "שירות ענן להרצת מודלי בינה מלאכותית פתוחים."
            ),
            brandAsset: .hanlinAsset(light: "siliconflow"),
            fallbackSymbol: "bolt.horizontal.fill",
            fallbackColor: .indigo,
            defaultBaseURL: "https://api.siliconflow.cn/v1",
            helpURL: "https://cloud.siliconflow.cn/account/ak",
            isCustomBaseURLAllowed: true,
            consumingAppIds: ["hanlin"]
        ),
        ProviderEntry(
            id: .groq,
            category: .ai,
            name: ITorahLocalizedText(universal: "Groq"),
            description: ITorahLocalizedText(
                en: "Ultra-low-latency LPU inference for open models.",
                he: "שירות להרצה מהירה של מודלים פתוחים."
            ),
            brandAsset: nil,
            fallbackSymbol: "bolt.fill",
            fallbackColor: .orange,
            defaultBaseURL: "https://api.groq.com/openai/v1",
            helpURL: "https://console.groq.com/keys",
            isCustomBaseURLAllowed: true,
            consumingAppIds: ["hanlin"]
        ),
        ProviderEntry(
            id: .ollama,
            category: .ai,
            name: ITorahLocalizedText(en: "Ollama (Local)", he: "Ollama (מקומי)"),
            description: ITorahLocalizedText(
                en: "Connect to your own model server using an explicit HTTPS endpoint. Local service addresses are device-specific.",
                he: "אפשר להתחבר לשרת המודלים שלך באמצעות כתובת HTTPS מפורשת. כתובות של שירותים מקומיים תלויות במכשיר."
            ),
            brandAsset: .hanlinAsset(light: "lm_studio", dark: "lm_studio_dark"),
            fallbackSymbol: "desktopcomputer",
            fallbackColor: .gray,
            defaultBaseURL: nil,
            helpURL: "https://ollama.com",
            isCustomBaseURLAllowed: true,
            consumingAppIds: ["hanlin"]
        ),

        // MARK: Search Providers
        ProviderEntry(
            id: .tavily,
            category: .search,
            name: ITorahLocalizedText(universal: "Tavily Search"),
            description: ITorahLocalizedText(
                en: "Search API engineered specifically for AI research and fact-gathering.",
                he: "שירות חיפוש למחקר ולאיסוף מידע עם בינה מלאכותית."
            ),
            brandAsset: .hanlinAsset(light: "tavily"),
            fallbackSymbol: "magnifyingglass.circle",
            fallbackColor: .cyan,
            defaultBaseURL: "https://api.tavily.com",
            helpURL: "https://app.tavily.com/home",
            isCustomBaseURLAllowed: true,
            consumingAppIds: ["hanlin", "maktabah"]
        ),
        ProviderEntry(
            id: .bochaAI,
            category: .search,
            name: ITorahLocalizedText(universal: "Bocha AI Search"),
            description: ITorahLocalizedText(
                en: "Web search engine API optimized for AI agent applications.",
                he: "שירות חיפוש ברשת לשימוש באפליקציות ובסוכני בינה מלאכותית."
            ),
            brandAsset: .hanlinAsset(light: "bochaai"),
            fallbackSymbol: "globe",
            fallbackColor: .blue,
            defaultBaseURL: "https://api.bochaai.com/v1",
            helpURL: "https://open.bochaai.com/api-keys",
            isCustomBaseURLAllowed: true,
            consumingAppIds: ["hanlin"]
        ),
        ProviderEntry(
            id: .zhipuSearch,
            category: .search,
            name: ITorahLocalizedText(universal: "Zhipu Web Search"),
            description: ITorahLocalizedText(
                en: "Integrated search indexing for GLM models.",
                he: "שירות חיפוש משולב למודלים מסדרת GLM."
            ),
            brandAsset: .hanlinAsset(light: "zhipuai", dark: "zhipuai_dark"),
            fallbackSymbol: "doc.text.magnifyingglass",
            fallbackColor: .cyan,
            defaultBaseURL: "https://open.bigmodel.cn/api/paas/v4/web_search",
            helpURL: "https://bigmodel.cn",
            isCustomBaseURLAllowed: true,
            consumingAppIds: ["hanlin"]
        ),

        // MARK: Developer & Tool Services
        ProviderEntry(
            id: .gitHub,
            category: .tool,
            name: ITorahLocalizedText(universal: "GitHub"),
            description: ITorahLocalizedText(
                en: "Personal access tokens for source code search and repository tools.",
                he: "אסימוני גישה אישיים לחיפוש קוד ולכלים למאגרי קוד."
            ),
            brandAsset: .hanlinAsset(light: "github", dark: "github_dark"),
            fallbackSymbol: "hammer",
            fallbackColor: .gray,
            defaultBaseURL: "https://api.github.com",
            helpURL: "https://github.com/settings/tokens",
            isCustomBaseURLAllowed: true,
            consumingAppIds: ["hanlin"]
        ),
        ProviderEntry(
            id: .appleMaps,
            category: .tool,
            name: ITorahLocalizedText(universal: "Apple Maps"),
            description: ITorahLocalizedText(
                en: "Native MapKit uses the app's platform permissions; no personal API key is required.",
                he: "MapKit המובנה משתמש בהרשאות המערכת של האפליקציה; אין צורך במפתח API אישי."
            ),
            brandAsset: .hanlinAsset(light: "applemap"),
            fallbackSymbol: "map",
            fallbackColor: .green,
            defaultBaseURL: nil,
            helpURL: nil,
            isCustomBaseURLAllowed: false,
            consumingAppIds: ["hanlin"]
        ),
        ProviderEntry(
            id: .amap,
            category: .tool,
            name: ITorahLocalizedText(universal: "Amap (AutoNavi)"),
            description: ITorahLocalizedText(
                en: "Location and map services for regional navigation.",
                he: "שירותי מיקום ומפות לניווט אזורי."
            ),
            brandAsset: .hanlinAsset(light: "amap"),
            fallbackSymbol: "location.north.circle",
            fallbackColor: .blue,
            defaultBaseURL: "https://restapi.amap.com",
            helpURL: "https://console.amap.com",
            isCustomBaseURLAllowed: true,
            consumingAppIds: ["hanlin"]
        ),

        // MARK: Accounts
        ProviderEntry(
            id: .appleAccount,
            category: .account,
            name: ITorahLocalizedText(en: "Apple Account / iCloud", he: "חשבון Apple / iCloud"),
            description: ITorahLocalizedText(
                en: "Sign in through Apple's system authentication in each participating app. Apple Account passwords are not collected or shared.",
                he: "ההתחברות נעשית באמצעות האימות הרשמי של Apple בכל אפליקציה משתתפת. סיסמאות לחשבון Apple אינן נאספות ואינן משותפות."
            ),
            brandAsset: nil,
            fallbackSymbol: "applelogo",
            fallbackColor: .gray,
            defaultBaseURL: nil,
            helpURL: nil,
            isCustomBaseURLAllowed: false,
            consumingAppIds: ["hanlin", "pinkha", "chavrusatext", "maktabah"]
        ),
    ]

    public static func provider(id: ProviderIdentifier) -> ProviderEntry? {
        providers.first { $0.id == id }
    }

    public static func providerAssetName(for id: ProviderIdentifier, darkMode: Bool = false) -> String? {
        if id == .braveSearch {
            return "brave"
        }
        guard let entry = provider(id: id), let asset = entry.brandAsset else {
            return nil
        }
        switch asset {
        case .hanlinAsset(let light, let dark):
            return darkMode ? (dark ?? light) : light
        case .appAsset(let name):
            return name
        case .systemBadge:
            return nil
        }
    }
}
