# Student Planner: Flutter rewrite, architecture

Status: **approved for build** (Phase 2). Retargeted from Kotlin/Compose to Flutter on 2026-12-20 at the owner's request. The screens, tokens and behaviour are in [DESIGN.md](DESIGN.md); the visual design canvas is https://claude.ai/artifact/Kpr4DzbvAN63C2FBc4nzjh.

## 1. Stack

| Concern | Choice | Why |
|---|---|---|
| Framework | Flutter 3.41 (Dart 3.11), Material 3 | Owner's choice; one codebase, Android first, iOS possible later |
| State | Riverpod 3 (`Notifier`/`AsyncNotifier`, `StreamProvider`), no code generation | Testable, overridable in tests, no build_runner step |
| Navigation | go_router 17 with `StatefulShellRoute.indexedStack` | One navigator per tab keeps each tab's stack and scroll; real back stack fixes the old `<Slot/>` bug |
| Database | sqflite (SQLite), hand-written repositories, versioned migrations | `drift_dev` doesn't resolve against this SDK's pinned `meta`; plain SQL keeps it simple and fully testable with `sqflite_common_ffi` |
| Preferences | shared_preferences | Theme mode and the legacy-import flag |
| Rich text | flutter_quill 11 (Delta JSON), `flutter_quill_delta_from_html` for importing old HTML notes | Mature editor with toolbar, lists, links and embeds |
| Charts | fl_chart | Line chart with touch scrubbing |
| Images | image_picker (Android Photo Picker), flutter_image_compress (1200 px, JPEG q70) | Same output as today, no storage permission |
| Files | file_picker (restore / JSON import), share_plus (backup export), archive (zip) | |
| Links | url_launcher (`mailto:`) | Fixes the broken feedback button |
| Formatting | intl (`en_IN`, ₹, local dates) | |
| Tests | flutter_test, sqflite_common_ffi (in-memory DB), widget and golden-free UI tests | Runs on the Windows host and in CI without a device |

Removed from the old app: the drawer, the fake profile, "Sign out", the accent-colour picker and any sign-in/sign-up code. There are no accounts; everything is on the device.

## 2. Repository layout

The Flutter project lives at the repo root. (It was built in `flutter_app/` beside the old Expo code; the Expo sources were removed and the project hoisted in the cleanup commit before the PR.)

```
./
  lib/
    main.dart                  bootstrap: DB open, legacy import, ProviderScope
    app/                       App widget, router, shell (glass nav + quick add)
    core/
      theme/                   tokens, PlannerColors ThemeExtension, text theme, motion
      db/                      AppDatabase (open + migrations)
      model/                   Task, Expense, Note, Attachment, enums
      data/                    TaskRepository, ExpenseRepository, NoteRepository, SettingsRepository
      legacy/                  LegacyImporter (AsyncStorage RKStorage → SQLite)
      backup/                  BackupService (zip export/restore), ExpenseJsonImport
      util/                    money (paise), dates (local day), ids
    ui/                        shared widgets: AppCard, GlassNavBar, GlassActionButton,
                               FilterChipRow, SegmentedControl, SwipeToAction, EmptyState,
                               ProgressRing, StatTile, SectionHeader, AppSnackbar
    features/
      home/  planner/  notes/  money/  insights/  settings/  info/ (help, about)
  test/                        unit, repository, importer, widget and navigation tests
  assets/fonts/                Plus Jakarta Sans (OFL), 400–800
```

Each feature folder holds its screens and their Riverpod providers (the "view model"). Features depend on `core` and `ui`, never on each other; cross-feature navigation goes through route helpers in `app/routes.dart`.

## 3. Layers and data flow

```
Widget  ──watch──▶  Provider (Notifier / StreamProvider)  ──▶  Repository  ──▶  sqflite
   ▲                        │                                      │
   └──────── state ─────────┘            change notifier ◀─────────┘
```

- Repositories expose `Stream<List<T>>` backed by a per-table change notifier: every write bumps the table and re-queries, so all screens update live (as the zustand stores did).
- UI state that isn't persisted (filters, search text, chart range) lives in small `Notifier`s.
- Money is stored as integer **paise** (`amountMinor`), fixing the old `Math.round` rupee rounding.
- Dates: a task's due date and an expense's `spentOn` are stored as local calendar days (`yyyy-MM-dd`), and instants as UTC epoch millis. All month and day bucketing uses the local day, fixing the UTC/IST bug.

## 4. Database schema (version 1)

```sql
CREATE TABLE tasks(
  id TEXT PRIMARY KEY, title TEXT NOT NULL, description TEXT NOT NULL DEFAULT '',
  due_on TEXT, course TEXT NOT NULL DEFAULT '', priority INTEGER NOT NULL, status INTEGER NOT NULL,
  created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, completed_at INTEGER);
CREATE TABLE expenses(
  id TEXT PRIMARY KEY, amount_minor INTEGER NOT NULL, category TEXT NOT NULL,
  note TEXT NOT NULL DEFAULT '', spent_at INTEGER NOT NULL, spent_on TEXT NOT NULL,
  archived INTEGER NOT NULL DEFAULT 0, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL);
CREATE TABLE notes(
  id TEXT PRIMARY KEY, title TEXT NOT NULL, body_delta TEXT NOT NULL, plain_text TEXT NOT NULL,
  tags TEXT NOT NULL DEFAULT '[]', pinned INTEGER NOT NULL DEFAULT 0, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL);
CREATE TABLE note_attachments(
  id TEXT PRIMARY KEY, note_id TEXT NOT NULL REFERENCES notes(id) ON DELETE CASCADE,
  relative_path TEXT NOT NULL, width INTEGER, height INTEGER, created_at INTEGER NOT NULL);
CREATE INDEX idx_tasks_due ON tasks(due_on); CREATE INDEX idx_exp_day ON expenses(spent_on);
```

Enums are stored as stable integers (`Priority.low/medium/high`, `TaskStatus.todo/inProgress/done`); expense categories as stable string keys (`food`, `transport`, `college`, `books`, `snacks`, `other`). Images live in `<app documents>/attachments/` and only relative paths are stored, so backups and restores are portable. Migrations are a list of numbered SQL steps applied in `onUpgrade`, each covered by a test.

## 5. Navigation

go_router routes:

| Path | Screen | Notes |
|---|---|---|
| `/home` | Home | shell branch 0 |
| `/planner`, `/planner/task/new`, `/planner/task/:id` | Planner, task editor | branch 1; editor hides the nav |
| `/notes`, `/notes/:id`, `/notes/new`, `/notes/:id/edit` | Notes, detail, editor | branch 2 |
| `/money`, `/money/expense/new`, `/money/expense/:id` | Money, expense editor | branch 3 |
| `/insights`, `/settings`, `/settings/help`, `/settings/about` | pushed on the root navigator | nav hidden |

- The shell is a `Stack`: the branch navigator fills it, and the `GlassNavBar` and `GlassActionButton` float on top. The bar shows only when the current location is a tab root and the keyboard is closed.
- Switching tabs calls `goBranch(i, initialLocation: i == current)`: re-tapping the active tab pops it to its root.
- Back: a `PopScope` on the shell sends back from a non-Home tab root to Home; from Home it exits. Android predictive back is enabled in the manifest.
- The + button is contextual (DESIGN §4): Home opens the quick-add sheet, the other tabs open their own editor; long-press always opens quick-add.

## 6. Moving existing users' data across

Existing installs keep their data **only if the Flutter build updates the Expo app in place**, which needs:
1. The same applicationId `com.studentproductivity.app` (set in `android/app/build.gradle.kts`).
2. **The same app-signing key** as the Expo/EAS builds. This is the Android release-signing keystore (`eas credentials` → Android → download), not an account login. Without it Android refuses the update, people must uninstall, and their data is lost. If the app was never shipped to real users, this doesn't matter. The keystore is never committed; `key.properties` is gitignored.
3. A `versionCode` higher than the last EAS build.

**LegacyImporter** runs once at startup before the first screen shows data:
1. Opens `<app data>/databases/RKStorage` read-only if it exists (AsyncStorage's SQLite store, table `catalystLocalStorage(key, value)`).
2. Reads `expenses-storage-v1`, `expenses-storage`, `task-store-v1`, `notes`, `student_theme_v1` and `app-settings-theme-v2`.
3. Parses leniently: accepts the zustand `{state:{…}, version}` wrapper and bare arrays; a malformed record is skipped and counted, never fatal.
4. Maps: expense rupees → paise, ISO date → `spent_at` + local `spent_on`; the two expense keys are merged and de-duplicated by id (newer `updatedAt` wins); task strings → enums (defaults TODO/MEDIUM); note HTML → Quill Delta with the `[Image attached …]` placeholder removed, and `files/notes/*.jpg` images moved into `attachments/` and embedded; the theme flag → theme mode.
5. Writes everything in one transaction, then sets `legacyImportDone`. RKStorage is left untouched for this release as a safety net.
6. Tested with fixtures for every shape the RN code could write, plus an end-to-end test that builds a real RKStorage file, and an idempotency test.

## 7. Backup, restore and import

- **Backup:** a zip with `backup.json` (schema version, all rows) and `attachments/*`, shared through the system share sheet.
- **Restore:** pick a zip, validate the schema version, show counts, then replace everything in one transaction.
- **Import expenses JSON** (the old export format): shows counts and offers Append, Replace or Cancel. Cancel really cancels (old bug).
- **Clear** tasks, notes or expenses: a dialog that requires typing the word "delete".

## 8. Theming, motion and accessibility

- `PlannerTheme.light()/dark()` build `ThemeData` from the DESIGN tokens; extra colours (tiles, hero, glass, positive) are a `PlannerColors` `ThemeExtension`.
- Plus Jakarta Sans is bundled (no network font loading). Numbers use tabular figures.
- Theme mode (System/Light/Dark) is stored in preferences and applied live.
- Reduced motion: `MediaQuery.disableAnimationsOf(context)` switches springs and slides to instant or short fades.
- Glass: `BackdropFilter` blur with a translucent fallback when blur is unavailable.
- 48 dp minimum targets, semantic labels on icon buttons, swipe actions duplicated as accessibility actions and as menu items.

## 9. Testing

| Layer | What | How |
|---|---|---|
| Utils | money parsing/formatting, local-day bucketing, month ranges | unit tests |
| Repositories | CRUD, streams emit on change, archive, cascades | `sqflite_common_ffi` in-memory DB |
| Legacy import | every JSON shape, HTML → Delta, merge/dedupe, idempotency | fixtures + temp RKStorage file |
| Backup | export → restore round trip; JSON import append/replace/cancel | unit tests on temp dirs |
| Providers | filters, counts, insights aggregates | `ProviderContainer` with overrides |
| Widgets | each screen renders in light and dark; editor validation; swipe-undo | widget tests with fake repositories |
| Navigation | tab state kept, back from tab root goes Home, editor save pops once | widget tests on the real router |

CI (GitHub Actions): `flutter analyze`, `flutter test`, and `flutter build apk --debug` on every push.

## 10. Build plan (small commits, pushed as I go)

1. Scaffold, dependencies, lints, fonts, theme tokens.
2. Models, database, repositories + tests.
3. Router, shell, glass nav, quick-add sheet + navigation tests.
4. Planner (list, filters, swipe/undo, editor) + tests.
5. Money (list, editor) + tests.
6. Notes (grid, search, detail, rich editor, images) + tests.
7. Home dashboard.
8. Insights.
9. Settings, backup/restore/import, Help, About.
10. Legacy importer + tests.
11. Accessibility and motion pass, CI workflow.
12. Release config (applicationId, signing placeholders, version), remove Expo code, hoist to root, README.
13. PR to `main`; merge once CI is green.
