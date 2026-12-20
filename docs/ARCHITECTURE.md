# Student Planner: Kotlin rewrite, architecture

Status: **draft for review** (Phase 1). Companion: [`DESIGN.md`](DESIGN.md), whose §1 is the audit of the current app.

## 1. Stack

| Concern | Choice | Why |
|---|---|---|
| Language | Kotlin 2.x (K2 compiler), JVM 17 | JDK 17 is already installed on the dev machine |
| UI | Jetpack Compose (BOM), Material 3 | As requested |
| Architecture | MVVM, unidirectional data flow: `StateFlow<UiState>` out, intent functions in | As requested |
| Async | Coroutines and Flow | |
| DI | Hilt (KSP) | |
| Persistence | Room (KSP) for domain data; Preferences DataStore for settings; app-private files for images | |
| Navigation | Navigation Compose 2.8+ with **type-safe `@Serializable` routes**; one nested graph per tab | As requested |
| Blur | `dev.chrisbanes.haze` | RenderEffect blur on API 31+ with a built-in fallback below |
| Rich text | `com.mohamedrejeb.richeditor:richeditor-compose` | Native Compose editor with HTML import/export. **Keeps the existing HTML note bodies with no conversion** |
| Charts | Vico (`compose-m3`) | Maintained, themeable, accessible |
| Images | Coil 3 | Image loading; downscaling through `ImageDecoder` and `Bitmap.compress` in a repository |
| Serialization | kotlinx.serialization | Routes, backup format, legacy JSON parsing |
| Date and time | `java.time` (API 26+ native) | Fixes the UTC/local bugs |
| Licences screen | AboutLibraries | |
| Tests | JUnit 4, kotlinx-coroutines-test, Turbine, Truth, MockK (sparingly), Robolectric, Compose UI test, Roborazzi (screenshots), Room `MigrationTestHelper` | |
| Static checks | Android Lint, ktlint (via Spotless), detekt | |

**SDK levels:** minSdk 26 · targetSdk 36 · compileSdk 36. API 26 covers more than 97% of active devices and gives native `java.time` and adaptive icons. Exact library versions are pinned in `gradle/libs.versions.toml` at the latest stable release when the first commit is made.

## 2. Repository layout

The RN code stays in place until the merge. The Kotlin project lives in a new top-level folder, so the two never collide (the RN `app/` folder would clash with Gradle's `:app` at the root).

```
/                          ← existing Expo app (untouched until the cleanup commit)
android-app/               ← new Gradle root
  settings.gradle.kts
  gradle/libs.versions.toml
  build-logic/convention/  ← convention plugins (android-library, compose, hilt, feature, room, test)
  app/                     ← :app (Application, MainActivity, NavHost, glass shell)
  core/
    model/                 ← :core:model        pure Kotlin data classes and enums
    common/                ← :core:common       dispatchers, Clock/ZoneId providers, Result helpers
    database/              ← :core:database     Room DB, entities, DAOs, migrations, schemas/
    datastore/             ← :core:datastore    user preferences (theme, legacy-import flag)
    data/                  ← :core:data         repositories (interfaces + impls), image store, backup
    legacy/                ← :core:legacy       one-shot importer from the RN AsyncStorage database
    designsystem/          ← :core:designsystem tokens, theme, glass nav, shared components
    ui/                    ← :core:ui           formatters (₹, dates), shared composables needing models
    testing/               ← :core:testing      fakes, test dispatcher rule, fixtures
  feature/
    home/  planner/  notes/  expenses/  insights/  settings/
.github/workflows/android.yml
docs/
```

**Merge cleanup (last commit before the PR is merged, after your approval):** remove the RN sources (`app/`, `src/`, `assets/` once the icons are ported, `package*.json`, `babel.config.js`, `index.js`, `tsconfig.json`, `app.json`, `eas.json`) and update the README. Whether `android-app/` is then hoisted to the repo root is open question Q6.

### Module dependency rules
```mermaid
flowchart LR
  app --> feature_home & feature_planner & feature_notes & feature_expenses & feature_insights & feature_settings
  app --> core_legacy
  feature_home & feature_planner & feature_notes & feature_expenses & feature_insights & feature_settings --> core_data & core_designsystem & core_ui
  core_data --> core_database & core_datastore & core_model & core_common
  core_legacy --> core_data
  core_ui --> core_designsystem & core_model
```
- Features never depend on other features. Cross-feature navigation goes through route objects declared in each feature's `navigation` package and wired together in `:app`.
- Only `:core:data` touches Room and DataStore. ViewModels see repository interfaces only.

## 3. Layers and patterns

```
Composable screen ──intents──▶ ViewModel ──▶ Repository (interface, :core:data)
      ▲                           │                 ├─▶ DAO (Room)    – Flow<List<Entity>>
      └──── StateFlow<UiState> ◀──┘                 ├─▶ DataStore     – Flow<UserPrefs>
                                                    └─▶ ImageStore    – files in filesDir/attachments
```

- **UiState:** an immutable data class per screen, exposed with `stateIn(viewModelScope, WhileSubscribed(5_000), initial)`. Screens are split into a stateful `XxxRoute(viewModel)` and a stateless `XxxScreen(state, onIntent…)`, so previews and screenshot tests need no ViewModel.
- **One-off effects** (navigate after save, show undo): modelled as state (`pendingUndo: UndoInfo?`, `saved: Boolean`) and consumed by the screen. No `Channel`s.
- **Editors** keep form state in the ViewModel (`SavedStateHandle` for process death). `isDirty` drives the discard dialog.
- **Undo:** `delete()` is real and returns the deleted aggregate (including attachments). `restore(aggregate)` reinserts it. The snackbar host lives in the app shell, so undo survives the row leaving the list (fixing bug #7).
- **Time:** a `Clock` and `ZoneId` are injected, so all "today", "overdue" and "this month" logic is testable and computed in **local** time (fixing bugs #9 and #16).
- **Money:** amounts are stored as `Long` paise (minor units); formatting uses `NumberFormat` for `en-IN`, INR (fixing bug #10). Legacy integer rupees are multiplied by 100.

## 4. Data model (Room, `PlannerDatabase` v1, `exportSchema = true`)

```kotlin
@Entity(tableName = "tasks", indices = [Index("dueDate"), Index("status")])
data class TaskEntity(
  @PrimaryKey val id: String,              // keeps legacy UUIDs
  val title: String,
  val description: String?,
  val dueDate: LocalDate?,                  // TypeConverter → epochDay Long. Date-only: fixes "overdue by time"
  val remindAt: Instant?,                   // kept for parity and future reminders; no UI yet
  val course: String?,
  val priority: Priority,                   // LOW, MEDIUM, HIGH (stored as TEXT)
  val status: TaskStatus,                   // TODO, IN_PROGRESS, DONE
  val createdAt: Instant,
  val updatedAt: Instant,
  val completedAt: Instant?,                // new: powers "Done this week"
)

@Entity(tableName = "expenses", indices = [Index("spentOn"), Index("category")])
data class ExpenseEntity(
  @PrimaryKey val id: String,
  val amountMinor: Long,                    // paise
  val category: String,                     // free TEXT: imports may contain unknown values; UI maps them to "Other"
  val note: String?,
  val spentOn: LocalDate,                   // local calendar day
  val spentAt: Instant?,                    // original timestamp, when known
  val archived: Boolean = false,
  val createdAt: Instant,
  val updatedAt: Instant,
)

@Entity(tableName = "notes", indices = [Index("updatedAt"), Index("pinned")])
data class NoteEntity(
  @PrimaryKey val id: String,
  val title: String,
  val bodyHtml: String,
  val pinned: Boolean = false,
  val createdAt: Instant,
  val updatedAt: Instant,
)

@Entity(tableName = "note_attachments",
  foreignKeys = [ForeignKey(NoteEntity::class, ["id"], ["noteId"], onDelete = CASCADE)],
  indices = [Index("noteId")])
data class NoteAttachmentEntity(
  @PrimaryKey val id: String,
  val noteId: String,
  val relativePath: String,                 // "attachments/<id>.jpg" under filesDir: no absolute file:// URIs
  val mimeType: String,
  val createdAt: Instant,
)

@Entity(tableName = "note_tags", primaryKeys = ["noteId", "tag"],
  foreignKeys = [ForeignKey(NoteEntity::class, ["id"], ["noteId"], onDelete = CASCADE)])
data class NoteTagEntity(val noteId: String, val tag: String)
```

- **Search:** an FTS4 table `notes_fts` (title and plain-text body), kept in sync by the DAO on writes. This is optional, pending Q4 in DESIGN.
- **File hygiene:** `ImageStore` deletes files when an attachment row is deleted (after the undo window expires). A startup `OrphanSweep` removes files that no row references (fixing bug #11).
- **Inline images:** the editor writes `<img src="attachment://<id>">`. The renderer resolves that to the file path. Absolute paths never appear in note bodies.
- **Migrations:** each schema bump adds a `Migration` and a `MigrationTestHelper` test. `fallbackToDestructiveMigration` is never used.

**DataStore `UserPrefs`:** `themeMode: SYSTEM|LIGHT|DARK` · `legacyImport: NOT_STARTED|DONE|FAILED(reason)` · `lastBackupAt`.

## 5. Navigation implementation

```kotlin
@Serializable object HomeGraph;     @Serializable object Home
@Serializable object PlannerGraph;  @Serializable object Planner
@Serializable data class TaskEditor(val taskId: String? = null)
@Serializable object NotesGraph;    @Serializable object Notes
@Serializable data class NoteDetail(val noteId: String)
@Serializable data class NoteEditor(val noteId: String? = null)
@Serializable data class ImageViewer(val noteId: String, val attachmentId: String)
@Serializable object MoneyGraph;    @Serializable object Money
@Serializable data class ExpenseEditor(val expenseId: String? = null)
@Serializable object Insights
@Serializable object Settings;  @Serializable object Help;  @Serializable object About
```

- `MainActivity` sets up edge-to-edge and `enableOnBackInvokedCallback` (predictive back), and hosts `PlannerApp()`.
- `PlannerApp` is a `Box`. It holds a `NavHost` (marked as the `hazeSource`), the `GlassNavBar` and `GlassActionButton` overlay (the `hazeEffect` consumers) and the app-level `SnackbarHost`.
- Top-level navigation uses `navigate(graph) { popUpTo(start) { saveState = true }; launchSingleTop = true; restoreState = true }`.
- The bar's visibility is derived from `currentBackStackEntry.destination.hierarchy`: it shows when the destination *is* a tab root.
- Each feature module exposes `fun NavGraphBuilder.plannerGraph(navController, …)` and `fun NavController.navigateToTaskEditor(id)`. Only `:app` composes the graphs.
- Deep links are declared on `TaskEditor`, `NoteDetail` and `ExpenseEditor` via `navDeepLink<T>(basePath)`.
- Navigation tests (Robolectric, `TestNavHostController`) cover: tab state restoration, back from a tab root goes Home, editor save pops exactly one entry, and deleting from detail pops to the list.

## 6. Migrating users' existing data (critical)

The goal is for people updating from the Expo build to keep their tasks, notes, images and expenses.

**Preconditions (needs you, see Q7):**
1. Same `applicationId`: `com.studentproductivity.app` (from `app.json`).
2. **Same signing key.** EAS manages it; it can be downloaded with `eas credentials` → Android → Download keystore. Without it, Android refuses the update and users must uninstall, which wipes the data. The keystore is **never committed**; signing config reads it from `~/.gradle/gradle.properties` or CI secrets.
3. `versionCode` greater than the last EAS build (EAS uses `appVersionSource: remote` with `autoIncrement`, so the number is on expo.dev).

**Importer (`:core:legacy`, runs once at startup before the first frame shows data, behind a splash state):**
1. Open `getDatabasePath("RKStorage")` read-only, if it exists. This is AsyncStorage's SQLite DB, table `catalystLocalStorage(key TEXT, value TEXT)`.
2. Read these keys: `expenses-storage-v1`, `expenses-storage`, `task-store-v1`, `notes`, `student_theme_v1` and `app-settings-theme-v2`.
3. Parse leniently with kotlinx.serialization (`ignoreUnknownKeys`, `isLenient`). Accept both `{state:{…},version}` and bare-array shapes (as the RN `safeArray` did). Any single malformed record is skipped and counted, never fatal.
4. Map the data:
   - Expense ISO `date` → `spentAt` (Instant) and `spentOn` (the date in the device's zone). `amount` × 100 becomes `amountMinor`.
   - The two expense keys are **merged and de-duplicated by id**, with the newer `updatedAt` winning.
   - Task `dueDate` → a local `LocalDate`. Status and priority strings map to enums, defaulting to TODO and MEDIUM.
   - Notes: remove the legacy placeholder paragraph `[Image attached - will display in note view]`. Replace `<img src="file:///…/files/notes/X.jpg">` with `attachment://<id>`.
   - Attachments: **move** `files/notes/*` → `files/attachments/` (same volume, so the rename is atomic) and store relative paths. Attachments whose files are missing are dropped and logged.
   - The theme `dark` flag → `themeMode`.
5. Write everything in **one Room transaction**, then set `legacyImport = DONE`.
6. **RKStorage is left untouched** for this release (as a rollback safety net). It's deleted in a later release.
7. Tests: JSON fixtures for every shape seen in the RN code (both persist wrappers, bare arrays, missing fields, garbage), a Robolectric test that builds a real `RKStorage` SQLite file and runs the importer end to end, and an idempotency test (running it twice gives the same result).

## 7. Backup and restore (replaces the expense-only JSON export)
- `BackupV1` JSON contains `{version, exportedAt, tasks[], expenses[], notes[] (with attachment ids)}`. It's written as a `.zip` that also holds `attachments/*` and the JSON, through SAF `CreateDocument`. Restore uses `OpenDocument`.
- The **legacy expense JSON array** (the old Export output) is still accepted, from a file or pasted text, with explicit Append / Replace / Cancel buttons (fixing bug #13).
- The backup is plain, user-controlled data. The app makes no network calls and requests no `INTERNET` permission.

## 8. Theming and reduced motion
- `PlannerTheme(themeMode)` resolves light or dark from DataStore and the system. It provides the M3 `ColorScheme` plus `LocalPlannerColors` (tiles, hero, positive, glass tints), `PlannerTypography`, shapes and `LocalReducedMotion`.
- `LocalReducedMotion` is true when `Settings.Global.ANIMATOR_DURATION_SCALE == 0f` or `AccessibilityManager` reports "remove animations" (API 33+). The composition local is observed through a `ContentObserver`. Design-system animation helpers (`plannerSpring()`, `plannerTween()`) read it, so screens can't forget to.
- `GlassSurface` checks `Build.VERSION.SDK_INT >= 31` to choose a Haze blur or the solid translucent fallback (DESIGN §4). Both paths get screenshot tests.

## 9. Testing strategy

| Layer | What | Tooling |
|---|---|---|
| Pure logic | Date bucketing (Today, This week…), overdue rules, month ranges across zones (IST, UTC, America/Los_Angeles), money formatting, category aggregation, contrast-ratio check of design tokens | JUnit, Truth |
| ViewModels | Every screen's state transitions: filters, save/validation, undo, dirty-tracking | Fakes from `:core:testing`, `runTest`, Turbine |
| Repositories and DAOs | CRUD, cascade deletes, queries, Flow emissions, FTS | Room in-memory + Robolectric |
| Migrations | Each Room version; the legacy importer end to end with fixtures | `MigrationTestHelper`, Robolectric |
| UI | Glass nav (selection, semantics, hide on pushed screens), editors (validation, discard dialog), swipe and undo, TalkBack semantics | Compose UI test on Robolectric |
| Visual | Key screens and components in light, dark, 200% font scale and the API 30 fallback | Roborazzi screenshot tests (recorded baselines committed) |
| Device smoke | Launch, add/edit/delete in each feature, back behaviour | One instrumented test suite, run locally on an emulator before merge (not in CI) |

Targets: logic and ViewModels **≥ 80% line coverage** (Kover); every bug in DESIGN §1.5 gets a regression test where it applies.

## 10. CI (`.github/workflows/android.yml`)
On push and PR, scoped to `android-app/**`: set up JDK 17 and the Gradle cache, then run `spotlessCheck detekt lintDebug testDebugUnitTest verifyRoborazziDebug assembleDebug`. Release signing is **not** in CI (no secrets in the repo); release builds are made locally with the keystore.

## 11. Phase 2 plan: small commits, pushed often

| # | Commit(s) | Done when |
|---|---|---|
| 1 | Gradle skeleton, version catalog, convention plugins, empty modules, CI | `./gradlew build` is green in CI |
| 2 | `:core:designsystem`: tokens, fonts, theme, components, glass nav (+ screenshot tests) | Showcase preview renders in light and dark, on API 31+ and fallback |
| 3 | `:core:model`, `:core:database`, `:core:datastore`, `:core:data` (+ DAO and repo tests) | Tests green |
| 4 | App shell: NavHost, tabs, glass bar, contextual + button, snackbar host, placeholder screens (+ nav tests) | Back stack behaves as in DESIGN §5 |
| 5 | Planner feature (list, filters, swipe, undo, editor) | Parity rows for Planner ticked |
| 6 | Expenses feature (list, archive, undo, editor) | Parity rows ticked |
| 7 | Notes feature (grid, detail, rich editor, images, viewer) | Parity rows ticked |
| 8 | Insights | Parity rows ticked, and the timezone tests pass |
| 9 | Home / Today | |
| 10 | Settings, Help, About, backup/restore, legacy JSON import | |
| 11 | Legacy AsyncStorage importer (+ fixtures and an end-to-end test) | Upgrade tested on an emulator: install the Expo APK, add data, install the Kotlin APK signed with the same key, data present |
| 12 | Accessibility and motion pass; README; RN code removal (after your OK) | DESIGN §8 checklist ticked |
| 13 | PR `feature/kotlin-rewrite` → `main` | CI green; you approve; normal merge commit (no squash or rebase of history) |

Rules: no force pushes, no history rewrites, no secrets (`local.properties`, keystores and `google-services` are gitignored), and the RN code stays until step 12.

## 12. Risks and open questions
- **Q6.** Hoist `android-app/` to the repo root at merge, or keep it in its subfolder?
- **Q7. Signing key:** can you get the EAS keystore (`eas credentials`)? If not, existing installs can't be upgraded in place. Users would need to back up from the old app (Export JSON) and import it into the new one, which covers expenses only, unless we first ship one more Expo build with a full export.
- **Rich-text library maturity:** `richeditor-compose` covers every format the current toolbar offers, but its inline-image support is newer. Fallback: images show in the attachment strip in the editor and inline only in the detail view (as today, but without the placeholder text).
- **Haze on low-end API 31–32 devices** can cost frames. Mitigation: blur only the bar's region (which Haze already does), and drop to the fallback if the device is in battery-saver mode.
- **Untracked work on `features/headers`** (`FilledInput.tsx`, `ProgressRing.tsx` and the duplicate `.ts` stores) is left untouched and uncommitted. The duplicate expense store uses a different key (`expenses-storage`), which is why the importer merges both.
