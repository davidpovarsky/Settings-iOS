import Foundation
import SharedSettingsKit

/// Nonsecret input from an explicit account/server/model selection in the host app.
///
/// This value can be stored beside a host's settings, but is not authorization to
/// access the host's documents, migrate a private key, or reuse an OAuth client.
/// Decoding validates its shape; every resolution still reads the actual Keychain
/// record and checks its current origin and expiry.
public struct SharedAccountSelection: Hashable, Codable, Sendable {
    public let reference: CredentialReference
    public let approvedEndpoint: URL
    public let modelID: String

    public init(reference: CredentialReference, approvedEndpoint: URL, modelID: String) throws {
        self.reference = reference
        self.approvedEndpoint = try EndpointSecurity.validate(approvedEndpoint)
        let model = modelID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !model.isEmpty, model.utf8.count <= 128,
              !model.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else {
            throw SharedAccountAdapterError.invalidModel
        }
        self.modelID = model
    }

    private enum CodingKeys: String, CodingKey {
        case reference, approvedEndpoint, modelID
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(reference: values.decode(CredentialReference.self, forKey: .reference),
                      approvedEndpoint: values.decode(URL.self, forKey: .approvedEndpoint),
                      modelID: values.decode(String.self, forKey: .modelID))
    }
}

public enum SharedAccountAdapterError: Error, LocalizedError, Equatable, Sendable {
    case selectionRequired
    case providerMismatch
    case accountNotFound
    case invalidModel

    public var errorDescription: String? {
        switch self {
        case .selectionRequired: "Choose a shared account before connecting."
        case .providerMismatch: "The selected account belongs to a different provider."
        case .accountNotFound: "The selected shared account is no longer available. Choose an account again."
        case .invalidModel: "Enter a valid model identifier before connecting."
        }
    }
}
