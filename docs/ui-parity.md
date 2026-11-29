# Native Settings UI: source provenance and visual acceptance

## Baselines

The original design reference is `zhrispineda/Settings-iOS` commit
`053339b604d3c9581591ce22d6da1ff2e7d21224`. The existing iTorah fork before this
change is `cb043c5b6e776c794b4b388d204049a64039c565`. Exact SHA-256 hashes of the
original template files are recorded in `ui-original-source-hashes.json`.

The public app uses copies of those native component implementations with the
changes listed below. It does not use the custom gradient app cards or a second
Form-based visual system. Native SwiftUI navigation, grouped Lists, label rows,
section headers, footers and controls remain responsible for rendering.

## Component mapping

| Original source | Public source | Retained behavior and necessary differences |
| --- | --- | --- |
| `Preferences/Templates/CustomList.swift` | `PublicSettings/Components/SettingsComponents.swift` / `CustomList` | Native List, inline title, original −17.5 pt top adjustment and −4 pt iPad horizontal adjustment. Replaced private device capability convenience with public `UIDevice.current.userInterfaceIdiom`. Destination ownership belongs to each link instead of a global route registry. |
| `Preferences/Templates/SLink.swift` | `SLink` in the same public file | The same NavigationLink → Label → LabeledContent structure, subtitle and trailing status, badge and native disclosure. Uses a destination closure instead of registering a retained closure under a string; stable accessibility IDs are added by callers. Translates app-owned localization keys. |
| `Preferences/Templates/SLabel.swift` | `SLabel` | Original Label/LabeledContent/badge layout. Removed the special Apple follow-up string lookup. |
| `Preferences/Templates/IconView.swift` | `IconView` | Private bundle/UTI icon extraction removed. Uses public SF Symbols with the fork's existing 29 × 29 pt, 16 pt medium glyph, 6.5 pt continuous corner geometry. Apple-owned icons are not copied into the release. |
| `Preferences/Templates/IconToggle.swift` | `IconToggle` | Original native Toggle/Label content. Product settings never impersonate or simulate system switches. |
| `Preferences/Templates/Placard.swift` | `Placard` | Original 10 pt stack spacing, scaled icon, title and detail typography, padding and scrolling title behavior. Removed the unused beta badge branch. |
| `Preferences/Views/Layout/SettingsGroup.swift` | `SettingsGroup` | Native sidebar/compact NavigationLink rows; preserves the compact −5 pt row adjustment at standard text sizes. Accessibility text sizes use natural row expansion. Product routes replace simulated device capabilities and switches. |
| `Preferences/Views/Layout/AppleAccountSection.swift` | `AccountSectionLabel` | Same 60 × 60 pt image allocation, HStack and title3/footnote text. Public person symbol and accurate shared-service-account copy replace Apple's account icon and simulated sign-in. |
| Original `AppsView` | `PublicSettings/Views/AppAndGeneralViews.swift` / `AppsView` | Restores alphabetic sections and native section index, search and native rows. Lists real known iTorah products, and displays observed connection status instead of an unconditional green “synced” label. |

The result intentionally preserves component layout while using iTorah content.
It is not a pixel-identical copy of every screen in Apple's Settings app: branded
artwork, product entries, actual account state, accessibility text and permitted
functionality differ. Those differences must not be described as an exact match.

## Independent rendering fixture

`PublicSettings/Testing/OriginalComponentReference.swift` is compiled only with
`DEBUG`. `OriginalComponentReferenceView` contains separately copied pinned
upstream rendering bodies. It does not call production components. The sole icon
replacement is the public symbol tile needed to avoid private icon extraction;
`SLabel`'s unused private follow-up localization is also removed.

`CurrentComponentReferenceView` renders the same deterministic content using the
production components. Root's app entry maps `--ui-parity-reference` and
`--ui-parity-current` to these views. The fixture contains a placard, links,
trailing status, a toggle and a plain row. Tap `parity.link` and verify
`parity.destination` in both fixtures to check that the navigation change retains
the expected push behavior.

Use the same simulator, orientation, locale, color scheme, Dynamic Type size and
status-bar override for each capture. Run English and Hebrew at a minimum, with
iPhone and iPad; include dark appearance and an accessibility text-size sample.
Mask only nondeterministic system status-bar pixels when computing differences.
Inspect the actual captures as well as any pixel metric. A reference fixture
comparison checks component geometry, not the full app's behavior.

## Product acceptance

Capture the main sidebar and compact list plus Apps, AI Providers, a provider,
General, Privacy & Security and the credential editor. Verify:

- Native split navigation on iPad, compact pushes on iPhone and correct back
  navigation; no discarded selection on a refresh.
- Search finds translated settings, provider names and app names; Apps keeps its
  alphabetic section index.
- English/Hebrew layout, mirrored leading/trailing alignment, large text wrapping,
  accessible controls, normal and dark appearance.
- An unregistered consumer displays an unverified state. Only real receipts show
  last-seen data. Access-group configuration is not treated as proof of a working
  cross-app Keychain read.
- A new or changed endpoint is shown for explicit approval before a credential is
  saved. Keys are never put into an endpoint or a user-visible error.
- Reveal, change, delete, select-default and connection-test actions pass through
  the model's device authentication. Failure and cancellation keep the account
  unchanged. Delete wording distinguishes local shared deletion from provider
  revocation.
- Revealed keys disappear when inactive, after 30 seconds and on leaving the
  screen. Unsaved key input clears when inactive or dismissed. A backgrounded
  operation cannot reveal a key after returning.
- There is no simulated Apple Account login, no credential entry for an Apple
  Account password and no system-settings control that only changes local state.

## Evidence status

This document describes source decisions and required acceptance. It does not
assert that simulator captures, native compilation, biometric authentication,
physical-device sharing or TestFlight processing have passed. Those results are
recorded by the designated integration/release owner against the final source SHA.
