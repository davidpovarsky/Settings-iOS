import Foundation

/// Failures are intentionally free of secrets, request URLs, and server response bodies.
public enum SharedSettingsError: Error, LocalizedError, Equatable, Sendable {
    case missingKeychainAccessGroup
    case unsupportedPlatform
    case appGroupUnavailable(String)
    case invalidIdentifier
    case invalidDisplayName
    case invalidEndpoint
    case unapprovedOrigin
    case invalidCredential
    case legacyCredentialRequiresMigration
    case verificationFailed
    case accountNotFound
    case invalidOAuthClient
    case insufficientScope
    case expiredCredential
    case persistenceFailure
    case migrationConflict

    public var errorDescription: String? {
        switch self {
        case .missingKeychainAccessGroup:
            return "The shared Keychain access group is not configured in this app."
        case .unsupportedPlatform: return "Secure shared storage is not available on this platform."
        case .appGroupUnavailable: return "The signed app cannot open its shared App Group container."
        case .invalidIdentifier: return "The account or provider identifier is invalid."
        case .invalidDisplayName: return "Enter an account name of 1 to 100 characters."
        case .invalidEndpoint: return "Use an HTTPS endpoint without a password, query, or fragment."
        case .unapprovedOrigin: return "This credential has not been approved for this server."
        case .invalidCredential: return "The credential record is invalid."
        case .legacyCredentialRequiresMigration: return "Confirm the existing credential's server before using it."
        case .verificationFailed: return "The saved credential could not be verified. The original was preserved."
        case .accountNotFound: return "This account is no longer available."
        case .invalidOAuthClient: return "This login belongs to a different OAuth client."
        case .insufficientScope: return "This login does not include the requested permissions."
        case .expiredCredential: return "This login has expired. Sign in again or refresh it with its provider."
        case .persistenceFailure: return "Shared settings could not be saved."
        case .migrationConflict: return "A different shared credential already exists. Resolve the conflict before removing the original."
        }
    }
}

public enum CredentialStatus: Equatable, Sendable {
    case configured
    case missing
    /// Sanitized, actionable error description. This is not equivalent to `missing`.
    case unavailable(String)
}
