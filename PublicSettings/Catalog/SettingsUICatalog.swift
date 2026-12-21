import SharedSettingsKit
import SwiftUI

// MARK: - Semantic Color Mapping

extension ITorahSystemBadgeColor {
    var swiftUIColor: Color {
        switch self {
        case .blue: return Color(uiColor: .systemBlue)
        case .indigo: return Color(uiColor: .systemIndigo)
        case .purple: return Color(uiColor: .systemPurple)
        case .teal: return Color(uiColor: .systemTeal)
        case .cyan: return Color(uiColor: .systemCyan)
        case .green: return Color(uiColor: .systemGreen)
        case .orange: return Color(uiColor: .systemOrange)
        case .red: return Color(uiColor: .systemRed)
        case .gray: return Color(uiColor: .systemGray)
        }
    }
}

// MARK: - Typed Icon Spec

/// Single reusable specification for any flat Apple/Scripting-style system icon badge.
struct SettingsIconSpec: Hashable, Sendable {
    let symbol: String
    let color: ITorahSystemBadgeColor

    init(_ symbol: String, color: ITorahSystemBadgeColor) {
        self.symbol = symbol
        self.color = color
    }
}

// MARK: - Central UI Catalog (Routes, Icons, Images & Copy)

/// **Single Source of Truth** for all UI routes, icons, badge colors, image asset names,
/// and reusable screen titles/descriptions in `iTorahSettings`.
///
/// Change any route name, icon, badge color, image asset, or brand string here once —
/// every screen in the app reads from this catalog.
enum SettingsUICatalog {

    // MARK: 1. Host App & Brand Copy

    enum Brand {
        static var appName: String { ITorahBrandCatalog.hostApp.displayName.localized }
        static var settingsTitle: String { ITorahBrandCatalog.hostApp.settingsTitle.localized }
        static var tagline: String { ITorahBrandCatalog.hostApp.tagline.localized }
        static let appIconAsset = ITorahBrandCatalog.hostApp.appIconAssetName
        static let fallbackProviderIconAsset = "defaultIcon"
    }

    // MARK: 2. Navigation Routes (Sidebar & Search)

    struct RouteMeta: Hashable, Sendable {
        let title: ITorahLocalizedText
        let icon: SettingsIconSpec
    }

    static let routes: [SettingsRoute: RouteMeta] = [
        .itorahAccount: RouteMeta(
            title: ITorahBrandCatalog.hostApp.displayName,
            icon: SettingsIconSpec("person.crop.circle.fill", color: .blue)
        ),
        .general: RouteMeta(
            title: ITorahLocalizedText(en: "General", he: "כללי"),
            icon: SettingsIconSpec("gearshape.fill", color: .gray)
        ),
        .ai: RouteMeta(
            title: ITorahLocalizedText(en: "AI Models & Providers", he: "מודלים וספקי AI"),
            icon: SettingsIconSpec("sparkles", color: .indigo)
        ),
        .search: RouteMeta(
            title: ITorahLocalizedText(en: "Search Providers", he: "ספקי חיפוש"),
            icon: SettingsIconSpec("magnifyingglass", color: .cyan)
        ),
        .tools: RouteMeta(
            title: ITorahLocalizedText(en: "Developer & Tools", he: "מפתחים וכלים"),
            icon: SettingsIconSpec("wrench.and.screwdriver.fill", color: .gray)
        ),
        .mcp: RouteMeta(
            title: ITorahLocalizedText(en: "MCP Connections", he: "חיבורי MCP"),
            icon: SettingsIconSpec("point.3.connected.trianglepath.dotted", color: .indigo)
        ),
        .permissions: RouteMeta(
            title: ITorahLocalizedText(en: "Device Permissions", he: "הרשאות מכשיר"),
            icon: SettingsIconSpec("hand.raised.app.fill", color: .blue)
        ),
        .security: RouteMeta(
            title: ITorahLocalizedText(en: "Privacy & Security", he: "פרטיות ואבטחה"),
            icon: SettingsIconSpec("hand.raised.fill", color: .blue)
        ),
        .apps: RouteMeta(
            title: ITorahLocalizedText(en: "Apps", he: "אפליקציות"),
            icon: SettingsIconSpec("square.grid.2x2.fill", color: .purple)
        ),
        .accounts: RouteMeta(
            title: ITorahLocalizedText(en: "Service Accounts & API Keys", he: "חשבונות ספקים ומפתחות API"),
            icon: SettingsIconSpec("key.fill", color: .indigo)
        ),
    ]

    static func routeMeta(for route: SettingsRoute) -> RouteMeta {
        routes[route] ?? RouteMeta(
            title: ITorahLocalizedText(universal: route.rawValue),
            icon: SettingsIconSpec("gearshape.fill", color: .gray)
        )
    }

    // MARK: 3. Semantic System Icons (Used Across All Screens)

    enum Icons {
        // Account Center
        static let createAccount = SettingsIconSpec("person.badge.plus", color: .blue)
        static let signIn = SettingsIconSpec("person.crop.circle", color: .blue)
        static let personalInfo = SettingsIconSpec("person.text.rectangle", color: .blue)
        static let signInSecurity = SettingsIconSpec("lock.shield", color: .green)
        static let connectedServices = SettingsIconSpec("person.badge.key.fill", color: .indigo)
        static let yourDevices = SettingsIconSpec("laptopcomputer.and.iphone", color: .teal)
        static let serviceAccounts = SettingsIconSpec("key.fill", color: .indigo)
        static let addAnotherAccount = SettingsIconSpec("person.badge.plus", color: .indigo)
        static let authentication = SettingsIconSpec("lock.fill", color: .green)

        // Credentials & Shared Storage
        static let sharedStorage = SettingsIconSpec("key.fill", color: .indigo)
        static let apiKey = SettingsIconSpec("key.fill", color: .indigo)
        static let defaultAccount = SettingsIconSpec("checkmark.circle.fill", color: .green)
        static let connection = SettingsIconSpec("network", color: .cyan)

        // Providers & Categories
        static let aiModels = SettingsIconSpec("sparkles", color: .indigo)
        static let searchProviders = SettingsIconSpec("magnifyingglass", color: .cyan)
        static let developerTools = SettingsIconSpec("wrench.and.screwdriver.fill", color: .gray)

        // Devices
        static let devicePhone = SettingsIconSpec("iphone", color: .teal)
        static let devicePad = SettingsIconSpec("ipad", color: .teal)
        static let deviceMac = SettingsIconSpec("laptopcomputer", color: .teal)
        static let deviceWatch = SettingsIconSpec("applewatch", color: .teal)

        static func deviceIcon(for deviceName: String) -> SettingsIconSpec {
            let lower = deviceName.lowercased()
            if lower.contains("ipad") { return devicePad }
            if lower.contains("mac") { return deviceMac }
            if lower.contains("watch") { return deviceWatch }
            return devicePhone
        }

        static var currentDeviceIcon: SettingsIconSpec {
            UIDevice.current.userInterfaceIdiom == .pad ? devicePad : devicePhone
        }
    }

    /// Fallback color resolver when `IconView` is called with a raw SF Symbol string.
    static func badgeColor(forSymbol symbol: String) -> ITorahSystemBadgeColor {
        if symbol.contains("gearshape") || symbol.contains("wrench") || symbol.contains("hammer") {
            return .gray
        }
        if symbol.contains("sparkles") || symbol.contains("point.3.connected") {
            return .indigo
        }
        if symbol.contains("magnifyingglass") || symbol.contains("network") {
            return .cyan
        }
        if symbol.contains("hand.raised") {
            return .blue
        }
        if symbol.contains("square.grid") {
            return .purple
        }
        if symbol.contains("lock") || symbol.contains("shield") || symbol.contains("checkmark.circle") {
            return .green
        }
        if symbol.contains("key") || symbol.contains("person.badge.key") {
            return .indigo
        }
        if symbol.contains("note") || symbol.contains("slider") || symbol.contains("sun") {
            return .orange
        }
        if symbol.contains("bell") {
            return .red
        }
        if symbol.contains("person") || symbol.contains("stethoscope") {
            return .blue
        }
        if symbol.contains("ipad") || symbol.contains("iphone") || symbol.contains("laptop") || symbol.contains("watch") || symbol.contains("externaldrive") {
            return .teal
        }
        return .blue
    }

    // MARK: 4. Brand & Image Asset Lookup

    enum Assets {
        static func appIcon(for app: AppDescriptor) -> ITorahBrandAsset {
            if let entry = ITorahBrandCatalog.app(id: app.id) {
                return entry.icon
            }
            return .systemBadge(symbol: app.iconSymbol, color: badgeColor(forSymbol: app.iconSymbol))
        }

        static func providerAssetName(for id: ProviderIdentifier, darkMode: Bool) -> String? {
            ITorahBrandCatalog.providerAssetName(for: id, darkMode: darkMode)
        }
    }

    // MARK: 5. Centralized Screen Copy (Titles & Descriptions)

    enum Copy {
        static let searchSettingsPrompt = ITorahLocalizedText(en: "Search Settings", he: "חיפוש בהגדרות")
        static let searchAppsPrompt = ITorahLocalizedText(en: "Search Apps", he: "חיפוש אפליקציות")
        static let signInToAccount = ITorahLocalizedText(en: "Sign In to iTorah", he: "התחברות ל־iTorah")
        static let createAccount = ITorahLocalizedText(en: "Create iTorah Account", he: "יצירת חשבון iTorah")
        static let personalInformation = ITorahLocalizedText(en: "Personal Information", he: "פרטים אישיים")
        static let signInAndSecurity = ITorahLocalizedText(en: "Sign-In & Security", he: "התחברות ואבטחה")
        static let connectedServices = ITorahLocalizedText(en: "Connected Accounts & Services", he: "חשבונות ושירותים מחוברים")
        static let yourDevices = ITorahLocalizedText(en: "Your Devices", he: "המכשירים שלך")
        static let serviceAccounts = ITorahLocalizedText(en: "Service Accounts & API Keys", he: "חשבונות ספקים ומפתחות API")
        static let addAnotherAccount = ITorahLocalizedText(en: "Add Another Account", he: "הוספת חשבון נוסף")
        static let openSystemSettings = ITorahLocalizedText(en: "Open App Settings", he: "פתיחת הגדרות האפליקציה")
        static let shareSupportReport = ITorahLocalizedText(en: "Share a support report", he: "שיתוף דוח לתמיכה")
        static let aboutApp = ITorahLocalizedText(en: "About", he: "אודות")
    }
}
