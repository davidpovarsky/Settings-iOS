import Foundation
import SharedSettingsKit

/// A read-only boundary between an existing application's explicit provider
/// selection and iTorah's shared account store. It does not migrate, write,
/// refresh, revoke, select a default account, or create an application session.
///
/// A host must preserve its provider allowlist, OAuth client identity, account /
/// workspace ownership, and document consent independently of this adapter.
/// Keychain access-group membership, not this programming guard, is the OS
/// security boundary between applications.
public struct ITorahSharedAccountAdapter: Sendable {
    private let accounts: SharedAccountStore

    public init(accounts: SharedAccountStore = .shared) {
        self.accounts = accounts
    }

    /// Metadata for an account picker. A legacy item may require explicit endpoint
    /// confirmation in Settings; listing it does not authorize using its secret.
    public func availableAccounts(for providerID: ProviderIdentifier) throws -> [CredentialAccount] {
        try accounts.accounts(for: providerID)
    }

    /// Resolve only the account the person selected. Missing, locked, legacy,
    /// expired, mismatched or unavailable records never fall back to a default
    /// account or to a key from the host's existing storage.
    ///
    /// Call again for a new connection/request; do not cache the secret-bearing
    /// result as persistent settings. Use its exact endpoint and model together.
    public func resolveAPIKey(_ selection: SharedAccountSelection?,
                              expectedProvider: ProviderIdentifier) throws -> SharedAPIKeyConnection {
        let selected = try requireSelection(selection, expectedProvider: expectedProvider)
        guard let value = try accounts.credentials.credential(for: selected.reference,
                                                              destination: selected.approvedEndpoint) else {
            throw SharedAccountAdapterError.accountNotFound
        }
        return SharedAPIKeyConnection(selection: selected, apiKey: value)
    }

    /// OAuth use is a separate, explicit operation. The host supplies its real
    /// provider client ID and required scopes; these never come from a default
    /// account lookup. Refresh/revocation remain the provider client's job.
    public func resolveOAuth(_ selection: SharedAccountSelection?,
                             expectedProvider: ProviderIdentifier,
                             clientIdentifier: String,
                             requiredScopes: Set<String>,
                             now: Date = Date()) throws -> SharedOAuthConnection {
        let selected = try requireSelection(selection, expectedProvider: expectedProvider)
        guard let record = try accounts.credentials.oauthRecord(
            for: selected.reference, destination: selected.approvedEndpoint,
            clientIdentifier: clientIdentifier, requiredScopes: requiredScopes, now: now
        ) else {
            throw SharedAccountAdapterError.accountNotFound
        }
        return SharedOAuthConnection(selection: selected, record: record,
                                     clientIdentifier: clientIdentifier)
    }

    private func requireSelection(_ selection: SharedAccountSelection?,
                                  expectedProvider: ProviderIdentifier) throws -> SharedAccountSelection {
        guard let selection else { throw SharedAccountAdapterError.selectionRequired }
        guard selection.reference.providerID == expectedProvider else {
            throw SharedAccountAdapterError.providerMismatch
        }
        return selection
    }
}

/// A transient result, intentionally not Codable. Descriptions and reflection
/// redact the secret. Swift String storage is not a zeroizing secure buffer;
/// hosts must not persist, log or retain this result beyond the needed operation.
public struct SharedAPIKeyConnection: Sendable, CustomStringConvertible,
                                      CustomDebugStringConvertible, CustomReflectable {
    public let selection: SharedAccountSelection
    public var endpoint: URL { selection.approvedEndpoint }
    public var modelID: String { selection.modelID }
    public var reference: CredentialReference { selection.reference }
    private let apiKey: String

    fileprivate init(selection: SharedAccountSelection, apiKey: String) {
        self.selection = selection
        self.apiKey = apiKey
    }

    /// Supply the key only to the host's existing request/session constructor.
    /// The adapter does not create an alternate engine or grant document consent.
    public func withAPIKey<Result>(_ body: (String) throws -> Result) rethrows -> Result {
        try body(apiKey)
    }

    public var description: String { "SharedAPIKeyConnection([REDACTED])" }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: ["credential": "[REDACTED]"]) }
}

/// A transient OAuth result. Token refresh is deliberately absent; a provider's
/// client-specific refresh/revocation contract remains with the embedding app.
public struct SharedOAuthConnection: Sendable, CustomStringConvertible,
                                     CustomDebugStringConvertible, CustomReflectable {
    public let selection: SharedAccountSelection
    public var endpoint: URL { selection.approvedEndpoint }
    public var modelID: String { selection.modelID }
    public var reference: CredentialReference { selection.reference }
    public let clientIdentifier: String
    public let scopes: Set<String>
    public let expiresAt: Date?
    private let accessToken: String
    private let refreshToken: String?

    fileprivate init(selection: SharedAccountSelection, record: CredentialRecord,
                     clientIdentifier: String) {
        self.selection = selection
        // SharedCredentialStore.oauthRecord has already validated this exact client.
        self.clientIdentifier = clientIdentifier
        self.scopes = Set(record.scopes)
        self.expiresAt = record.expiresAt
        self.accessToken = record.secret
        self.refreshToken = record.refreshToken
    }

    public func withTokens<Result>(_ body: (String, String?) throws -> Result) rethrows -> Result {
        try body(accessToken, refreshToken)
    }

    public var description: String { "SharedOAuthConnection([REDACTED])" }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: ["credentials": "[REDACTED]"]) }
}
