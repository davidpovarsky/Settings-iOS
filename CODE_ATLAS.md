# Settings · הגדרות Apple

<!-- code-atlas-live-sync-20261221 -->
## קטלוג חי לענף הנוכחי (`feature/settings-push-smcp-engine-20261216`)

- **מאגר:** `davidpovarsky/Settings-iOS` · **ענף:** `feature/settings-push-smcp-engine-20261216` · **בסיס מסונכרן:** `6ec9c1adf6cf` · **תאריך סנכרון:** `2026-12-21`
- **סה״כ נתיבים במעקב (אחרי ניקיון):** `331` · **תיקיות קוד:** `69`
- **קבצי הקטלוג החי:** [תיקיות מימוש](.github/code-atlas/current/MODULES.md) · [עץ מלא](.github/code-atlas/current/TREE.txt) · [מפתח נתיבים](.github/code-atlas/current/paths.tsv) · [הצהרות קוד](.github/code-atlas/current/symbols.tsv)
- **כללי נקיות וראיות:** [`EVIDENCE_ARCHIVE.md`](EVIDENCE_ARCHIVE.md) · [`.github/workflows/evidence-hygiene-guard.yml`](.github/workflows/evidence-hygiene-guard.yml)

### עץ ברמה העליונה (feature/settings-push-smcp-engine-20261216)

```text
  .github/  (3)
  .gitignore
  AGENTS.md
  Assets/  (4)
  CLAUDE.md
  CODE_ATLAS.md
  EVIDENCE_ARCHIVE.md
  Examples/  (2)
  Integrations/  (5)
  PROJECT_BOARD.md
  Package.swift
  Preferences/  (218)
  Preferences.xcodeproj/  (4)
  PublicSettings/  (31)
  PublicSettingsTests/  (2)
  PublicSettingsUITests/  (1)
  README.md
  SettingsTests/  (2)
  SettingsTests.xctestplan
  SettingsTopLevelPanesRenderTests/  (2)
  SharedSettingsKit/  (26)
  docs/  (5)
  iTorahSettings.xcodeproj/  (4)
  iTorahSettingsNotificationService/  (3)
  iTorahSettingsWidgets/  (3)
  project.yml
  scripts/  (4)
  utilities/  (2)
```

### התפלגות נתיבים (feature/settings-push-smcp-engine-20261216)

| סוג משוער | כמות | דוגמאות |
|---|---:|---|
| מסכים וממשק | 173 | `Preferences/Components/MGHelper.swift` · `Preferences/Components/Preferences-Bridging-Header.h` |
| משאבים ונכסים | 48 | `.gitignore` · `Assets/iOS26Dark.png` |
| מימוש | 31 | `Examples/SharingPeer/SharingPeerApp.swift` · `Integrations/ITorahSharedAccountAdapter/Sources/ITorahSharedAccountAdapter/ITorahSharedAccountAdapter.swift` |
| בנייה וכלים | 24 | `.github/workflows/evidence-hygiene-guard.yml` · `.github/workflows/live-activity-bridge.yml` |
| שירותים וליבה | 19 | `Preferences/Services/BiometricSecurityService.swift` · `Preferences/Services/ProviderValidationService.swift` |
| בדיקות | 13 | `Integrations/ITorahSharedAccountAdapter/Tests/ITorahSharedAccountAdapterTests/SharedAccountAdapterTests.swift` · `PublicSettingsTests/ProviderValidationTests.swift` |
| תיעוד | 12 | `AGENTS.md` · `CLAUDE.md` |
| מודלים וחוזים | 11 | `Preferences/Models/PrimarySettingsListModel.swift` · `Preferences/Services/WallpaperPrivate/WallpaperPrivateTypes.swift` |
<!-- /code-atlas-live-sync-20261221 -->

[תיקיות מימוש](.github/code-atlas/MODULES.md) · [עץ מלא](.github/code-atlas/TREE.txt) · [מפתח נתיבים](.github/code-atlas/paths.tsv) · [הצהרות נבחרות](.github/code-atlas/symbols.tsv)

**בחירת גרסה** · המדריך להלן מתייחס לענף ברירת המחדל `main`. לפני עריכה השוו את ענף העבודה ואת מזהה הגרסה. המפה מתעדת את מבנה הפרויקט ואינה מעניקה הרשאות כתיבה.

**davidpovarsky/Settings-iOS** · [עץ הגרסה](https://github.com/davidpovarsky/Settings-iOS/tree/cb043c5b6e776c794b4b388d204049a64039c565/) · 253 נתיבים

`main` · `cb043c5b6e776c794b4b388d204049a64039c565`

מקור ההשוואה — [zhrispineda/Settings-iOS](https://github.com/zhrispineda/Settings-iOS/tree/b62ac912f35501d6fbfa7e7bd05014cc0b0cb9c0) · b62ac912f35501d6fbfa7e7bd05014cc0b0cb9c0

## משימה לדוגמה · הוספת שורת הגדרה

| תפקיד | מקום בעץ | דוגמה או הצהרה | השוואת הדוגמה |
|---|---|---|---|
| ערכי הגדרה | [`Preferences/Models`](https://github.com/davidpovarsky/Settings-iOS/tree/cb043c5b6e776c794b4b388d204049a64039c565/Preferences/Models) | [`Preferences/Models/PrimarySettingsListModel.swift`](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/Preferences/Models/PrimarySettingsListModel.swift) [PrimarySettingsListModel](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/Preferences/Models/PrimarySettingsListModel.swift#L177) | נתיב משותף שהשתנה |
| שירותי מצב | [`Preferences/Services`](https://github.com/davidpovarsky/Settings-iOS/tree/cb043c5b6e776c794b4b388d204049a64039c565/Preferences/Services) | [`Preferences/Services/BiometricSecurityService.swift`](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/Preferences/Services/BiometricSecurityService.swift) [BiometricSecurityService](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/Preferences/Services/BiometricSecurityService.swift#L7) | ללא התאמה במקור |
| רכיבי שורה | [`Preferences/Components`](https://github.com/davidpovarsky/Settings-iOS/tree/cb043c5b6e776c794b4b388d204049a64039c565/Preferences/Components) | [`Preferences/Components/MGHelper.swift`](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/Preferences/Components/MGHelper.swift) [MGHelper](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/Preferences/Components/MGHelper.swift#L9) | זהה למקור |
| מסך ראשי | [`Preferences/Views/Main`](https://github.com/davidpovarsky/Settings-iOS/tree/cb043c5b6e776c794b4b388d204049a64039c565/Preferences/Views/Main) | [`Preferences/Views/Main/SiriView.swift`](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/Preferences/Views/Main/SiriView.swift) [SiriView](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/Preferences/Views/Main/SiriView.swift#L10) | נתיב משותף שהשתנה |
| בדיקות | [`SettingsTests`](https://github.com/davidpovarsky/Settings-iOS/tree/cb043c5b6e776c794b4b388d204049a64039c565/SettingsTests) | [`SettingsTests/SettingsTests.swift`](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/SettingsTests/SettingsTests.swift) [SettingsTests](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/SettingsTests/SettingsTests.swift#L9) | זהה למקור |

שמרו ברירת מחדל בהיעדר ערך. בדקו חזרה למסך, גודל טקסט מוגדל וכיוון עברית.

## איפה משלבים שינוי

| תפקיד | מקום בעץ | דוגמה או הצהרה | השוואת הדוגמה |
|---|---|---|---|
| מבנה עליון | [`Preferences/ContentView.swift`](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/Preferences/ContentView.swift) | ↩ [ContentView](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/Preferences/ContentView.swift#L10) | נתיב משותף שהשתנה |
| תבניות | [`Preferences/Templates`](https://github.com/davidpovarsky/Settings-iOS/tree/cb043c5b6e776c794b4b388d204049a64039c565/Preferences/Templates) | [`Preferences/Templates/IconView.swift`](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/Preferences/Templates/IconView.swift) [IconView](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/Preferences/Templates/IconView.swift#L17) | נתיב משותף שהשתנה |
| רכיבים משותפים | [`SharedSettingsKit/Sources/SharedSettingsKit`](https://github.com/davidpovarsky/Settings-iOS/tree/cb043c5b6e776c794b4b388d204049a64039c565/SharedSettingsKit/Sources/SharedSettingsKit) | [`SharedSettingsKit/Sources/SharedSettingsKit/SharedSettingsKit.swift`](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/SharedSettingsKit/Sources/SharedSettingsKit/SharedSettingsKit.swift)  | ללא התאמה במקור |
| בדיקות תצוגה | [`SettingsTopLevelPanesRenderTests`](https://github.com/davidpovarsky/Settings-iOS/tree/cb043c5b6e776c794b4b388d204049a64039c565/SettingsTopLevelPanesRenderTests) | [`SettingsTopLevelPanesRenderTests/SettingsTestsLaunchTests.swift`](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/SettingsTopLevelPanesRenderTests/SettingsTestsLaunchTests.swift) [SettingsTopLevelPanesRenderLaunchTests](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/SettingsTopLevelPanesRenderTests/SettingsTestsLaunchTests.swift#L9) | זהה למקור |

הטבלה מתארת סדר בדיקה מומלץ. הדוגמאות בתיקיות הן נקודות עיון. התאימו את השינוי למחלקה או לממשק הקיימים לאחר בדיקת הקריאות והבעלות.

## לפני כתיבה ובדיקות

1. בדקו את הענף ואת השינויים המקומיים. קראו את הוראות המאגר והוראות התיקיות החלות על הקובץ. [`AGENTS.md`](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/AGENTS.md)
2. השוו את שורות היעד למקור ולהיסטוריה. שמרו את קוד המקור ואת החוזים הקיימים. הרחבה מקומית שייכת לשכבת הפורק. נתיב חדש או שונה אינו הוכחת בעלות.
3. ודאו שהקובץ נכלל ביעד, בחבילה או ברישום הנכון. [`SharedSettingsKit/Package.swift`](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/SharedSettingsKit/Package.swift) · [`Preferences.xcodeproj/project.pbxproj`](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/Preferences.xcodeproj/project.pbxproj)
4. התחילו בבדיקה הקרובה לפעולה, שחזרו את המקרה המקורי והוסיפו מקרה גבול. [`SettingsTests`](https://github.com/davidpovarsky/Settings-iOS/tree/cb043c5b6e776c794b4b388d204049a64039c565/SettingsTests) · [`SettingsTopLevelPanesRenderTests`](https://github.com/davidpovarsky/Settings-iOS/tree/cb043c5b6e776c794b4b388d204049a64039c565/SettingsTopLevelPanesRenderTests) · [`SettingsTests/SettingsTests.swift`](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/SettingsTests/SettingsTests.swift) · [`SettingsTests/WallpaperPrivateTests.swift`](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/SettingsTests/WallpaperPrivateTests.swift) · [`SettingsTopLevelPanesRenderTests/SettingsTestsLaunchTests.swift`](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/SettingsTopLevelPanesRenderTests/SettingsTestsLaunchTests.swift)
5. ודאו שההפרש כולל רק את השינוי שלכם. תעדו גרסה, קבצים ובדיקות בפועל.

```sh
git status --short --branch
git rev-parse HEAD
git log -5 --oneline -- "Preferences/Models"
git diff --check
```

## עץ ברמה העליונה

```text
  .github/  (2)
  AGENTS.md
  Assets/  (4)
  Preferences/  (214)
  Preferences.xcodeproj/  (4)
  SettingsTests/  (2)
  SettingsTopLevelPanesRenderTests/  (2)
  SharedSettingsKit/  (17)
  scripts/  (1)
  utilities/  (2)
```

## אינדקס לפי שמות ונתיבים

| סוג משוער | כמות | דוגמאות |
|---|---:|---|
| בנייה וכלים | 11 | [`Preferences/Info.plist`](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/Preferences/Info.plist) · [`SharedSettingsKit/Package.swift`](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/SharedSettingsKit/Package.swift) |
| רכיבי ממשק | 13 | [`Preferences/Components/MGHelper.swift`](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/Preferences/Components/MGHelper.swift) · [`Preferences/Components/SettingsLogger.swift`](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/Preferences/Components/SettingsLogger.swift) |
| מצב ובקרים | 7 | [`Preferences/Components/UIKit/HLPHelpViewController.swift`](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/Preferences/Components/UIKit/HLPHelpViewController.swift) · [`SharedSettingsKit/Sources/SharedSettingsKit/Storage/SharedCredentialStore.swift`](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/SharedSettingsKit/Sources/SharedSettingsKit/Storage/SharedCredentialStore.swift) |
| מסכים ותצוגה | 148 | [`Preferences/ContentView.swift`](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/Preferences/ContentView.swift) · [`Preferences/Templates/IconView.swift`](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/Preferences/Templates/IconView.swift) |
| מימוש נוסף | 10 | [`SharedSettingsKit/Sources/SharedSettingsKit/SharedSettingsKit.swift`](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/SharedSettingsKit/Sources/SharedSettingsKit/SharedSettingsKit.swift) · [`Preferences/PreferencesApp.swift`](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/Preferences/PreferencesApp.swift) |
| מודלים וחוזים | 7 | [`Preferences/Models/PrimarySettingsListModel.swift`](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/Preferences/Models/PrimarySettingsListModel.swift) · [`Preferences/Services/WallpaperPrivate/WallpaperPrivateTypes.swift`](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/Preferences/Services/WallpaperPrivate/WallpaperPrivateTypes.swift) |
| שירותים וגישור | 10 | [`Preferences/Services/BiometricSecurityService.swift`](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/Preferences/Services/BiometricSecurityService.swift) · [`Preferences/Services/ProviderValidationService.swift`](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/Preferences/Services/ProviderValidationService.swift) |
| בדיקות | 6 | [`SettingsTests/SettingsTests.swift`](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/SettingsTests/SettingsTests.swift) · [`SettingsTests/WallpaperPrivateTests.swift`](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/SettingsTests/WallpaperPrivateTests.swift) |
| אחסון ונתונים | 4 | [`SharedSettingsKit/Sources/SharedSettingsKit/Migration/MigrationScaffolding.swift`](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/SharedSettingsKit/Sources/SharedSettingsKit/Migration/MigrationScaffolding.swift) · [`SharedSettingsKit/Sources/SharedSettingsKit/Storage/CredentialStorageBackend.swift`](https://github.com/davidpovarsky/Settings-iOS/blob/cb043c5b6e776c794b4b388d204049a64039c565/SharedSettingsKit/Sources/SharedSettingsKit/Storage/CredentialStorageBackend.swift) |

העץ משקף את גרסת המקור שלפני הוספת המדריך. הסיווג האוטומטי הוא כלי איתור. סימוני ההצהרות נלקחו מסריקה טקסטואלית של קובצי מפתח לפי מזהה Git. היקף הבדיקות במדריך הוא המלצה בלבד.
