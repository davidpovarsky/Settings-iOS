import Foundation

/// Reusable integration entry point for each separately signed host app.
/// The declared provider list is a programming guard, not a Keychain security boundary:
/// any app entitled to a Keychain group can read every item in that group.
public final class SharedAppClient: @unchecked Sendable {
    public let app: AppDescriptor
    public let credentials: SharedCredentialStore
    public let preferences: SharedPreferencesStore
    public let accounts: SharedAccountStore

    public init(app: AppDescriptor, credentials: SharedCredentialStore = .shared,
                preferences: SharedPreferencesStore = .shared) {
        self.app = app
        self.credentials = credentials
        self.preferences = preferences
        self.accounts = SharedAccountStore(credentials: credentials, preferences: preferences)
    }

    /// Verifies this app's local App Group and shared-Keychain write/read/delete access.
    /// A second signed app must independently read a shared receipt to prove cross-app use.
    @discardableResult
    public func connect(version: String,
                        actualBundleIdentifier: String? = Bundle.main.bundleIdentifier) throws -> AppRegistration {
        guard actualBundleIdentifier == app.bundleIdentifier else { throw SharedSettingsError.invalidIdentifier }
        return try preferences.withExclusiveAccess {
            let reference = CredentialReference(providerID: ProviderIdentifier(rawValue: "diagnostic." + UUID().uuidString))
            let nonce = UUID().uuidString
            let probe = CredentialRecord(reference: reference, secret: nonce,
                                         approvedEndpoint: URL(string: "https://storage-probe.itorah.invalid")!)
            try credentials.save(probe)
            do {
                guard try credentials.record(for: reference)?.secret == nonce else { throw SharedSettingsError.verificationFailed }
                try credentials.delete(reference)
                guard try !credentials.containsCredential(for: reference) else { throw SharedSettingsError.verificationFailed }
            } catch {
                // Delete only our own unique probe. A cleanup failure is reported as an
                // unavailable connection, never as a successful verification.
                do { try credentials.delete(reference) } catch { throw error }
                throw error
            }
            let now = Date()
            let receipt = AppRegistration(bundleIdentifier: app.bundleIdentifier, displayName: app.displayName,
                                          version: version, lastSeenAt: now, keychainVerifiedAt: now)
            try preferences.saveRegistration(receipt)
            return receipt
        }
    }

    public func apiKey(for providerID: ProviderIdentifier, destination: URL,
                       accountID: String? = nil) throws -> String? {
        guard app.expectedProviders.contains(providerID) || providerID.rawValue.hasPrefix("ai.custom.") else {
            throw SharedSettingsError.invalidIdentifier
        }
        let reference: CredentialReference?
        if let accountID { reference = CredentialReference(providerID: providerID, accountID: accountID) }
        else { reference = try accounts.defaultAccount(for: providerID) }
        guard let reference else { return nil }
        return try credentials.credential(for: reference, destination: destination)
    }
}
