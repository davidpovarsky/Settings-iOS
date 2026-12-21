# iTorah Account — Brand, Apps, Icons & Copy Catalog

This document maps the **single source of truth** for all app names, descriptions, icons, images, badge colors, provider metadata, and navigation titles in `Settings-iOS` (`iTorahSettings`).

Instead of editing strings, icons, or asset names across multiple SwiftUI screens, edit the two catalog files below once — every screen updates automatically.

---

## 1. Apps, Host Identity & Providers Catalog
**File:** `SharedSettingsKit/Sources/SharedSettingsKit/Catalog/ITorahBrandCatalog.swift`

| Section | Symbol | What It Controls |
|---|---|---|
| Host App | `ITorahBrandCatalog.hostApp` | App display name (`en` / `he`), Settings title, tagline, bundle ID, `AppIcon` asset |
| Family Apps | `ITorahBrandCatalog.allApps` (`hanlinApp`, `pinkhaApp`, `maayanotApp`, `zmanimApp`, `nivKeyboardApp`, `hanlinMiniAppsApp`, `vreaderApp`, `cherriApp`, `oneBusAwayApp`, `purelineApp`, `conduitApp`, `notebookHebrewApp`, `gsdApp`, `lorvexApp`) | Bilingual EN/HE display names, EN/HE descriptions, bundle IDs, real AppIcon assets or flat Apple badges, `expectedProviders`, and `showInAppsDirectory` toggle |
| Service Providers | `ITorahBrandCatalog.providers` | All AI, Search, Developer/Tool, and Account providers: EN/HE names, EN/HE descriptions, light/dark `HanlinAssets` brand logo names, fallback SF Symbol + color, default endpoints, docs URLs, and consuming apps |

### Current Active Apps (`showInAppsDirectory: true`)

| ID | Bundle Identifier | English Name | Hebrew Name | Icon Source |
|---|---|---|---|---|
| `hanlin` | `com.itorah.chavrusachat` | Hanlin AI | Hanlin AI | `HanlinAssets["hanlin"]` |
| `pinkha` | `io.anytype.app.NA6HPWARQ2` | Pinkha Notes | פנקחא | `Assets["AppIconPinkha"]` |
| `maktabah` | `com.davidpovarsky.chavrusatext` | Maayanot | מעיינות | `Assets["AppIconMaktabah"]` |
| `zmanim` | `com.itorah.zmanim` | iTorah Zmanim | זמני היום iTorah | Flat badge `sun.horizon.fill` (orange) |
| `niv` | `com.itorah.niv` | Niv Keyboard | מקלדת ניב | Flat badge `keyboard.fill` (indigo) |
| `hanlinminiapps` | `com.itorah.hanlinminiapps` | Hanlin MiniApps | מיני־אפליקציות Hanlin | Flat badge `square.grid.2x2.fill` (purple) |

> Additional registered ecosystem apps (`vreader`, `cherri`, `onebusaway`, `pureline`, `conduit`, `notebookhebrew`, `gsd`, `lorvex`) are pre-configured in `ITorahBrandCatalog.allApps` with `showInAppsDirectory: false` and can be enabled in one line.

---

## 2. UI Routes, System Icons, Images & Copy Catalog
**File:** `PublicSettings/Catalog/SettingsUICatalog.swift`

| Section | Symbol | What It Controls |
|---|---|---|
| Brand | `SettingsUICatalog.Brand` | Host app name, Settings title, tagline, `AppIcon` asset, fallback provider icon asset |
| Routes | `SettingsUICatalog.routes` | Every sidebar/navigation route's EN/HE title, SF Symbol, and flat Apple badge color |
| Semantic Icons | `SettingsUICatalog.Icons` | Named icon specs (`personalInfo`, `signInSecurity`, `connectedServices`, `yourDevices`, `serviceAccounts`, `authentication`, `sharedStorage`, `connection`, `aiModels`, `searchProviders`, `developerTools`, device icons, etc.) |
| Asset Resolver | `SettingsUICatalog.Assets` | Resolves app icons (`AppBrandIconView`) and provider logos (`ProviderBrandIconView`, `HanlinAIProvidersView`) directly from `ITorahBrandCatalog` |
| Screen Copy | `SettingsUICatalog.Copy` | Reusable EN/HE titles, search prompts, and section labels used across Account Center, General, Apps, and Accounts screens |

---

## How to Change Anything in One Edit

- **Rename an app (Hebrew or English) or change its description:** edit the entry in `ITorahBrandCatalog.swift` (e.g., `maayanotApp`, `pinkhaApp`, `hanlinApp`).
- **Swap an app's icon or image asset:** change `icon: .appAsset("...")`, `.hanlinAsset(light: "...")`, or `.systemBadge(symbol: "...", color: .blue)` on that app's entry in `ITorahBrandCatalog.swift`.
- **Show or hide an app in the Apps list:** toggle `showInAppsDirectory: true / false` on that app's entry in `ITorahBrandCatalog.swift`.
- **Change a sidebar route's title, icon, or badge color:** edit `SettingsUICatalog.routes` in `SettingsUICatalog.swift`.
- **Change any screen row icon or badge color:** edit `SettingsUICatalog.Icons` in `SettingsUICatalog.swift`.
