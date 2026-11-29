# ITorahSharedAccountAdapter

An executable Swift package for connecting an existing application to a **person-selected** account in `SharedSettingsKit`. It reads the real `SharedAccountStore` and delegates origin, record kind, expiry, OAuth client and scope checks to its secure credential store.

The package has no network client, account migration, login UI or background service. The host retains its existing engine, account identity, consent and authorization controls.

```swift
import Foundation
import SharedSettingsKit
import ITorahSharedAccountAdapter

let adapter = ITorahSharedAccountAdapter()

// Create this only after the person chooses the account, server and model.
let selection = try SharedAccountSelection(
    reference: CredentialReference(providerID: .openAI, accountID: "work"),
    approvedEndpoint: URL(string: "https://api.openai.com/v1")!,
    modelID: selectedModelID
)
let connection = try adapter.resolveAPIKey(selection, expectedProvider: .openAI)
connection.withAPIKey { key in
    // Pass connection.endpoint, connection.modelID and key together to the
    // existing provider/session constructor. Keep its existing consent checks.
}
```

No selection, a deleted account or an unavailable Keychain throws. There is no default-account or private-key fallback. Legacy unbound keys require a separate, explicit migration in Settings. Only `SharedAccountSelection` is Codable; secret-bearing results redact their descriptions and reflection and must not be persisted.

OAuth has a separate `resolveOAuth` API with required host client ID and required scopes. The adapter does not assume that a token for one application is valid for another, and never refreshes or revokes tokens automatically.

## Build and test

The relative package dependency expects this directory to remain at `Integrations/ITorahSharedAccountAdapter` beside the repository's `SharedSettingsKit` directory. Integrate both local packages from a pinned checkout of this repository. The consumer adoption guide has the precise existing app seams and signing prerequisites.

```sh
swift test --package-path Integrations/ITorahSharedAccountAdapter
```

The focused suite uses the real account store with an instrumented in-memory Keychain backend. It verifies provider/origin/client/scope boundaries, no fallback or automatic migration, deletion/rotation, error preservation and redacted output. It does **not** prove a signed App Group, cross-app Keychain access or physical-device operation; those require the release owner's native acceptance.

See [consumer adoption](../../docs/consumer-adoption.md).
