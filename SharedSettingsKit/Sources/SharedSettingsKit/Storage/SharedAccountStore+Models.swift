import Foundation

/// Shared models and the last model used. Values live beside the account metadata in the
/// App Group document: older kits keep keys they do not know when they rewrite it.
extension SharedAccountStore {
    private static let formatVersion = 1
    private static let sharedLastUsedKey = "account.lastModel.shared"
    private static let appLastUsedPrefix = "account.lastModel.app."

    private func modelsKey(_ reference: CredentialReference) -> String { "account.models.\(reference.id)" }

    // MARK: Models

    /// Nil when the account does not exist or its models were never saved.
    public func modelList(for reference: CredentialReference) throws -> SharedModelList? {
        try preferences.requireAccessible()
        // The Keychain decides whether an account exists; an older kit may delete the
        // account without knowing that it has models.
        guard try credentials.containsCredential(for: reference),
              let fields = try preferences.readFields(key: modelsKey(reference)) else { return nil }
        guard let refreshedAt = fields["refreshedAt"] as? Double else { throw SharedSettingsError.persistenceFailure }
        return SharedModelList(reference: reference, models: try modelFields(in: fields).map(model(from:)),
                               refreshedAt: Date(timeIntervalSinceReferenceDate: refreshedAt))
    }

    /// Replaces the account's models with a freshly fetched list. Models already stored keep
    /// their enabled state, and their company key when the new value is nil. `isEnabled`
    /// applies to new models only. Repeated identifiers keep the first entry.
    public func saveModels(_ models: [SharedModel], for reference: CredentialReference,
                           refreshedAt: Date = Date()) throws {
        for model in models { try validate(model) }
        try preferences.withExclusiveAccess {
            try requireAccount(reference)
            var fields = try preferences.readFields(key: modelsKey(reference)) ?? [:]
            var stored: [String: [String: Any]] = [:]
            if !fields.isEmpty {
                for entry in try modelFields(in: fields) { stored[try model(from: entry).id] = entry }
            }
            var seen = Set<String>()
            fields["models"] = models.filter { seen.insert($0.id).inserted }.map { model -> [String: Any] in
                var entry = stored[model.id] ?? ["id": model.id, "enabled": model.isEnabled]
                entry["name"] = model.displayName
                if let companyKey = model.companyKey { entry["company"] = companyKey }
                return entry
            }
            fields["refreshedAt"] = refreshedAt.timeIntervalSinceReferenceDate
            try write(fields, key: modelsKey(reference))
        }
    }

    /// Adds models without a refresh, in one transaction: reading the list and calling
    /// `saveModels` separately could drop a model another app adds in between. Models that
    /// are already listed stay exactly as they are, including a disabled one.
    public func addModels(_ models: [SharedModel], for reference: CredentialReference) throws {
        try preferences.withExclusiveAccess {
            try requireAccount(reference)
            let current = try modelList(for: reference)
            let known = Set(current?.models.map(\.id) ?? [])
            let new = models.filter { !known.contains($0.id) }
            guard !new.isEmpty else { return }
            // Not a refresh, so the date of the last one is kept. A list that was never
            // fetched is dated in the distant past, and apps know to fetch it.
            try saveModels((current?.models ?? []) + new, for: reference,
                           refreshedAt: current?.refreshedAt ?? .distantPast)
        }
    }

    public func setModelEnabled(_ isEnabled: Bool, modelID: String, for reference: CredentialReference) throws {
        try preferences.withExclusiveAccess {
            try requireAccount(reference)
            guard var fields = try preferences.readFields(key: modelsKey(reference)) else {
                throw SharedSettingsError.invalidIdentifier
            }
            var entries = try modelFields(in: fields)
            guard let index = entries.firstIndex(where: { $0["id"] as? String == modelID }) else {
                throw SharedSettingsError.invalidIdentifier
            }
            entries[index]["enabled"] = isEnabled
            fields["models"] = entries
            try write(fields, key: modelsKey(reference))
        }
    }

    // MARK: Last used

    /// The app's own last model, or the shared one if the app never recorded its own.
    /// Nil when the applicable choice points to a removed account or to a removed or
    /// disabled model. It never moves on to a different account.
    public func lastUsedModel(appID: String) throws -> SharedModelSelection? {
        try preferences.requireAccessible()
        let ownKey = try appLastUsedKey(appID)
        guard let fields = try preferences.readFields(key: ownKey)
                ?? preferences.readFields(key: Self.sharedLastUsedKey),
              let selection = try storedSelection(from: fields) else { return nil }
        return try isUsable(selection) ? selection : nil
    }

    /// Records a use in one app: its own last model and the shared one, in one write.
    /// The model must be enabled in the account's saved list.
    public func recordLastUsedModel(_ selection: SharedModelSelection, appID: String) throws {
        let ownKey = try appLastUsedKey(appID)
        try preferences.withExclusiveAccess {
            try requireAccount(selection.reference)
            guard try isUsable(selection) else { throw SharedSettingsError.invalidIdentifier }
            var changes: [String: Any?] = [:]
            for key in [ownKey, Self.sharedLastUsedKey] {
                var fields = try preferences.readFields(key: key) ?? [:]
                fields["provider"] = selection.reference.providerID.rawValue
                fields["account"] = selection.reference.accountID
                fields["model"] = selection.modelID
                changes[key] = try encoded(fields)
            }
            try preferences.writeObjects(changes)
        }
    }

    /// Forgets the app's own choice, so that it follows the shared one again.
    public func clearLastUsedModel(appID: String) throws {
        try preferences.writeObject(nil, forKey: appLastUsedKey(appID))
    }

    // MARK: Account removal

    /// Must run inside the caller's exclusive transaction.
    internal func removeModelData(for reference: CredentialReference) throws {
        var changes: [String: Any?] = [:]
        // updateValue, because assigning nil by subscript would drop the key from `changes`.
        changes.updateValue(nil, forKey: modelsKey(reference))
        let appKeys = try preferences.allKeys(withPrefix: Self.appLastUsedPrefix)
        for key in appKeys + [Self.sharedLastUsedKey] {
            // An unreadable entry must not block removing an account; reads still report it.
            guard var fields = try? preferences.readFields(key: key),
                  (try? storedSelection(from: fields))?.reference == reference else { continue }
            // Keep an emptied entry. Without it the app would silently follow the shared
            // choice, which may belong to another account.
            for name in ["provider", "account", "model"] { fields.removeValue(forKey: name) }
            changes[key] = try encoded(fields)
        }
        try preferences.writeObjects(changes)
    }

    // MARK: Helpers

    private func requireAccount(_ reference: CredentialReference) throws {
        guard try credentials.containsCredential(for: reference) else { throw SharedSettingsError.accountNotFound }
    }

    private func isUsable(_ selection: SharedModelSelection) throws -> Bool {
        try modelList(for: selection.reference)?.models
            .contains { $0.id == selection.modelID && $0.isEnabled } ?? false
    }

    private func appLastUsedKey(_ appID: String) throws -> String {
        guard isValidText(appID, maximumBytes: 200) else { throw SharedSettingsError.invalidIdentifier }
        return Self.appLastUsedPrefix + appID
    }

    private func validate(_ model: SharedModel) throws {
        // 128 bytes is also SharedAccountSelection's limit, so every saved model can be used.
        guard isValidText(model.id, maximumBytes: 128),
              model.companyKey.map({ isValidText($0, maximumBytes: 200) }) ?? true else {
            throw SharedSettingsError.invalidIdentifier
        }
        guard isValidText(model.displayName, maximumBytes: 400) else { throw SharedSettingsError.invalidDisplayName }
    }

    private func isValidText(_ text: String, maximumBytes: Int) -> Bool {
        !text.isEmpty && text.utf8.count <= maximumBytes
            && text == text.trimmingCharacters(in: .whitespacesAndNewlines)
            && !text.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
    }

    private func encoded(_ fields: [String: Any]) throws -> String {
        var fields = fields
        // Never lower the version of a value a newer kit wrote.
        fields["version"] = max(fields["version"] as? Int ?? 0, Self.formatVersion)
        return try SharedPreferencesStore.encodeFields(fields)
    }

    private func write(_ fields: [String: Any], key: String) throws {
        try preferences.writeObject(encoded(fields), forKey: key)
    }

    private func modelFields(in fields: [String: Any]) throws -> [[String: Any]] {
        guard let models = fields["models"] as? [[String: Any]] else { throw SharedSettingsError.persistenceFailure }
        return models
    }

    private func model(from fields: [String: Any]) throws -> SharedModel {
        guard let id = fields["id"] as? String, let isEnabled = fields["enabled"] as? Bool else {
            throw SharedSettingsError.persistenceFailure
        }
        return SharedModel(id: id, displayName: fields["name"] as? String,
                           companyKey: fields["company"] as? String, isEnabled: isEnabled)
    }

    /// Nil for an entry that was emptied when its account was removed.
    private func storedSelection(from fields: [String: Any]) throws -> SharedModelSelection? {
        if fields["provider"] == nil, fields["account"] == nil, fields["model"] == nil { return nil }
        guard let provider = fields["provider"] as? String, let account = fields["account"] as? String,
              let model = fields["model"] as? String else { throw SharedSettingsError.persistenceFailure }
        return SharedModelSelection(
            reference: CredentialReference(providerID: ProviderIdentifier(rawValue: provider), accountID: account),
            modelID: model)
    }
}
