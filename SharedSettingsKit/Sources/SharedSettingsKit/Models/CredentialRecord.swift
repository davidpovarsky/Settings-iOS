import Foundation

/// `primary` retains the original service/account address so existing credentials can
/// be migrated without assuming a different Keychain or deleting the old item.
public struct CredentialReference: Hashable, Codable, Sendable, Identifiable {
    public let providerID: ProviderIdentifier
    public let accountID: String

    public init(providerID: ProviderIdentifier, accountID: String = "primary") {
        self.providerID = providerID
        self.accountID = accountID
    }

    public var id: String {
        let components = [providerID.rawValue, accountID]
        return (try? JSONEncoder().encode(components).base64EncodedString()) ?? ""
    }

    /// Reads back an `id` that another component kept. Nil for any other text.
    public init?(id: String) {
        guard let data = Data(base64Encoded: id),
              let parts = try? JSONDecoder().decode([String].self, from: data), parts.count == 2 else { return nil }
        self.init(providerID: ProviderIdentifier(rawValue: parts[0]), accountID: parts[1])
        guard self.id == id, (try? validate()) != nil else { return nil }
    }

    internal var storageKey: String {
        accountID == "primary" ? providerID.rawValue : "account.v2.\(id)"
    }

    internal func validate() throws {
        let forbidden = CharacterSet.controlCharacters
        guard !providerID.rawValue.isEmpty, providerID.rawValue.utf8.count <= 200,
              !accountID.isEmpty, accountID.utf8.count <= 200,
              !providerID.rawValue.unicodeScalars.contains(where: forbidden.contains),
              !accountID.unicodeScalars.contains(where: forbidden.contains) else {
            throw SharedSettingsError.invalidIdentifier
        }
    }
}

public enum CredentialKind: String, Codable, Sendable {
    case apiKey
    case oauthTokens
}

/// The whole record, including access/refresh tokens and OAuth context, lives in Keychain.
/// It is never Codable-encoded into preferences, diagnostics, or application logs.
public struct CredentialRecord: Codable, Equatable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    public let schemaVersion: Int
    public let reference: CredentialReference
    public var kind: CredentialKind
    public var secret: String
    public var refreshToken: String?
    public var scopes: [String]
    public var clientIdentifier: String?
    public var approvedEndpoint: URL
    public var expiresAt: Date?
    public var updatedAt: Date

    public init(reference: CredentialReference, secret: String, kind: CredentialKind = .apiKey,
                refreshToken: String? = nil, scopes: [String] = [], clientIdentifier: String? = nil,
                approvedEndpoint: URL, expiresAt: Date? = nil, updatedAt: Date = Date()) {
        self.schemaVersion = 2
        self.reference = reference
        self.kind = kind
        self.secret = secret
        self.refreshToken = refreshToken
        self.scopes = scopes
        self.clientIdentifier = clientIdentifier
        self.approvedEndpoint = approvedEndpoint
        self.expiresAt = expiresAt
        self.updatedAt = updatedAt
    }

    public var approvedOrigin: String? { try? EndpointSecurity.origin(for: approvedEndpoint) }
    public var description: String { "CredentialRecord([REDACTED])" }
    public var debugDescription: String { description }

    internal func validate() throws {
        try reference.validate()
        _ = try EndpointSecurity.validate(approvedEndpoint)
        guard schemaVersion == 2, !secret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              secret.utf8.count <= 1_048_576 else { throw SharedSettingsError.invalidCredential }
        if kind == .oauthTokens {
            guard let clientIdentifier, !clientIdentifier.isEmpty else { throw SharedSettingsError.invalidOAuthClient }
        } else if refreshToken != nil || clientIdentifier != nil || !scopes.isEmpty {
            throw SharedSettingsError.invalidCredential
        }
    }
}

/// Safe display metadata. A receipt is not proof an app is currently running or synced.
public struct CredentialAccount: Identifiable, Hashable, Codable, Sendable {
    public var id: String { reference.id }
    public let reference: CredentialReference
    public var displayName: String
    public let endpoint: URL
    public let updatedAt: Date
    public var isDefault: Bool
    public let requiresEndpointConfirmation: Bool
    public var providerID: ProviderIdentifier { reference.providerID }
    public var accountID: String { reference.accountID }
    public var modifiedAt: Date { updatedAt }

    public init(reference: CredentialReference, displayName: String, endpoint: URL,
                updatedAt: Date, isDefault: Bool = false, requiresEndpointConfirmation: Bool = false) {
        self.reference = reference
        self.displayName = displayName
        self.endpoint = endpoint
        self.updatedAt = updatedAt
        self.isDefault = isDefault
        self.requiresEndpointConfirmation = requiresEndpointConfirmation
    }
}

public typealias CredentialAccountMetadata = CredentialAccount
