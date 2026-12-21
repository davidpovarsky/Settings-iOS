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

enum SettingsRoute: String, CaseIterable, Identifiable, Hashable {
    case itorahAccount, general, ai, search, tools, mcp, permissions, security, apps, accounts

    var id: String { rawValue }

    var meta: SettingsUICatalog.RouteMeta {
        SettingsUICatalog.routeMeta(for: self)
    }

    var title: String {
        meta.title.localized
    }

    var iconSpec: SettingsIconSpec {
        meta.icon
    }

    var symbol: String {
        meta.icon.symbol
    }

    func matchesSearch(_ query: String) -> Bool {
        meta.title.matchesSearch(query)
    }
}
