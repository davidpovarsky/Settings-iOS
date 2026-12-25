# Shared accounts and settings contract

## Ownership and storage

SharedSettingsKit is a library each participating app imports. iTorah Settings is a management client; it does not have to run for another app to use a shared account. App Group sharing is local to a device and does not imply iCloud or CloudKit synchronization.

| Data | Location | Authority |
| --- | --- | --- |
| API key; OAuth access/refresh tokens; client/scopes/expiry; approved endpoint | Generic-password item in the shared Keychain group | The secure record |
| Account label, selected account, AI provider/model choices, custom providers, migration markers and app receipts | App Group container, SharedSettingsKit/preferences-v2.json | Configuration; never grants access to a new server |
| Models of each account, last model used (shared and per app) | Same App Group document, `account.models.*` and `account.lastModel.*` | Display and selection only; the Keychain decides whether the account exists |
| Existing private app credentials | The owning app's storage until verified migration/cleanup | The owning app's adapter |
| Apple Account password, unrelated sessions or browser cookies | Not collected or imported | System/provider authentication |

The service remains com.itorah.shared.credentials. The original primary account key remains the provider identifier, preserving the actual old Keychain address. A versioned envelope distinguishes new records from raw legacy strings. Additional accounts use an unambiguous encoding of provider and account identifiers. Keychain account attributes can be enumerated without requesting secret values, allowing recovery if a process stops after a secure write but before its metadata write.

Every participating signed binary needs the existing App Group and chosen Keychain group in its entitlements and provisioning profile. This project retains the separately named Keychain group:

    <key>com.apple.security.application-groups</key>
    <array><string>group.com.itorah.shared</string></array>
    <key>keychain-access-groups</key>
    <array><string>$(AppIdentifierPrefix)com.itorah.shared.credentials</string></array>

The host's Info.plist must contain SharedKeychainAccessGroup with the **build-expanded** same value. No developer-team prefix is embedded in SDK code. Check the actual signed values; do not assume an App ID prefix from a team identifier. A missing, unresolved, or unauthorized group produces an error. App Group identifiers can themselves be Keychain groups on supported Apple platforms; this implementation does not silently move the existing service to another address.

The default accessibility is kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly, with kSecAttrSynchronizable false. Approved background consumers can read after the device's first unlock. ThisDeviceOnly prevents migration to a different device through backup restoration; it is not a claim that encrypted backups contain no Keychain material. A backend can use whenUnlockedThisDeviceOnly when appropriate. A Face ID prompt around one app's UI does not restrict other entitled apps.

Entitlements are the security boundary. AppDescriptor.expectedProviders and SharedAppClient guards prevent accidental mismatches in cooperative code; they cannot restrict an app already entitled to the group. Use separate groups for different trust domains. Do not grant unnecessary app extensions the credential group.

## Account API

    let reference = CredentialReference(providerID: .openAI, accountID: UUID().uuidString)
    let record = CredentialRecord(
        reference: reference,
        secret: enteredKey,
        approvedEndpoint: URL(string: "https://api.openai.com/v1")!
    )
    try SharedAccountStore.shared.save(record, displayName: "Personal")
    try SharedAccountStore.shared.setDefaultAccount(reference)

    let accounts = try SharedAccountStore.shared.accounts(for: .openAI)
    let key = try SharedCredentialStore.shared.credential(
        for: reference,
        destination: URL(string: "https://api.openai.com/v1/models")!
    )

The UI authenticates reveal, replace, migration confirmation and deletion. It clears revealed values and entry fields when inactive. It explicitly confirms an endpoint-origin change before saving a replacement record.

Account listing derives reference, endpoint, timestamp and binding state from actual Keychain records. Only the display name comes from shared metadata. A configured flag cannot fabricate a credential. Missing access, locked storage, corrupt data and denied authentication are not “not configured.” Throwing APIs and CredentialStatus preserve those failures.

Provider-only raw accessors remain for original-app compatibility and explicit migration, not for attaching a key to a request. Legacy Bool/masked helpers are deprecated and retain failures in lastCompatibilityFailure. Production clients use throwing/status APIs. Legacy setters preserve an existing versioned envelope instead of discarding the approved endpoint.

Endpoint authorization requires HTTPS, no embedded credentials, no query/fragment in a saved base endpoint, and the same normalized host/effective port. Editing a provider URL cannot authorize an old key for a new origin. Network clients must reject redirects or revalidate each destination before forwarding credentials. The SDK does not make provider network requests or store response bodies.

OAuth records include the actual client identifier, granted scopes and expiration. The oauthRecord API validates these fields. Hosts still own supported OAuth flows, PKCE, consent, refresh and revocation. Sharing storage does not make one provider client's token a login to another app. Never copy Apple/Google/ChatGPT sessions or collect Apple Account passwords.

Deleting a shared record removes its local availability to all entitled consumers; it does not remotely revoke it. Host-only sign-out should clear that host's selection/session without deleting the shared account. Global removal and remote revocation are separate explicit operations.

## Nonsecret persistence and custom providers

The actual container is resolved with FileManager.containerURL(forSecurityApplicationGroupIdentifier:). Constructing a UserDefaults suite alone is never entitlement evidence. Missing access fails writes; production has no silent in-memory fallback.

Cooperating processes use flock and atomic JSON replacement. Provider/model/fallback defaults commit together. Readers see complete documents. Corrupt metadata is surfaced and retained. The original SDK's scoped nonsecret defaults import on the first new write; unrelated keys are excluded, and old data is retained.

Tests may inject a suite and temporary directory. Such stores report injected, never available, and are not signed-group evidence.

Use ProviderIdentifier.customAI(identifier:) with a persisted UUID for new custom providers. Display-name-derived identifiers can collide. ProviderRegistry.registerCustom validates HTTPS and persists descriptors for other instances to reload. The descriptor's `api` holds the request format; nil means OpenAI-compatible, and unknown values are kept. An older kit that saves the same provider again drops it. customProviders() lists them and throws when they cannot be read. Rejected: a second list for the format, because descriptors were shared already and two lists could disagree. Native Apple Maps has no personal-key placeholder endpoint. Ollama addresses are device-specific; a credential-bearing connection needs an explicit HTTPS endpoint.

## Shared models, last model and change signal

    let accounts = SharedAccountStore.shared
    try accounts.saveModels([SharedModel(id: "model-id", displayName: "Model", companyKey: "company")], for: reference)
    try accounts.setModelEnabled(false, modelID: "model-id", for: reference)
    let list = try accounts.modelList(for: reference)

    try accounts.recordLastUsedModel(SharedModelSelection(reference: reference, modelID: "model-id"), appID: bundleID)
    let last = try accounts.lastUsedModel(appID: bundleID)

    for await _ in SharedPreferencesStore.shared.changes() { /* read the stores again */ }

- saveModels replaces the list after a refresh. A stored model keeps its enabled state, so one app's refresh cannot undo a choice made in another. A manually typed model must be included in the list, or the next refresh removes it.
- addModels adds to the list in one transaction and leaves existing models as they are. Do not read the list and call saveModels for this: another app's change in between would be lost.
- recordLastUsedModel updates the app's own last model and the shared one. An app without its own follows the shared one; clearLastUsedModel(appID:) returns to that state.
- lastUsedModel is nil when the account is gone or the model is missing or disabled. Removing an account leaves an emptied entry for each app that used it, because deleting the entry would silently move that app to the shared model, possibly on another account.
- Values are versioned. Fields and versions written by a newer kit are kept. An incompatible future format must use a new key.
- changes() combines a Darwin notification without data and the app's return to the foreground. Suspended apps may miss the notification. Identical writes do not signal. Older kits do not send the signal, and neither do calls that write only to SharedCredentialStore.

Rejected: a separate models file (account removal and model removal could no longer commit in one document); cleaning up models of accounts that seem missing on read (an app with a wrong Keychain group would erase everyone's lists); UserDefaults observation (not delivered between apps for this JSON document).

## App integration and honest status

Each host creates SharedAppClient and calls connect(version:) using its actual bundle identity. This verifies the local container, writes/reads/deletes a unique nonsecret Keychain probe, and publishes keychainVerifiedAt only after success. observedRegisteredApps shows last observed participation, not installed/running status or proof every integration is deployed.

Real cross-app acceptance uses two separately signed apps with the same groups, writes from one, reads/updates from the other, and checks locked/background behavior under the selected accessibility policy. A simulator compile, metadata flag, imported library or one-process unit test is not this proof.

SharedAppClient.apiKey checks the intended provider and uses the destination-bound store. A production app with its own provider/account selection should preserve explicit selection and never silently replace an in-progress request's account or model from central defaults. Adoption is an explicit user action in that app.

## Migration

Each owning app implements LegacyCredentialSource:

1. readEntries reads original storage into typed records in memory. Each includes a source ID, account reference, label and approved endpoint.
2. MigrationCoordinator locks the shared store, validates the batch, atomically inserts absent items and reads them back. Different existing values cause a conflict. Matching copies are reused after interruption.
3. Sources are retained by default. For explicitly selected cleanup, removeIfUnchanged must re-read the host's original and delete only if it still matches the entry. A newer original must return false.
4. Completion is recorded only after all requested copies and optional removals succeed. Unverified sources remain on failure; verified destinations are reused on retry. Copy-only completion does not skip a later cleanup pass.

For the old provider-only batch API, unknown destinations require confirmation. The management app can call confirmLegacyPrimary after authenticating and confirming a server. It cannot read another app's private sandbox.

The lock coordinates this SDK's participants. Older software writing the same Keychain service directly does not obey it; freeze or route legacy writes during migration. Atomic insertIfAbsent never overwrites another process's winner. Ordinary writes retry only the specific update/add duplicate race and propagate entitlement/lock failures.

## Verification boundary

Regression tests cover account separation/selection, endpoint/client/scope validation, metadata tampering, primary compatibility, durable custom providers, failure propagation, orphan recovery, interrupted migration, source-cleanup conflicts, receipt sequencing, scoped cleanup and coordinated file writes. Injected-backend tests do not prove signed iOS entitlements, cross-app execution, hardware authentication or live OAuth. Release evidence records those separately.
