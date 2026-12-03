# iTorah Settings design and visual acceptance

## Current public interface

The current product UI uses independently written SwiftUI lists, navigation rows
with an inline symbol and stacked status, compact indigo overview panels, an
iTorah-branded sidebar, and an alphabetical app directory. It keeps stock
navigation, search, section indexing, and Dynamic Type without copying the
original color tiles, offsets, account header, or scrolling title effect.
The public target uses the iTorah icon and local product copy. The credential
model, storage contracts, entitlements, and provider selection are unchanged.

The old pixel comparison tested deliberate fidelity to a third-party reference.
That is no longer the acceptance target. The copied DEBUG fixture and its launch
paths have been removed. Verify the actual product using the checks below
instead. Existing screenshots and tests of the old presentation remain evidence
only for their original SHA.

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

## Historical provenance through build 2001

Build 2001's source was iTorah commit
`784962fdf88eb826d854872fa72998a72f0dda66`. That app adapted UI from
[`zhrispineda/Settings-iOS` at `053339b`](https://github.com/zhrispineda/Settings-iOS/tree/053339b604d3c9581591ce22d6da1ff2e7d21224).
The baseline before the public product changes was iTorah commit
`cb043c5b6e776c794b4b388d204049a64039c565`. The original template hashes are
retained in [ui-original-source-hashes.json](ui-original-source-hashes.json).
The table below documents the old implementation, not the current source.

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
