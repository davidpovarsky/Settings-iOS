import Foundation

/// Protocol abstracting the underlying secure key-value storage.
public protocol CredentialStorageBackend: Sendable {
    func get(key: String, accessGroup: String?) throws -> Data?
    func set(data: Data, key: String, accessGroup: String?) throws
    /// Atomic create. `false` means another item already occupies this key; it is untouched.
    func insertIfAbsent(data: Data, key: String, accessGroup: String?) throws -> Bool
    func delete(key: String, accessGroup: String?) throws
    func contains(key: String, accessGroup: String?) throws -> Bool
    /// Returns item account identifiers only, never their secret data.
    func keys(accessGroup: String?) throws -> [String]
}
