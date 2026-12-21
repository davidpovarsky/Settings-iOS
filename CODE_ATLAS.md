# Settings-iOS · מפת קוד וקטלוג מאגר

<!-- code-atlas-live-sync-20261221 -->
## קטלוג חי לענף הנוכחי (`restore/itorah-settings-2001-20261203`)

- **מאגר:** `davidpovarsky/Settings-iOS` · **ענף:** `restore/itorah-settings-2001-20261203` · **בסיס מסונכרן:** `784962fdf88e` · **תאריך סנכרון:** `2026-12-21`
- **סה״כ נתיבים במעקב (אחרי ניקיון):** `308` · **תיקיות קוד:** `66`
- **קבצי הקטלוג החי:** [תיקיות מימוש](.github/code-atlas/current/MODULES.md) · [עץ מלא](.github/code-atlas/current/TREE.txt) · [מפתח נתיבים](.github/code-atlas/current/paths.tsv) · [הצהרות קוד](.github/code-atlas/current/symbols.tsv)
- **כללי נקיות וראיות:** [`EVIDENCE_ARCHIVE.md`](EVIDENCE_ARCHIVE.md) · [`.github/workflows/evidence-hygiene-guard.yml`](.github/workflows/evidence-hygiene-guard.yml)

### עץ ברמה העליונה (restore/itorah-settings-2001-20261203)

```text
  .github/  (3)
  .gitignore
  AGENTS.md
  Assets/  (4)
  CLAUDE.md
  EVIDENCE_ARCHIVE.md
  Examples/  (2)
  Integrations/  (5)
  PROJECT_BOARD.md
  Package.swift
  Preferences/  (215)
  Preferences.xcodeproj/  (4)
  PublicSettings/  (21)
  PublicSettingsTests/  (1)
  PublicSettingsUITests/  (1)
  README.md
  SettingsTests/  (2)
  SettingsTests.xctestplan
  SettingsTopLevelPanesRenderTests/  (2)
  SharedSettingsKit/  (25)
  docs/  (4)
  iTorahSettings.xcodeproj/  (4)
  project.yml
  scripts/  (4)
  utilities/  (2)
```

### התפלגות נתיבים (restore/itorah-settings-2001-20261203)

| סוג משוער | כמות | דוגמאות |
|---|---:|---|
| מסכים וממשק | 168 | `Preferences/Components/MGHelper.swift` · `Preferences/Components/Preferences-Bridging-Header.h` |
| משאבים ונכסים | 43 | `.gitignore` · `Assets/iOS26Dark.png` |
| מימוש | 28 | `Examples/SharingPeer/SharingPeerApp.swift` · `Integrations/ITorahSharedAccountAdapter/Sources/ITorahSharedAccountAdapter/ITorahSharedAccountAdapter.swift` |
| בנייה וכלים | 20 | `.github/workflows/evidence-hygiene-guard.yml` · `.github/workflows/live-activity-bridge.yml` |
| שירותים וליבה | 17 | `Preferences/Services/BiometricSecurityService.swift` · `Preferences/Services/ProviderValidationService.swift` |
| בדיקות | 11 | `Integrations/ITorahSharedAccountAdapter/Tests/ITorahSharedAccountAdapterTests/SharedAccountAdapterTests.swift` · `PublicSettingsTests/ProviderValidationTests.swift` |
| מודלים וחוזים | 11 | `Preferences/Models/PrimarySettingsListModel.swift` · `Preferences/Services/WallpaperPrivate/WallpaperPrivateTypes.swift` |
| תיעוד | 10 | `AGENTS.md` · `CLAUDE.md` |
<!-- /code-atlas-live-sync-20261221 -->

## לפני כתיבה ובדיקות

1. בדקו את הענף ואת השינויים המקומיים (`git status --short --branch` ו־`git rev-parse HEAD`).
2. קראו את `AGENTS.md` / `CLAUDE.md` ואת `EVIDENCE_ARCHIVE.md` לפני הוספת קבצים.
3. שמרו על הפרדת Upstream/Downstream; אל תשמרו ראיות, לוגים או `.xcresult` בתוך המאגר (שמרו תחת `/mnt/development/projects/agent-evidence/Settings-iOS/` או `.reports/`).
4. ודאו שכל קובץ קוד חדש רשום ב־`Package.swift` / `.xcodeproj` / מניפסט הבנייה המתאים.
