#if DEBUG
import Foundation
import SharedSettingsKit
import SwiftUI

struct SharingProbeRequest {
    let action: String
    let nonce: String

    static func fromArguments() -> Self? {
        let args = ProcessInfo.processInfo.arguments
        for action in ["write", "verify", "cleanup"] {
            if let index = args.firstIndex(of: "--sharing-\(action)"), args.indices.contains(index + 1),
               UUID(uuidString: args[index + 1]) != nil {
                return .init(action: action, nonce: args[index + 1])
            }
        }
        return nil
    }
}

struct SharingProbeView: View {
    let request: SharingProbeRequest
    @State private var status = "pending"

    var body: some View {
        Text(status).accessibilityIdentifier("sharing.result")
            .task {
                do {
                    let provider = ProviderIdentifier(rawValue: "qa.sharing.\(request.nonce)")
                    let first = CredentialReference(providerID: provider, accountID: "first")
                    let reply = CredentialReference(providerID: provider, accountID: "reply")
                    let endpoint = URL(string: "https://sharing-test.invalid")!
                    guard let container = FileManager.default.containerURL(
                        forSecurityApplicationGroupIdentifier: SharedPreferencesStore.defaultAppGroupName) else {
                        throw SharedSettingsError.appGroupUnavailable(SharedPreferencesStore.defaultAppGroupName)
                    }
                    let marker = container.appendingPathComponent("qa-\(request.nonce).json")
                    switch request.action {
                    case "write":
                        try SharedAccountStore.shared.save(.init(reference: first, secret: "probe-\(request.nonce)",
                                approvedEndpoint: endpoint), displayName: "Synthetic sharing probe")
                        try Data(request.nonce.utf8).write(to: marker, options: .atomic)
                        status = "write-passed"
                    case "verify":
                        guard try SharedCredentialStore.shared.credential(for: reply, destination: endpoint) == "reply-\(request.nonce)",
                              String(data: try Data(contentsOf: marker), encoding: .utf8) == "reply-\(request.nonce)" else {
                            throw SharedSettingsError.verificationFailed
                        }
                        status = "cross-app-passed"
                    default:
                        try SharedAccountStore.shared.delete(first)
                        try SharedAccountStore.shared.delete(reply)
                        if FileManager.default.fileExists(atPath: marker.path) { try FileManager.default.removeItem(at: marker) }
                        status = "cleanup-passed"
                    }
                } catch {
                    status = "failed: \(SharedCredentialStore.safeDescription(error))"
                }
            }
    }
}
#endif
