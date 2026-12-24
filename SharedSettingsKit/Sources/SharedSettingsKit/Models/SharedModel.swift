import Foundation

/// One model offered by a shared account. Display data only; never a credential.
public struct SharedModel: Identifiable, Hashable, Sendable {
    /// The provider's model identifier, as sent in requests.
    public let id: String
    public var displayName: String
    /// Key of the company that makes the model, used to choose its icon. Nil when unknown.
    public var companyKey: String?
    public var isEnabled: Bool

    /// A nil or blank display name falls back to the identifier.
    public init(id: String, displayName: String? = nil, companyKey: String? = nil, isEnabled: Bool = true) {
        self.id = id
        let name = displayName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.displayName = name.isEmpty ? id : name
        self.companyKey = companyKey
        self.isEnabled = isEnabled
    }
}

/// The models of one shared account, in the order the refreshing app supplied them.
public struct SharedModelList: Equatable, Sendable {
    public let reference: CredentialReference
    public let models: [SharedModel]
    public let refreshedAt: Date
}

/// A model together with the exact account it was used with.
public struct SharedModelSelection: Hashable, Sendable {
    public let reference: CredentialReference
    public let modelID: String

    public init(reference: CredentialReference, modelID: String) {
        self.reference = reference
        self.modelID = modelID
    }
}
