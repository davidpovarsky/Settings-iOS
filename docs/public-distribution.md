# Public iTorah Settings distribution

## Product boundary

The shipping application is `iTorahSettings.xcodeproj`, scheme `iTorahSettings`,
bundle `com.itorah.settings`. `project.yml` is its reproducible XcodeGen source.
Its application sources/resources come exclusively from `PublicSettings/` and
the local `SharedSettingsKit` package. The app uses public SwiftUI, UIKit,
Security and LocalAuthentication APIs. It manages iTorah service credentials;
it does not pretend to modify Wi-Fi, system passwords or Apple Intelligence.

The historical `Preferences.xcodeproj` is retained as scheme `SettingsLab`, bundle
`com.itorah.settings.lab`. It is excluded from archive installation and has no
production shared credential/App Group entitlements. Private system controllers
and wallpaper experiments remain only there, not as hidden production features.

`SharingPeer` is a separate QA executable, never embedded in the public archive.
DEBUG-only component and cross-process entrypoints are removed by Release
compilation. The exported binary gate checks their absence.

## Reproducible checks

```sh
xcodegen generate --spec project.yml
python3 scripts/verify-public-target.py
swift test --package-path SharedSettingsKit
swift test --package-path Integrations/ITorahSharedAccountAdapter
xcodebuild test -project iTorahSettings.xcodeproj -scheme iTorahSettings \
  -destination 'platform=iOS Simulator,id=YOUR_OWNED_SIMULATOR' \
  -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO
```

Use the verified Mac runner first. Retain the exact source SHA, toolchain,
command, exit status and result bundle. Simulator behavior does not prove
physical-device signing or adoption by unrelated applications.

Before distributing an exported application:

```sh
python3 scripts/verify-public-target.py --app path/to/Payload/iTorahSettings.app
```

This verifies codesign, embedded profile permissions, the expanded runtime
Keychain group, App Group, absence of debugging entitlements, linked frameworks
and known private runtime/resource strings. Inspect the actual compile-source
list and linked artifacts as part of the release receipt. Static signatures
catch known regressions; they do not constitute App Review approval.

## Sharing and authentication

Nonsecret preferences use `group.com.itorah.shared`; secrets use the existing
separate Keychain group `$(AppIdentifierPrefix)com.itorah.shared.credentials`.
The runtime resolves the expanded value from Info.plist. Registered App Groups
can themselves act as Keychain groups; the existing separate identity is
retained here for continuity.

Stored items use `AfterFirstUnlockThisDeviceOnly`: background consumers can
access them after the first unlock following restart. This prevents migration
to another device, not every possible backup of an item. Settings independently
requires device-owner authentication for reveal, create, replace, delete,
default-account changes and endpoint approval. Every application entitled to
the same Keychain group belongs to the same trust boundary; UI authentication
and app metadata cannot restrict another member at the OS level.

No credential export, clipboard copy, cloud synchronization or copying of
existing Apple/Google/Anytype login state is implemented. OAuth records retain
client, scope and expiry context, and require provider-specific authorization
and refresh. A token is not automatically valid for every application.

## Endpoint safety

The approved HTTPS endpoint is stored inside the secure record. Endpoint changes
require explicit approval. Shared preference changes cannot redirect a credential
to another host. Explicit read-only connection validation uses no cookies/cache,
rejects redirects, puts Gemini credentials in headers and never displays response
bodies or network URLs in errors. Unsupported checks report that fact.

## External acceptance

The TestFlight verifier succeeds only on `VALID`, never `PROCESSING`. Processing,
beta review and App Store review are distinct. Physical authentication, locked
device/restart behavior and signed cross-app acceptance need separate evidence.

The audited upstream repository did not provide a root license grant. Component
provenance is retained in `ui-parity.md` and its hash file; inherited-source
distribution rights remain an owner acceptance item. Public resources use new
iTorah book/key artwork, SF Symbols and local English/Hebrew strings, not
extracted Apple Settings artwork or localization bundles.

## Primary references

- [Apple: Keychain sharing](https://developer.apple.com/documentation/security/sharing-access-to-keychain-items-among-a-collection-of-apps)
- [Apple: Keychain accessibility](https://developer.apple.com/documentation/security/restricting-keychain-item-accessibility)
- [Apple: App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)
- [Google: Models endpoint](https://aistudio.google.com/api-reference/models)
- [Anthropic: API overview](https://platform.claude.com/docs/en/api/overview)
