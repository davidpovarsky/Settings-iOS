# Adopting shared iTorah accounts in existing apps

This guide accompanies the working package at `Integrations/ITorahSharedAccountAdapter`. Its source changes are confined to the Settings repository. None of the sibling app sources below are changed by adding this package. Source inspection, package tests, simulator acceptance and signed multi-app acceptance are separate milestones.

## Contract

A host explicitly selects a `CredentialReference` (provider + account), HTTPS endpoint and model. The adapter resolves that exact reference through `SharedAccountStore.credentials` and validates the current Keychain record's permitted origin. It does not choose a default account, fall back to a private key, write a new record, migrate an old key, or grant access to any host document.

For API keys, `resolveAPIKey(_:expectedProvider:)` delegates to the SDK's destination-bound API. OAuth requires `resolveOAuth(_:expectedProvider:clientIdentifier:requiredScopes:now:)`, so a host must supply its real client identity and scope requirements. Calling the API-key method on an OAuth record fails. Missing, expired, locked, unbound and invalid records remain errors; the UI must not portray them as a disconnected account that can silently use another person's key.

The host must use the resolved endpoint and model together with the resolved key. Resolving a key for one endpoint and later applying a text field containing a different endpoint breaks this contract. The network client must also prevent forwarding credentials on a redirect to an unapproved origin. Initial URL validation does not authorize redirects.

Only selection metadata is Codable. A resolved connection is transient and redacts its debug description and reflection. This is not memory zeroization: Swift strings and the host's provider engine can retain copies. Keep the normal engine lifetime bounded and never place connection results in UserDefaults, CloudKit, logs, analytics, crash attachments or Shortcut payloads.

## Package and signing integration

The repository root publishes both existing implementations as SwiftPM products. Remote consumers should pin an exact reviewed commit that includes this root manifest:

```swift
// In the consumer's Package.swift:
dependencies: [
    .package(url: "https://github.com/davidpovarsky/Settings-iOS.git",
             revision: "<reviewed-full-commit-sha>")
]
// Add both products to the existing host target, not to every extension:
// .product(name: "SharedSettingsKit", package: "Settings-iOS")
// .product(name: "ITorahSharedAccountAdapter", package: "Settings-iOS")
```

In Xcode projects, add that repository with the **Revision** requirement and link these two products only to the participating host target. Do not point a sibling app at an unpushed revision or a moving release branch. The root manifest references the existing source directories; it introduces no copied SDK or parallel implementation.

The nested `SharedSettingsKit/Package.swift` and `Integrations/ITorahSharedAccountAdapter/Package.swift` remain compatible with local package development. A local integration checkout can instead add those two package directories, preserving their relative layout. Choose the root dependency or the nested dependencies for a host; do not add both forms to one target.

For the separate shared Keychain group used by iTorah Settings, preserve existing capabilities and add the following only to actual participating targets:

```xml
<!-- Entitlements: append; do not replace the existing arrays. -->
<key>com.apple.security.application-groups</key>
<array>
    <!-- Existing host-specific groups remain here. -->
    <string>group.com.itorah.shared</string>
</array>
<key>keychain-access-groups</key>
<array>
    <!-- Existing access groups remain here. -->
    <string>$(AppIdentifierPrefix)com.itorah.shared.credentials</string>
</array>

<!-- Info.plist: Xcode must expand this to the signed app ID prefix. -->
<key>SharedKeychainAccessGroup</key>
<string>$(AppIdentifierPrefix)com.itorah.shared.credentials</string>
```

Inspect expanded archive entitlements, embedded provisioning and the built Info.plist. An unexpanded or absent group must fail; do not substitute a hardcoded team prefix or silently switch to a private Keychain. Do not reorder existing access groups without checking items whose old callers omit `kSecAttrAccessGroup`: the first group is their default. Keep any newly added group at the end of an existing explicit list. If a target did not previously have an explicit list, preserve its previous application-identifier default group as the first entry before the new shared group.

An App Group identifier can itself act as a Keychain access group under Apple's rules, but the existing separate Settings group above is a different address. Adding the App Group alone does not grant access to an item stored in this separate group. Avoid creating a second competing vault under another group without a migration decision.

Every entitled app can access all items in a shared Keychain group. A provider allowlist or account metadata is a programming safeguard, not OS-enforced per-app isolation. Add group membership only to hosts/extensions that require those credentials. App Group membership is also not CloudKit synchronization; keep the apps' current CloudKit containers and account identities intact.

## Explicit picker and connection pattern

Use `availableAccounts(for:)` to populate a native picker for the provider the host already supports. Start with no selected shared account. Accounts marked `requiresEndpointConfirmation` cannot be used until an explicit confirmation/migration completes. An old default in Settings must not silently switch a host's current private account to shared mode.

```swift
import SharedSettingsKit
import ITorahSharedAccountAdapter

// These are metadata, safe to persist in the host's own settings if desired.
enum ExistingHostCredentialSource: Codable {
    case originalHost
    case shared(SharedAccountSelection)
}

// Inside the host's existing provider setup boundary:
switch credentialSource {
case .originalHost:
    // Execute the existing private-record resolver unchanged.
    break
case .shared(let selection):
    let connection = try adapter.resolveAPIKey(selection, expectedProvider: expectedProvider)
    try connection.withAPIKey { key in
        // Existing constructor receives connection.endpoint, connection.modelID, key.
        // No catch here that retries with a default account or original private key.
    }
}
```

`expectedProvider` comes from the host's supported provider configuration, not merely from echoing an untrusted selection. Preserve the original selected source when a key is temporarily unavailable. Show a fixed, localized storage error and offer a deliberate account choice. Do not print the error object or credential value to logs.

For OAuth, keep the provider's existing authorization and refresh flow. A group read does not make an OAuth client interchangeable. Tokens for an unrelated client or lacking required scopes must fail. This model-connection adapter is not a replacement for Anytype identity, Notion authorization, Sign in with Apple or another app's login.

## Verified consumer baselines and narrow changes

The following SHAs were inspected on 30 November 2026 (owner timezone). Branches are moving; recheck the exact base before applying a change. Use an isolated branch rather than an active writer's checkout. No changes described here imply that the target is already integrated or signed.

### Hanlin AI and MiniApps

Observed current host worktree: `C:\Users\DAVID\Code\hanlin-post149201-ui03-20261128`, branch `codex/hanlin-post149201-keyboard-fixture-20261129`, SHA `7c4cef60a3d539b4378d8bc345ac4c315391d00f`, clean and matching remote at inspection. Parallel integration branch `codex/hanlin-post149201-integration-20261128` was `1be854fa97803a473be7f4a9eac662b76b0bcc73`; neither name alone identifies the next release.

The original credential implementation is already substantial:

| Existing file | Role to preserve |
| --- | --- |
| `AI_HLY/Services/DataServices/HanlinAppProviderCredentials.swift` | APIKeys/SearchKeys/ToolKeys resolution, immutable Keychain generations, stale-record checks, durable read-back, explicit migration and recovery |
| `AI_HLY/Downstream/SDK/HanlinApplicationConfiguration.swift` | Per-host credentials policy and per-ModelContainer registry |
| `Packages/HanlinPlatform/Sources/HanlinScriptExtensions/HanlinKeychainCredentialStore.swift` | Original handle format, original store address and access behavior |
| `AI_HLY/Views/Components/APISettingView.swift` | Existing provider settings entry point |

The `.hanlin` configuration currently uses service `com.itorah.chavrusachat.provider-credentials`, access group `group.com.itorah.chavrusachat`, `synchronizable: true`. **Do not retarget that store to Settings' group or replace a generation handle with a raw key/reference from this adapter.** That would change the meaning of existing rows and their recovery chains.

The minimal addition is a downstream shared-selection adapter and a separate per-record nonsecret source choice. Keep `APIKeys.key`, `SearchKeys.key` and `ToolKeys.key` untouched when the person selects shared mode. At the existing request/configuration resolution seam, branch explicitly between original resolution and `resolveAPIKey`. Both paths remain bound to the existing record's container/account/workspace. Resolve shared credentials only after the same current-record/context checks used by the host; a new SDK view must not change the credential service of another account.

For a deliberate copy from an original host key to a shared account, call the existing throwing resolver from the owning host, create a fresh `CredentialRecord` in `SharedAccountStore` with a user-confirmed endpoint, read it back, and update only the nonsecret source choice. Keep the original generation/history. This is a separate user action; ordinary reads and startup never migrate it. On failure keep the original source choice unchanged. Existing synchronizable keys remain under their original policy unless a separate migration is completed.

The host and MiniApps already declare `group.com.itorah.shared`, but their explicit Keychain groups are host-specific `scriptwidget.services` groups. Append the separate shared credential group without disturbing those groups. Test original provider settings save, migration recovery and model-container isolation after adding any shared-mode hook.

### Maktabah / ChavrusaText / Otzaria native

Observed current worktree: `C:\Users\DAVID\Code\Maktabah-unified-study-layouts-20261129`, branch `codex/unified-study-layouts-20261129`. The initial inspected SHA `5d41493305bca679ecdbec5aa006ea8ca90f4765` advanced to `394bf069865ee358b54b8b9e7445d61e3e895842`, clean and matching remote at the subsequent check. The current source has a concurrent product owner. The first shared-account candidate is therefore prepared on an isolated branch from the latter exact revision, without mutating that active branch or its pinned `Vendor` tree.

Exact existing connection seams:

- `Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinChatView.swift`: `OtzariaHanlinConnectionView` owns endpoint/model/credential fields and the explicit Connect action.
- `Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinChatSession.swift`: `configure(endpoint:modelID:credential:allowCurrentWorkRead:)` creates an immutable `OtzariaHanlinConnectionRequest`, validates the connection and preserves the current-work consent protocol.

Add the shared-account picker to that existing form and feed its selected result into the existing action:

```swift
// In OtzariaHanlinConnectionView's explicit shared Connect action:
let connection = try sharedAdapter.resolveAPIKey(selectedSharedAccount, expectedProvider: .openAI)
connection.withAPIKey { key in
    session.configure(
        endpoint: connection.endpoint.absoluteString,
        modelID: connection.modelID,
        credential: key,
        allowCurrentWorkRead: allowCurrentWorkRead
    )
}
```

The example is for the host's current OpenAI path. A custom compatible provider needs a deliberate host mapping and the selected custom provider's exact identifier; do not accept arbitrary providers just because the Keychain group is readable. Preserve the current-work toggle's default and the owner/session validation. Do not call `configure` from startup or background account refresh, and do not grant read consent merely because the credential resolved. A resolved key does not imply the connection completed successfully; the existing session reports its outcome.

The iOS target is `com.davidpovarsky.chavrusatext` and uses `Source/ChavrusaText-iOS.entitlements`, which already includes `group.com.itorah.shared`. `Source/Maktabah.entitlements` is the separate macOS target. Treat Maktabah/ChavrusaText names as aliases of the same iOS installation unless a real distinct target is verified; do not create a new bundle identity to repair duplicate registry labels.

### Current Pinkha / Anytype

Observed worktree: `C:\Users\DAVID\Code\anytype-unified-study-sdk-release-20261129`, branch `codex/unified-study-sdk-release-repair-20261129`. Local source `1023bc665e2f5810e472adb424bcf73eebce813d` was clean; remote moved to `a0c737b509e7419af72902b6dd13f0dc383f2e6e`. The same configure seam was inspected in that newer remote SHA. This is an active SDK branch, not proof of a current signed product identity.

Exact connection seams:

- `Anytype/Sources/Pinkha/AI/PinkhaHanlinChatView.swift`: explicit endpoint/model/credential input and Connect button.
- `Anytype/Sources/Pinkha/AI/PinkhaHanlinChatPresentation.swift`: `configure(endpoint:model:credential:)`, with installation, account-owner, foreground-scene and session validation.

```swift
// In the existing explicit shared Connect action:
let connection = try sharedAdapter.resolveAPIKey(selectedSharedAccount, expectedProvider: .openAI)
connection.withAPIKey { key in
    presentation.configure(endpoint: connection.endpoint.absoluteString,
                           model: connection.modelID,
                           credential: key)
}
```

Keep `PinkhaHanlinAccountOwner` and all existing invalidation/source-authority checks. Do not edit `SeedService`, recovery phrases or Anytype's login storage. Selection of a model API account does not transfer Anytype identity or permission to read/write a document.

Inspected project configuration still uses `io.anytype.app` / `io.anytype.app.dev`, and the inspected production entitlement file has `group.io.anytype.app`. Before signing, identify the actual downstream product bundle/profile and append capabilities to its actual production entitlement path. Do not assume the legacy `com.itorah.chavrusanotes` identity applies to this product.

### Legacy Pinkha, Zmanim and iTorahShortcutsKit

These are separate adoption decisions, not additional proof of the three hosts above.

| Consumer | Observed source | Existing seam and preservation requirement |
| --- | --- | --- |
| Legacy Pinkha | Remote `torah-ux-knowledge-tab` at `24e074d5557dba632d36dbb71fda8cf9acb8d3ac` | `app/Packages/PinkhaCore/Sources/PinkhaCore/Keychain.swift` stores manual `notion.token` under service `com.itorah.chavrusanotes`, `WhenUnlockedThisDeviceOnly`, no explicit group. `ImportFeature/NotionImportView.swift` owns reads/saves. Preserve private token and require explicit migration; this model adapter does not implement Notion OAuth. |
| Zmanim | `feature/met-weather-widget-paging-eod` at `83c883ba455fd1ede7d754b2f716cda1872faccb` | `Sources/Shared/AppGroupStore.swift`, `Locations/LocationPreferencesStore.swift`; own group `group.com.davidpovarsky.zmanim`. No API-key use found in scoped source scan. Add only needed nonsecret preferences; do not give all widgets shared secrets. |
| iTorahShortcutsKit | `main` at `927141c25475f99a0f2a5e1b4e2318005bc99fa1` | `BridgeConfiguration.host` reads `iTorahShortcutsAppGroup` from host Info.plist. `Models.swift` / `Storage.swift` implement payload storage. Keep secrets out of payloads. The NotificationLab entitlement had no App Group; generic SDK configuration is not signed acceptance. |
| Legacy Otzaria Flutter | Local `dev` at `f739b618701d054857aae695d074b3f47859015f` | Separate repository/product. No credential hook found in scoped Swift/Dart scan. Do not label it integrated because Maktabah native passes. |

## Required acceptance and evidence

The package tests exercise the actual SharedSettingsKit account store with an instrumented in-memory Keychain backend: explicit selection, same-origin normalization, different-host/port rejection, missing account and absent selection without defaults, provider mismatch, legacy nonmigration, storage errors, deletion and origin changes, OAuth client/scope/expiry, invalid decoded selection and redaction. The root native executor reports 45 core tests and 19 adapter tests passed on Mac/Xcode 27 at integrated source `d016266`. The new repository-root manifest still needs its own package-resolution/test check after integration; earlier nested-package results do not establish a new consumer's build or signing.

For each adopted host, record its exact source SHA and the narrow downstream diff. Run its existing private-key/metadata/migration/context-isolation tests plus the new shared-source path. Then install two separately signed participating apps, confirm real App Group and Keychain entitlements, and prove read/update/delete across them using disposable accounts. Reopen each app and verify selected account/model/origin remain correct. Check locked/unavailable storage and confirm no fallback. Preserve original credentials and test returning to original-host mode.

For Maktabah and Pinkha, verify that using a shared account does not grant document access or bypass existing current-work/account ownership checks. For Hanlin, verify both original and shared paths on distinct ModelContainers and confirm generation handles/recovery remain intact. App Group container access, a successful unit test, or a Settings receipt is not this multi-app proof.

## Primary Apple references

- [Sharing Keychain items among apps](https://developer.apple.com/documentation/security/sharing-access-to-keychain-items-among-a-collection-of-apps): group membership, default group order and App Group use as Keychain groups.
- [Configuring App Groups](https://developer.apple.com/documentation/xcode/configuring-app-groups): registration and shared containers.
- [Restricting Keychain item accessibility](https://developer.apple.com/documentation/security/restricting-keychain-item-accessibility): device state, restoration and user presence.
- [ASWebAuthenticationSession](https://developer.apple.com/documentation/authenticationservices/aswebauthenticationsession): provider authentication session and callback handling.

The references support platform behavior. The branch/path/implementation observations above come from the pinned repository source, not from these general documents.
