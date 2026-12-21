import Foundation

/// Describes an application in the iTorah family.
public struct AppDescriptor: Identifiable, Hashable, Codable, Sendable {
    public let id: String
    public let displayName: String
    public let bundleIdentifier: String
    public let iconSymbol: String
    public let summary: String
    public let expectedProviders: [ProviderIdentifier]

    public init(
        id: String,
        displayName: String,
        bundleIdentifier: String,
        iconSymbol: String,
        summary: String,
        expectedProviders: [ProviderIdentifier]
    ) {
        self.id = id
        self.displayName = displayName
        self.bundleIdentifier = bundleIdentifier
        self.iconSymbol = iconSymbol
        self.summary = summary
        self.expectedProviders = expectedProviders
    }

    /// Localized display name resolved from `ITorahBrandCatalog` (falls back to `displayName`).
    public var localizedDisplayName: String {
        ITorahBrandCatalog.app(id: id)?.name.localized ?? displayName
    }

    /// Localized summary resolved from `ITorahBrandCatalog` (falls back to `summary`).
    public var localizedSummary: String {
        ITorahBrandCatalog.app(id: id)?.summary.localized ?? summary
    }

    /// Matches user search across English name, Hebrew name, legacy IDs, and summary.
    public func matchesSearch(_ query: String) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }
        if id.localizedStandardContains(trimmed)
            || displayName.localizedStandardContains(trimmed)
            || summary.localizedStandardContains(trimmed) {
            return true
        }
        if let entry = ITorahBrandCatalog.app(id: id) {
            if entry.name.matchesSearch(trimmed) || entry.summary.matchesSearch(trimmed) {
                return true
            }
            if entry.legacyIDs.contains(where: { $0.localizedStandardContains(trimmed) }) {
                return true
            }
        }
        return false
    }

    public static let hanlin = ITorahBrandCatalog.hanlinApp.makeDescriptor()

    public static let pinkha = ITorahBrandCatalog.pinkhaApp.makeDescriptor()

    public static let chavrusaText = AppDescriptor(
        id: "chavrusatext",
        displayName: ITorahBrandCatalog.maayanotApp.name.en,
        bundleIdentifier: ITorahBrandCatalog.maayanotApp.bundleIdentifier,
        iconSymbol: ITorahBrandCatalog.maayanotApp.fallbackSymbol,
        summary: ITorahBrandCatalog.maayanotApp.summary.en,
        expectedProviders: ITorahBrandCatalog.maayanotApp.expectedProviders
    )

    public static let maktabah = ITorahBrandCatalog.maayanotApp.makeDescriptor()

    public static let zmanim = ITorahBrandCatalog.zmanimApp.makeDescriptor()

    public static let nivKeyboard = ITorahBrandCatalog.nivKeyboardApp.makeDescriptor()

    public static let hanlinMiniApps = ITorahBrandCatalog.hanlinMiniAppsApp.makeDescriptor()

    /// All apps enabled in `ITorahBrandCatalog` (each entry has a unique signing bundle identifier).
    public static var allKnownApps: [AppDescriptor] {
        ITorahBrandCatalog.visibleApps.map { $0.makeDescriptor() }
    }
}
