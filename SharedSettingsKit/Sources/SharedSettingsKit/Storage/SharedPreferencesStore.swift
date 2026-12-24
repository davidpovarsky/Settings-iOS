import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

public enum AppGroupStatus: Equatable, Sendable {
    case available
    case unavailable
    /// Explicit dependency injection for tests; never reported as real group access.
    case injected
}

/// Nonsecret configuration in the actual App Group container. Atomic file replacement
/// and an interprocess lock make read/modify/write coherent between participating apps.
/// Legacy UserDefaults values are read once into the new document, without deleting them.
public final class SharedPreferencesStore: @unchecked Sendable {
    public static let shared = SharedPreferencesStore()
    public static let defaultAppGroupName = "group.com.itorah.shared"
    public let appGroupIdentifier: String
    public let appGroupStatus: AppGroupStatus
    private let containerURL: URL?
    private let userDefaults: UserDefaults?
    private let injected: Bool
    private let lock = NSRecursiveLock()
    private var lockDepth = 0
    private var writeFailure: String?
    private var hasUnannouncedChange = false
    /// Darwin notification name for this container; see `changes()`.
    internal let changeSignalName: String

    public init(appGroupName: String = defaultAppGroupName) {
        self.appGroupIdentifier = appGroupName
        self.changeSignalName = appGroupName + ".settings-changed"
        #if os(iOS) || os(macOS) || os(tvOS) || os(watchOS) || os(visionOS)
        let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupName)
        #else
        let container: URL? = nil
        #endif
        self.containerURL = container
        self.appGroupStatus = container == nil ? .unavailable : .available
        self.userDefaults = container == nil ? nil : UserDefaults(suiteName: appGroupName)
        self.injected = false
    }

    /// Test-only storage. Does not claim that any signed App Group exists.
    public init(userDefaults: UserDefaults, testingContainerURL: URL? = nil) {
        self.appGroupIdentifier = "injected-test-storage"
        // Scoped to the directory so tests never wake, or get woken by, real apps.
        self.changeSignalName = "injected-test-storage."
            + (testingContainerURL?.lastPathComponent ?? UUID().uuidString) + ".settings-changed"
        self.appGroupStatus = .injected
        self.containerURL = testingContainerURL
        self.userDefaults = userDefaults
        self.injected = true
    }

    public var isAppGroupAccessible: Bool { appGroupStatus == .available }
    public var lastWriteFailure: String? {
        lock.lock(); defer { lock.unlock() }
        return writeFailure
    }

    private var storageDirectory: URL? { containerURL?.appendingPathComponent("SharedSettingsKit", isDirectory: true) }
    private var documentURL: URL? { storageDirectory?.appendingPathComponent("preferences-v2.json") }

    internal func requireAccessible() throws {
        guard containerURL != nil || injected else { throw SharedSettingsError.appGroupUnavailable(appGroupIdentifier) }
    }

    internal func withExclusiveAccess<T>(_ operation: () throws -> T) throws -> T {
        lock.lock(); defer { lock.unlock() }
        try requireAccessible()
        if lockDepth > 0 { return try operation() }
        var descriptor: Int32 = -1
        if let directory = storageDirectory {
            do { try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true) }
            catch { throw SharedSettingsError.persistenceFailure }
            #if canImport(Darwin) || canImport(Glibc)
            descriptor = open(directory.appendingPathComponent("settings.lock").path, O_CREAT | O_RDWR, S_IRUSR | S_IWUSR)
            guard descriptor >= 0 else { throw SharedSettingsError.persistenceFailure }
            guard flock(descriptor, LOCK_EX) == 0 else {
                _ = close(descriptor)
                throw SharedSettingsError.persistenceFailure
            }
            #endif
        }
        lockDepth += 1
        defer {
            lockDepth -= 1
            #if canImport(Darwin) || canImport(Glibc)
            if descriptor >= 0 { _ = flock(descriptor, LOCK_UN); _ = close(descriptor) }
            #endif
            // Once per transaction and after unlocking, so a woken app sees the final
            // state. Also runs when the operation throws: earlier writes are already saved.
            if hasUnannouncedChange {
                hasUnannouncedChange = false
                SharedChangeSignal.post(changeSignalName)
            }
        }
        return try operation()
    }

    private static func isOwnedKey(_ key: String) -> Bool {
        ["provider.", "ai.defaults.", "migration.", "account.", "customProvider.", "appReceipt."]
            .contains(where: key.hasPrefix) || key == "schema.version"
    }

    private func document() throws -> [String: Any] {
        try requireAccessible()
        guard let url = documentURL else { return userDefaults?.dictionaryRepresentation().filter { Self.isOwnedKey($0.key) } ?? [:] }
        if !FileManager.default.fileExists(atPath: url.path) {
            // Only the old SDK's nonsecret keys enter the v2 file; never import arbitrary defaults.
            return userDefaults?.dictionaryRepresentation().filter { Self.isOwnedKey($0.key) } ?? [:]
        }
        do {
            let data = try Data(contentsOf: url)
            guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw SharedSettingsError.persistenceFailure
            }
            return object
        } catch { throw SharedSettingsError.persistenceFailure }
    }

    internal func readObject(forKey key: String) throws -> Any? { try document()[key] }

    internal func writeObject(_ value: Any?, forKey key: String) throws {
        try writeObjects([key: value])
    }

    internal func writeObjects(_ changes: [String: Any?]) throws {
        try withExclusiveAccess {
            guard changes.keys.allSatisfy(Self.isOwnedKey) else { throw SharedSettingsError.invalidIdentifier }
            if let url = documentURL {
                var object = try document()
                for (key, value) in changes {
                    if let value { object[key] = value } else { object.removeValue(forKey: key) }
                }
                guard JSONSerialization.isValidJSONObject(object) else { throw SharedSettingsError.persistenceFailure }
                do {
                    let data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
                    // Rewriting identical content would signal other apps for nothing, and
                    // two apps that write in response to a signal could wake each other forever.
                    if (try? Data(contentsOf: url)) != data {
                        try data.write(to: url, options: .atomic)
                        hasUnannouncedChange = true
                    }
                } catch { throw SharedSettingsError.persistenceFailure }
            } else if let userDefaults {
                for (key, value) in changes {
                    if let value { userDefaults.set(value, forKey: key) } else { userDefaults.removeObject(forKey: key) }
                }
                hasUnannouncedChange = true
            } else { throw SharedSettingsError.persistenceFailure }
            writeFailure = nil
        }
    }

    internal func readCodable<T: Decodable>(_ type: T.Type, key: String) throws -> T? {
        guard let value = try readObject(forKey: key) as? String else { return nil }
        guard let data = Data(base64Encoded: value) else { throw SharedSettingsError.persistenceFailure }
        do { return try JSONDecoder().decode(T.self, from: data) }
        catch { throw SharedSettingsError.persistenceFailure }
    }

    internal func writeCodable<T: Encodable>(_ value: T, key: String) throws {
        do { try writeObject(JSONEncoder().encode(value).base64EncodedString(), forKey: key) }
        catch let error as SharedSettingsError { throw error }
        catch { throw SharedSettingsError.persistenceFailure }
    }

    /// Untyped variant of `readCodable`, for values whose unknown fields (written by a
    /// newer kit) must survive a read/modify/write. Decoding to a struct would drop them.
    internal func readFields(key: String) throws -> [String: Any]? {
        guard let value = try readObject(forKey: key) else { return nil }
        guard let text = value as? String, let data = Data(base64Encoded: text),
              let fields = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw SharedSettingsError.persistenceFailure
        }
        return fields
    }

    internal static func encodeFields(_ fields: [String: Any]) throws -> String {
        guard JSONSerialization.isValidJSONObject(fields),
              let data = try? JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys]) else {
            throw SharedSettingsError.persistenceFailure
        }
        return data.base64EncodedString()
    }

    internal func allKeys(withPrefix prefix: String) throws -> [String] {
        try document().keys.filter { $0.hasPrefix(prefix) }.sorted()
    }

    private func legacyObject(forKey key: String) -> Any? {
        do { return try readObject(forKey: key) }
        catch { lock.lock(); writeFailure = SharedCredentialStore.safeDescription(error); lock.unlock(); return nil }
    }

    /// Compatibility setters expose failure through lastWriteFailure; new production UIs
    /// use throwing setters and show errors without claiming that settings were saved.
    private func legacySet(_ value: Any?, forKey key: String) {
        do { try writeObject(value, forKey: key) }
        catch { lock.lock(); writeFailure = SharedCredentialStore.safeDescription(error); lock.unlock() }
    }

    public func customBaseURL(for id: ProviderIdentifier) -> URL? {
        (legacyObject(forKey: "provider.baseURL.\(id.rawValue)") as? String).flatMap(URL.init(string:))
    }

    public func setCustomBaseURLValidated(_ url: URL?, for id: ProviderIdentifier) throws {
        if let url { _ = try EndpointSecurity.validate(url) }
        try writeObject(url?.absoluteString, forKey: "provider.baseURL.\(id.rawValue)")
    }

    @available(*, deprecated, message: "Use setCustomBaseURLValidated(_:for:) and handle save failures.")
    public func setCustomBaseURL(_ url: URL?, for id: ProviderIdentifier) {
        do { try setCustomBaseURLValidated(url, for: id) }
        catch { lock.lock(); writeFailure = SharedCredentialStore.safeDescription(error); lock.unlock() }
    }

    /// Historical hint, not evidence of a credential. Production queries actual Keychain.
    public func isConfigured(for id: ProviderIdentifier) -> Bool {
        (legacyObject(forKey: "provider.isConfigured.\(id.rawValue)") as? Bool) ?? false
    }
    public func setIsConfigured(_ configured: Bool, for id: ProviderIdentifier) {
        legacySet(configured, forKey: "provider.isConfigured.\(id.rawValue)")
    }

    public var defaultAIProvider: ProviderIdentifier {
        get { ProviderIdentifier(rawValue: legacyObject(forKey: "ai.defaults.primaryProvider") as? String ?? ProviderIdentifier.openAI.rawValue) }
        set { legacySet(newValue.rawValue, forKey: "ai.defaults.primaryProvider") }
    }
    public var defaultAIModel: String {
        get { legacyObject(forKey: "ai.defaults.primaryModel") as? String ?? "" }
        set { legacySet(newValue, forKey: "ai.defaults.primaryModel") }
    }
    public var fallbackAIProvider: ProviderIdentifier? {
        get { (legacyObject(forKey: "ai.defaults.fallbackProvider") as? String).map(ProviderIdentifier.init(rawValue:)) }
        set { legacySet(newValue?.rawValue, forKey: "ai.defaults.fallbackProvider") }
    }
    public func setAIDefaults(provider: ProviderIdentifier, model: String, fallback: ProviderIdentifier?) throws {
        try writeObjects(["ai.defaults.primaryProvider": provider.rawValue,
                          "ai.defaults.primaryModel": model.trimmingCharacters(in: .whitespacesAndNewlines),
                          "ai.defaults.fallbackProvider": fallback?.rawValue])
    }
    public var schemaVersion: Int {
        get { (legacyObject(forKey: "schema.version") as? Int) ?? 1 }
        set { legacySet(newValue, forKey: "schema.version") }
    }
    public func isMigrationCompleted(identifier: String) -> Bool {
        (legacyObject(forKey: "migration.\(identifier).completed") as? Bool) ?? false
    }
    internal func migrationCompleted(identifier: String) throws -> Bool {
        (try readObject(forKey: "migration.\(identifier).completed") as? Bool) ?? false
    }
    public func markMigrationCompleted(identifier: String) {
        legacySet(true, forKey: "migration.\(identifier).completed")
    }
    internal func finishMigration(identifier: String) throws {
        try writeObject(true, forKey: "migration.\(identifier).completed")
    }

    public func registerApp(bundleIdentifier: String, displayName: String, version: String) throws {
        let receipt = AppRegistration(bundleIdentifier: bundleIdentifier, displayName: displayName,
                                      version: version, lastSeenAt: Date(), keychainVerifiedAt: nil)
        try saveRegistration(receipt)
    }
    internal func saveRegistration(_ receipt: AppRegistration) throws {
        guard !receipt.bundleIdentifier.isEmpty else { throw SharedSettingsError.invalidIdentifier }
        try writeCodable(receipt, key: "appReceipt.\(receipt.bundleIdentifier)")
    }
    public func observedRegisteredApps() throws -> [AppRegistration] {
        try allKeys(withPrefix: "appReceipt.").compactMap { try readCodable(AppRegistration.self, key: $0) }
            .sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
    }

    /// Removes this SDK's nonsecret keys only. It never clears another app's preferences,
    /// Keychain credentials, or any unrelated files in the shared container.
    public func clearAll() {
        do {
            try withExclusiveAccess {
                if let url = documentURL {
                    try Data("{}".utf8).write(to: url, options: .atomic)
                } else if let userDefaults {
                    for key in userDefaults.dictionaryRepresentation().keys where Self.isOwnedKey(key) {
                        userDefaults.removeObject(forKey: key)
                    }
                }
                hasUnannouncedChange = true
            }
        } catch { lock.lock(); writeFailure = SharedCredentialStore.safeDescription(error); lock.unlock() }
    }
}

public struct AppRegistration: Identifiable, Codable, Equatable, Sendable {
    public var id: String { bundleIdentifier }
    public let bundleIdentifier: String
    public let displayName: String
    public let version: String
    public let lastSeenAt: Date
    public let keychainVerifiedAt: Date?
}
