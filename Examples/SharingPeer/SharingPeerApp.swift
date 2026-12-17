import Foundation
import SharedSettingsKit
import SwiftUI

/// A separate executable used only by acceptance tests. Never archived or shipped.
@main
struct SharingPeerApp: App {
    @State private var status = "pending"
    var body: some Scene {
        WindowGroup {
            Text(status).accessibilityIdentifier("sharing.peer.result")
                .task {
                    let args = ProcessInfo.processInfo.arguments
                    guard let index = args.firstIndex(of: "--sharing-reply"), args.indices.contains(index + 1),
                          UUID(uuidString: args[index + 1]) != nil else { status = "missing-test-nonce"; return }
                    let nonce = args[index + 1]
                    do {
                        let provider = ProviderIdentifier(rawValue: "qa.sharing.\(nonce)")
                        let first = CredentialReference(providerID: provider, accountID: "first")
                        let reply = CredentialReference(providerID: provider, accountID: "reply")
                        let endpoint = URL(string: "https://sharing-test.invalid")!
                        guard let container = FileManager.default.containerURL(
                            forSecurityApplicationGroupIdentifier: SharedPreferencesStore.defaultAppGroupName) else {
                            throw SharedSettingsError.appGroupUnavailable(SharedPreferencesStore.defaultAppGroupName)
                        }
                        let marker = container.appendingPathComponent("qa-\(nonce).json")
                        guard try SharedCredentialStore.shared.credential(for: first, destination: endpoint) == "probe-\(nonce)",
                              String(data: try Data(contentsOf: marker), encoding: .utf8) == nonce else {
                            throw SharedSettingsError.verificationFailed
                        }
                        try SharedAccountStore.shared.save(.init(reference: reply, secret: "reply-\(nonce)",
                                        approvedEndpoint: endpoint), displayName: "Synthetic sharing reply")
                        try Data("reply-\(nonce)".utf8).write(to: marker, options: .atomic)
                        status = "peer-passed"
                    } catch {
                        status = "failed: \(SharedCredentialStore.safeDescription(error))"
                    }
                }
        }
    }
}
