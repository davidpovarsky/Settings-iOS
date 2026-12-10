import Foundation
import SharedSettingsKit

/// Display-only values. These types must never carry a credential or refresh token.
struct StoragePresentation {
    var isAvailable: Bool
    var title: String
    var detail: String
}

struct CredentialAccountSummary: Identifiable, Hashable {
    var id: String
    var displayName: String
    var isDefault: Bool
    var modifiedAt: Date?
    var endpoint: String
    var requiresEndpointConfirmation = false
}

struct DiagnosticPresentation: Identifiable {
    var id: String
    var title: String
    var value: String
}

enum SettingsRoute: String, CaseIterable, Identifiable, Hashable {
    case itorahAccount, accounts, apps, ai, search, tools, security, general, diagnostics

    var id: String { rawValue }
    var title: String {
        switch self {
        case .itorahAccount: "iTorah Account"
        case .accounts: "Accounts & API Keys"
        case .apps: "Apps"
        case .ai: "AI Providers"
        case .search: "Search Providers"
        case .tools: "Developer & Tools"
        case .security: "Privacy & Security"
        case .general: "General"
        case .diagnostics: "Diagnostics"
        }
    }

    var symbol: String {
        switch self {
        case .itorahAccount: "person.crop.circle.fill"
        case .accounts: "person.crop.circle.fill"
        case .apps: "square.grid.2x2.fill"
        case .ai: "sparkles"
        case .search: "magnifyingglass"
        case .tools: "wrench.and.screwdriver.fill"
        case .security: "hand.raised.fill"
        case .general: "gearshape.fill"
        case .diagnostics: "stethoscope"
        }
    }
}
