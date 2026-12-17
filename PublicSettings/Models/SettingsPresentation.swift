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
    case itorahAccount, general, ai, search, tools, mcp, permissions, security, apps, accounts, diagnostics

    var id: String { rawValue }
    var title: String {
        switch self {
        case .itorahAccount: "iTorah Account"
        case .general: "General"
        case .ai: "AI Models & Providers"
        case .search: "Search Providers"
        case .tools: "Developer & Tools"
        case .mcp: "MCP Connections"
        case .permissions: "Device Permissions"
        case .security: "Privacy & Security"
        case .apps: "Apps"
        case .accounts: "Service Accounts & API Keys"
        case .diagnostics: "Diagnostics"
        }
    }

    var symbol: String {
        switch self {
        case .itorahAccount: "person.crop.circle.fill"
        case .general: "gearshape.fill"
        case .ai: "sparkles"
        case .search: "magnifyingglass"
        case .tools: "wrench.and.screwdriver.fill"
        case .mcp: "point.3.connected.trianglepath.dotted"
        case .permissions: "hand.raised.app.fill"
        case .security: "hand.raised.fill"
        case .apps: "square.grid.2x2.fill"
        case .accounts: "key.fill"
        case .diagnostics: "stethoscope"
        }
    }
}
