# Student Planner: Flutter rewrite, design spec

Status: **approved** (Phase 1), retargeted from Kotlin to **Flutter** on 2026-12-20. Sizes below are Flutter logical pixels (written dp) and text sizes are font-scaled (written sp).
Companion: [`ARCHITECTURE.md`](ARCHITECTURE.md).

---

## 1. The app as it is today (audit of the Expo / React Native code)

### 1.1 Purpose
An offline, on-device productivity app for students. It combines a task planner, rich-text
notes with images, and an expense tracker in rupees with spending analytics. There is no
account and no network. Everything is stored in AsyncStorage plus app-private files.

### 1.2 Features (the parity checklist for Phase 2)

| Area | Feature | Source |
|---|---|---|
| Planner | Create a task with title, description, due date (date only) and course/tag | `app/planner/add.tsx` |
| Planner | Edit a task, or delete it with confirmation | `app/planner/edit/[id].tsx` |
| Planner | Filters: All, Upcoming, Overdue, Done | `app/planner/index.tsx` |
| Planner | Tap the checkbox to toggle done | `app/planner/index.tsx` |
| Planner | Swipe to delete (done tasks only), with fade-out and haptic | `app/planner/index.tsx` |
| Planner | Data model has `priority`, `status: in-progress` and `remindAt`, but **no UI sets them** | `src/types/task.ts` |
| Notes | List with title and a plain-text preview; empty state | `app/notes/index.tsx` |
| Notes | Rich-text editor: bold, italic, underline, strike, bullet and numbered lists, link, undo/redo | `src/components/RichTextEditor.tsx` |
| Notes | Attach images from the gallery, downscaled to 1200 px wide at 70% JPEG, copied into `documentDirectory/notes/` | `app/notes/editor.tsx` |
| Notes | Note detail: rendered HTML, image thumbnails, full-screen preview, long-press to remove an attachment | `app/notes/note/[id].tsx` |
| Notes | Edit and delete (with confirmation); swipe to delete in the list | `NoteItem.tsx`, `note/[id].tsx` |
| Notes | Data model has `tags` and `pinned`, but **no UI uses them** | `src/types/note.ts` |
| Expenses | Add: amount (₹, integer), category (Food, Transport, College, Books, Snacks, Other), date, note | `app/expenses/add.tsx` |
| Expenses | Edit an expense (the date is a free-text field) | `app/expenses/edit/[id].tsx` |
| Expenses | List with running total and category filter chips | `app/expenses/index.tsx` |
| Expenses | Swipe left to delete (with undo snackbar); swipe right to archive | `ExpenseItem.tsx` |
| Analytics | Ranges 7 d / 30 d / All; total, average, count, period | `app/analytics/index.tsx` |
| Analytics | Daily line chart; top categories; monthly overview with per-category bars and % | `analytics/index.tsx`, `AnalyticsCard.tsx` |
| Analytics | Month picker and a show-archived toggle (**orphaned screen: nothing links to it**) | `app/expenses/analytics.tsx` |
| Settings | Export expenses as JSON (view and copy); import pasted JSON (append or replace); clear all expenses | `app/settings.tsx` |
| Settings | Dark mode and accent colour switches, both disabled ("coming soon") | `app/settings.tsx` |
| Support | Help & feedback screen with a `mailto:` button; About screen (version, licence) | `app/help`, `app/about` |
| Shell | Home with three feature cards and a bottom bar (Home only); top header on every screen; side drawer | `app/_layout.tsx`, `app/index.tsx` |

### 1.3 Screens and routes today
`/` Home · `/planner` · `/planner/add` · `/planner/edit/[id]` · `/notes` · `/notes/add` (redirect) ·
`/notes/editor?id=` · `/notes/edit/[id]` (redirect) · `/notes/note/[id]` · `/expenses` · `/expenses/add` ·
`/expenses/edit/[id]` · `/expenses/analytics` (orphaned) · `/analytics` · `/settings` · `/help` · `/about`

### 1.4 Data stored today (this must be migrated, see ARCHITECTURE §6)

| Store key (AsyncStorage) | Shape | Notes |
|---|---|---|
| `expenses-storage-v1` | zustand persist `{state:{expenses:Expense[]},version}` | The live key, from the tracked `useExpenseStore.tsx` |
| `expenses-storage` | same | Written by the **untracked** `useExpenseStore.ts`. If that file takes precedence in Metro's resolution, expenses saved before it look lost |
| `task-store-v1` | `{state:{tasks:Task[]}}` | |
| `notes` | Either `Note[]` or `{state:{notes}}` | Two writers (persist middleware and manual `setItem`) overwrite each other's shape |
| `student_theme_v1`, `app-settings-theme-v2`, `app-settings-accent-v1` | theme prefs | Unused in practice |
| files `…/files/notes/*.jpg` | note images | Referenced by absolute `file://` URI |

`Expense{id, amount:int ₹, category, note?, date ISO, createdAt, updatedAt?, archived?}` ·
`Task{id, title, description?, dueDate? ISO, remindAt?, course?, priority low|medium|high, status todo|in-progress|done, createdAt, updatedAt?}` ·
`Note{id, title, body HTML, attachments[{id,uri,mimeType,createdAt}], createdAt, updatedAt, tags?, pinned?}`

### 1.5 What's broken

**Navigation (the main complaint)**
1. The root layout renders `<Slot/>`, with no Stack or Tabs. There is no native back stack, no screen transitions and no consistent Android back behaviour. `router.back()` often has nowhere to go.
2. The bottom bar exists only on Home. Its active state is local `useState`, so it resets to "Expenses" on every visit, and it disappears once you navigate.
3. A global header sits on every screen, on top of each screen's own title (Expenses, Planner, Settings, About and Help all show two headers). About and Help also add a third, hand-made back row.
4. Drawer items "Sign out" (`/settings?panel=logout`) and the avatar (`/settings?panel=profile`) go to panels that don't exist. The profile ("Eternal", `eternal@example.com`) is hard-coded.
5. `/expenses/analytics` is unreachable. `/notes/add` and `/notes/edit/[id]` are redirect-only routes that flash a blank screen.
6. Add and edit flows mix `router.replace('/expenses')`, `router.back()` and `router.push('/planner')`, so the back stack differs from flow to flow. Deleting a task pushes a second Planner on top of the stack.

**Data and logic**
7. Expense **undo doesn't work**. The snackbar is rendered inside the row being deleted, so it unmounts with that row.
8. The **archive swipe does nothing**: `archiveExpense` doesn't exist in the store, and `archived` isn't in the type.
9. Timezone bugs. Keys built with `toISOString()` are UTC, so for an IST user `getRecentMonths()` labels each month as the previous one. Daily chart buckets and month filters put late-evening expenses on the wrong day or month.
10. Amounts are passed through `Math.round`, so ₹45.50 becomes ₹46.
11. Notes: the editor hides inline images with CSS (`img[src^="file://"] {display:none}`) and inserts placeholder text ("[Image attached – will display in note view]"), which is then saved into the note body. If notes rehydrate after mount, the editor opens empty, because `initialContentHTML` is read only once. `title ?? 'Untitled'` never falls back to "Untitled" because the value is `''`, not `null`. Deleting a note leaves its image files on disk: `cleanupOrphanedFiles` is never called.
12. Note detail base64-inlines every image on each render. That's slow and memory-heavy, and it only handles `.jpg` and `.png`.
13. Settings import: the button labelled **"Cancel" actually replaces all data.** Feedback calls `router.push('mailto:…')`, which isn't a route.
14. Two duplicate stores (`*.ts` and `*.tsx`) with different keys, and two theme systems (`src/theme.ts` and `src/theme/ThemeProvider.tsx`). Screens call `useTheme()` from a context that is never provided, so they always get light defaults. Dark mode can't work.
15. Defensive `store: any` code paths (`store.create`, `store.upsert`, `store.setExpenses`) refer to APIs that don't exist.
16. Planner "Overdue" compares the due date's time of day to now, so a task due today turns overdue partway through the day.

**Dated UI**
17. Each screen uses its own palette: the theme is `#3751FF`, but screens hard-code iOS-blue `#007AFF`, red `#FF3B30` and violet gradients. Radii and shadows vary, with system fonts and emoji used as icons (🗑, 🖼️, ✓).
18. Touch targets are 30–36 dp (chips, swipe actions, Planner header button), below the 48 dp minimum.
19. Charts come from `react-native-chart-kit` (unmaintained, no dark mode). Rich text comes from a WebView editor.
20. Text contrast is often low (`#94A3B8` on `#F8FAFC` ≈ 2.6:1). Nothing respects reduced motion.

---

## 2. Design principles
1. **Calm and premium.** Warm off-white canvas, white cards with hairline borders, no drop shadows on content. Depth comes only from the floating glass nav.
2. **Numbers are heroes.** Totals, counts and dates use big bold Plus Jakarta Sans.
3. **One accent.** Orange `#F2641E` marks the single most important thing on screen. Green means done or positive.
4. **Predictable navigation.** Four top-level tabs keep their own state; everything else pushes and pops. Back always does what you'd expect.
5. **Accessible by default.** 48 dp targets, WCAG AA text contrast, TalkBack labels, font scaling to 200%, and reduced motion respected.

---

## 3. Design tokens

### 3.1 Colour: light

| Token | Hex | Use |
|---|---|---|
| `bg` | `#F4F4F2` | App canvas |
| `surface` | `#FFFFFF` | Cards, sheets, inputs |
| `border` | `#E6E6E3` | 1 dp card and input outline, dividers |
| `ink` | `#14182B` | Primary text, icons, primary buttons |
| `muted` | `#5E6372` | Secondary text (5.4:1 on `bg`) |
| `accent` | `#F2641E` | Accent fills, active indicators, key icons, big-number highlights |
| `onAccent` | `#14182B` | Text on accent fills (5.5:1) |
| `accentInk` | `#B8440C` | Accent-coloured *text* on light surfaces (5.4:1). See note |
| `positive` | `#1E8E5A` | Done check fills, positive icons |
| `positiveContainer` | `#E6F4EC` | Done and positive chip background |
| `onPositiveContainer` | `#17724A` | Text on `positiveContainer` (5.2:1). See note |
| `danger` | `#C62F2F` | Delete actions, errors |
| `dangerContainer` | `#FBE7E5` | Swipe-to-delete background |
| `tileOrange` | `#FFE3D3` | Money tiles and category accents |
| `tileBlue` | `#DCEEF9` | Notes tiles |
| `tileGreen` | `#E3F3E8` | Planner and progress tiles |
| `hero` | `#14182B` | The dark hero card |
| `onHero` | `#FFFFFF` / `#B9BCC8` | Hero text: primary / secondary |
| `scrim` | `#14182B` @ 40% | Behind dialogs and sheets |

> **Contrast note (needs your sign-off).** White on `#F2641E` is 3.2:1, and `#1E8E5A` on `#E6F4EC` is 3.6:1. Both pass for icons and large text but fail AA for body text. So accent-filled controls carry **ink** labels or icons only, small orange text uses `accentInk`, and green chip text uses `onPositiveContainer`. The brand hexes stay exactly as specified for fills.

### 3.2 Colour: dark

| Token | Hex | Token | Hex |
|---|---|---|---|
| `bg` | `#0F1110` | `accent` | `#FF7433` |
| `surface` | `#1A1D1B` | `onAccent` | `#14182B` |
| `border` | `#2A2E2B` | `accentInk` | `#FF9A66` |
| `ink` | `#F2F3EF` | `positive` / `positiveContainer` / `onPositiveContainer` | `#4CC38A` / `#16301F` / `#8EE0B4` |
| `muted` | `#A3A8A4` | `danger` / `dangerContainer` | `#FF7B72` / `#3A1C1A` |
| `tileOrange` | `#3A2418` | `tileBlue` | `#17293A` |
| `tileGreen` | `#18301F` | `hero` | `#232838` (one step lighter than `bg`, with a 1 dp `#2F3446` border) |

The dark palette leans warm and green-grey so that it matches the specified glass tint `rgba(28,31,28,0.82)`.

### 3.3 Typography: Plus Jakarta Sans
Bundled as static TTFs (OFL licence) in weights 400, 500, 600, 700 and 800. Sizes follow the system text scale. Numbers use `FontFeature.tabularFigures()` so totals don't jitter.

| Style | Size / line | Weight | Use |
|---|---|---|---|
| `displayNumber` | 44 / 48 | 800 | Hero totals (₹ this month, tasks left) |
| `numberLarge` | 28 / 34 | 800 | Stat-tile values |
| `headline` | 28 / 34 | 700 | Screen titles |
| `title` | 20 / 26 | 700 | Card titles, editor titles |
| `titleSmall` | 16 / 22 | 600 | List-item titles |
| `body` | 15 / 22 | 400 | Body text, note previews |
| `bodyStrong` | 15 / 22 | 600 | Amounts in lists |
| `caption` | 13 / 18 | 500 | Meta lines (date, course) |
| `label` | 12 / 16 | 600 | Chips, nav labels, overlines (overline +0.4 tracking) |

### 3.4 Shape, spacing, elevation
- **Radii:** card 24 · tile and inner card 20 · input 16 · thumbnail 14 · chip and pill full · glass bar 33 · glass button 33 (circle).
- **Spacing (4 dp grid):** 4, 8, 12, 16, 20, 24, 32, 40. Screen side padding 20; gap between cards 12; card padding 20.
- **Elevation:** content has **no shadows**, only a 1 dp `border`. Shadows are reserved for floating chrome: the glass bar and button (`0 8 24` ink @ 12%), sheets and snackbars.
- **Touch targets:** at least 48×48 dp, including the hit area of small chips (via `MaterialTapTargetSize.padded` and explicit 48 dp hit boxes).

### 3.5 Motion
| Token | Value | Use |
|---|---|---|
| `fast` | 120 ms, emphasized-decelerate | Press states, checkbox |
| `standard` | 220 ms, `CubicBezier(0.2, 0, 0, 1)` | Screen fades, chips, sheets |
| `slow` | 320 ms | Hero number count-up, chart reveal |
| `navSpring` | spring dampingRatio 0.78, stiffness 380 | Nav pill indicator slide |

**Reduced motion:** when the system animator scale is 0 or "Remove animations" is on (`MediaQuery.disableAnimations`, exposed as `context.reducedMotion`), springs and slides become instant or a 120 ms crossfade, count-ups show the final value, and there's no parallax. Haptics stay on.

---

## 4. Signature component: glass navigation

```
 ┌──────────────────────────────────────────────┐  ┌──────┐
 │ ╭────────╮                                    │  │      │
 │ │ ⌂ Home │   ✓ Planner   ▤ Notes   ₹ Money     │  │  +   │
 │ ╰────────╯                                    │  │      │
 └──────────────────────────────────────────────┘  └──────┘
   ← 66 dp tall, radius 33, flexible width →    10dp  66×66
```

**Layout:** a single row floating above content. It sits 16 dp from the left, right and bottom edges, plus the navigation-bar inset. The bar fills the remaining width; a 10 dp gap separates it from the round button.

**Glass bar**
- Height 66 dp, radius 33, 8 dp inner padding. Four equal-weight tabs, each icon (24 dp) over label (`label` style).
- **Material:** frosted white at 65% opacity with background blur.
  - Default: `BackdropFilter` with `ImageFilter.blur(sigma 24)` clipped to the bar's rounded rect, tint `#FFFFFF` @ 65%.
  - Fallback (Android API < 31, or when the platform disables blur): no blur. Solid translucent `#FFFFFF` @ 92% so text underneath can't bleed through and hurt legibility.
- **Outline:** 1 dp `#FFFFFF` @ 70% inner stroke, plus a 1 dp outer hairline in ink @ 6%.
- **Top highlight:** a 1 dp line inset 16 dp from each end, a vertical gradient from white @ 90% to transparent, giving a lit-from-above edge.
- **Shadow:** `0 8 24` ink @ 12%, plus an ambient `0 1 2` ink @ 6%.
- **Animated pill indicator:** 50 dp tall, radius 25, behind the active tab. Light: `accent` @ 14% (≈ `#FDE6DA`) with `accentInk` icon and label. Dark: white @ 12% with `ink` icon and label. Inactive tabs use `muted`. The pill slides with `navSpring` and its width animates to the tab's width. Under reduced motion it crossfades.
- **Dark variant:** tint `rgba(28,31,28,0.82)`, outline white @ 8%, highlight white @ 10%, shadow black @ 40%.

**Glass action button (66 dp circle):** same material, outline, highlight and shadow. The ink `+` icon sits on a 44 dp `accent` disc inside the glass. It's **contextual**:

| Current tab | Tap | Long-press |
|---|---|---|
| Home | Opens the Quick-add sheet (Task · Note · Expense) | same |
| Planner | New task | Quick-add sheet |
| Notes | New note | Quick-add sheet |
| Money | New expense | Quick-add sheet |

Its content description changes to match ("New task", and so on). This replaces every per-screen FAB and the "+ Add" header button.

**Behaviour**
- Visible only on the four top-level destinations. On pushed screens (detail, editor, settings) it slides down and fades out over 220 ms, or simply hides under reduced motion.
- Re-selecting the current tab scrolls it to the top, then pops it to its root.
- The bar hides while the keyboard is open (`MediaQuery.viewInsets.bottom > 0`).
- Content scrolls *under* the bar: list bottom padding = 66 + 16 + nav-bar inset + 16.
- Semantics: each tab is a `Semantics(button: true, selected: …)` with its label, inside a `Semantics(container: true)` group. The button announces its contextual label.

---

## 5. Navigation map

```mermaid
flowchart TD
  subgraph Tabs["Glass bar: 4 tabs, each with its own back stack"]
    H[Home / Today]
    P[Planner]
    N[Notes]
    M[Money]
  end
  G((Glass + button)) -->|contextual| QA[Quick-add sheet]
  QA --> TE
  QA --> NE
  QA --> EE

  H --> TE[Task editor]
  H --> ND[Note detail]
  H --> EE[Expense editor]
  H --> I[Insights]
  H --> S[Settings]

  P --> TE
  N --> ND --> NE[Note editor]
  N --> NE
  ND --> IV[Image viewer]
  M --> EE
  M --> I

  S --> HF[Help & feedback]
  S --> AB[About]
```

- **Top-level:** Home, Planner, Notes, Money. Each tab is a branch of a go_router `StatefulShellRoute`, so it keeps its own navigator, scroll position and back stack.
- **Back:** Android back and predictive back pop within the current tab. From the root of a non-Home tab, back goes to Home. From Home, back exits the app.
- **Editors** are full-screen routes with an `id: String? = null` argument (null means create). Leaving an editor with unsaved changes asks "Discard changes?". Saving pops back to where you came from, never `replace`.
- **Settings** opens from the avatar/gear button on Home's top bar. The drawer, the fake profile and "Sign out" are **removed** (there are no accounts).
- **Insights** merges both analytics screens and is reached from the Home tile, the Money hero and its overflow menu.
- **Deep links:** `studentplanner://task/{id}`, `…/note/{id}` and `…/expense/{id}` (path routes in go_router; useful later for reminders).

---

## 6. Screens

All screens use the `bg` canvas and 20 dp side padding. Top-level screens have a large `headline` title that collapses into a 64 dp top bar on scroll. Pushed screens use a small top bar with a 48 dp back button.

### 6.1 Home / Today
1. **Top row:** greeting ("Good evening"), today's date in `caption`, and a 48 dp settings/avatar button on the right.
2. **Dark hero card** (`hero`, radius 24, 20 dp padding):
   - Overline "TODAY". `displayNumber` shows tasks left today ("3 tasks left") next to a 64 dp progress ring (done/total due today) in `accent` on a white @ 12% track.
   - Pill buttons (48 dp, full radius): **"Add task"** (`accent` fill, ink label) and **"Open planner"** (white @ 12% fill, white label).
   - Empty day: "Nothing due today", with a single "Plan something" pill.
3. **Soft tiles** (2-column grid, radius 20, no border):
   - `tileOrange`: "Spent this month", ₹ in `numberLarge`, with a delta vs last month in `caption`. Opens Insights.
   - `tileGreen`: "Done this week", a count. Opens Planner with the Done filter.
   - `tileBlue` (full width): "Notes", the count, and the latest note title. Opens Notes.
4. **Up next:** the next three undone tasks with due dates (task rows), then "See all ›".
5. **Recent spending:** the last three expenses, then "See all ›".

### 6.2 Planner
- Title "Planner", with a count in `muted`.
- **Filter chips** (single-select, 48 dp hit area): All · Upcoming · Overdue · Done · *In progress*, each with a count badge. The selected chip has an `ink` fill and white label; unselected chips use `surface` with a `border`.
- **Grouped list** with sticky headers: Overdue (`accentInk` header), Today, Tomorrow, This week, Later, No date. Done tasks collapse to the bottom.
- **Task row** (white card, radius 20, 1 dp border, 72 dp minimum height):
  - A 28 dp check circle inside a 48 dp target. Done state: `positive` fill and white tick, with a 120 ms scale animation.
  - Title in `titleSmall`; done tasks get a strikethrough and `muted` colour.
  - A meta line: course chip (`tileGreen` with `onPositiveContainer` text), due label ("Today", "Thu", "12 Jan"; overdue in `accentInk`), and a priority dot (high = `accent`, medium = `ink` @ 40%, low = none).
- **Swipe:** start-to-end toggles done; end-to-start deletes (`dangerContainer` background, trash icon). Both work on **every** task. Delete shows an **Undo** snackbar that floats above the glass bar.
- Empty states per filter, each with a soft illustration-free tile and a single line of copy.

### 6.3 Task editor (create and edit)
- Small top bar: back, title "New task" or "Edit task", and an overflow menu with Delete (edit only).
- Fields:
  - Title: large text field in `title` style with no box, auto-focused on create.
  - Description: multiline.
  - **Due date:** an M3 date picker in a modal; a "Clear" button removes the date.
  - **Course/tag:** a text field with suggestion chips taken from existing course values.
  - **Priority:** segmented Low / Medium / High.
  - **Status:** segmented To do / In progress / Done.
- Bottom: a full-width 56 dp **Save** button (`ink` fill, white label), disabled until the title is non-blank.
- Priority and status are now editable. They already existed in the data model.

### 6.4 Notes
- Title "Notes", plus a search icon that expands into a search field filtering by title and body text. This is a small enhancement; say if you'd rather not have it.
- **Pinned** section (only if any note is pinned), then **All notes**.
- **Two-column staggered grid** of note cards: white, radius 20, 1 dp border. Each card shows its title (`titleSmall`, two lines), a plain-text preview (`body`, up to six lines), a 72 dp cover image if it has attachments, and an updated date (`caption`). Pinned cards get a `tileBlue` background and no border.
- Long-press a card to open an action sheet: Pin/Unpin, Delete (with confirmation and Undo).
- Empty state: "No notes yet", plus a "New note" pill.

### 6.5 Note detail
- Small top bar: back; actions Edit (pencil) and an overflow menu with Pin and Delete.
- The title in `headline`, an updated-at line in `caption`, then the body rendered from HTML as native text (bold, italic, underline, strike, lists, links). Images display **inline** where they were inserted; attachments with no inline position appear in a gallery row at the end.
- Tapping an image opens the **image viewer**: black, edge-to-edge, pinch-to-zoom, swipe down to dismiss, and Remove in its overflow menu (replacing the hidden long-press gesture).

### 6.6 Note editor
- Small top bar: back (asks about discarding unsaved changes) and **Save** as a text button in `accentInk`.
- Title field (`title` style, no box) above the rich-text body.
- **Formatting toolbar** docked above the keyboard: Bold, Italic, Underline, Strike, Bullet list, Numbered list, Link, Image, Undo, Redo. 48 dp buttons; the active style gets an `accent` @ 14% pill behind it.
- Images are picked with `image_picker` (it uses the Android Photo Picker, so no storage permission is needed), downscaled to 1200 px and JPEG q70 (as today), stored in app-private storage, and **shown inline in the editor**. There's no placeholder text.
- An attachments strip below the body shows 72 dp thumbnails, each with a 48 dp remove target.

### 6.7 Money (Expenses)
- Title "Money" (tab label "Money"; the screen keeps the word "Expenses" in its subtitle).
- **Month summary card** (white, radius 24):
  - Overline "THIS MONTH", ₹ total in `displayNumber`, and a "vs last month" chip (green when spending is lower, `accentInk` when higher).
  - A row of the top three category mini-bars.
  - An "Insights ›" pill.
  - It's white, not dark, so each screen has only one dark hero (Home's).
- **Category chips:** All · Food · Transport · College · Books · Snacks · Other. Each has a 20 dp category glyph in its tile colour.
- **List grouped by day** (headers "Today", "Yesterday", "Mon 12 Jan" with the day total on the right). Each **expense row** has a 40 dp category glyph on its soft tile, the note (or the category name if there's no note) in `titleSmall`, the category and time in `caption`, and the amount in `bodyStrong`, right-aligned.
- **Swipe:** end-to-start deletes (with an Undo snackbar); start-to-end **archives** (now implemented). A "Show archived" option in the overflow menu reveals archived rows in `muted` with an Unarchive action.

### 6.8 Expense editor (create and edit)
- Small top bar: back, "New expense" or "Edit expense", overflow menu with Delete.
- **Amount:** a large `displayNumber` input with a ₹ prefix and a decimal keypad, allowing up to 2 decimal places.
- **Category:** a 3×2 grid of 64 dp tiles (glyph + label, tile colour); the selected tile has a 2 dp `ink` ring.
- **Date:** a chip row (Today · Yesterday · Pick date…) that opens the M3 date picker. This replaces the free-text date field in the old Edit screen.
- **Note:** a single-line text field.
- 56 dp **Save** button (`ink` fill), disabled until the amount is greater than 0.

### 6.9 Insights (merges `/analytics` and the orphaned `/expenses/analytics`)
- Segmented range control: 7 days · 30 days · Month · All.
  - **Month** shows a month stepper (‹ Dec 2026 ›).
  - **All** charts the last 30 days, as today; the stat tiles cover all time.
- Four stat tiles in a 2×2 grid: Total spent (`tileOrange`), Avg / expense, Transactions, Daily average. Values in `numberLarge`.
- **Spending chart:** an `fl_chart` line or area chart with an `accent` line over a gradient fill, `border` grid lines, tap-to-scrub with a tooltip, and a dark-mode-aware palette. Daily buckets are computed **in local time**.
- **Categories:** a ranked list, each row with its glyph, name, ₹, % and a proportional bar in the category colour.
- An "Include archived" switch (from the orphaned screen).

### 6.10 Settings
- **Appearance:** Theme, as a segmented System / Light / Dark control. The accent-colour picker is **removed**, since the brand accent is now fixed (decided).
- **Data:**
  - "Back up all data…" exports one JSON file of tasks, notes (with images zipped) and expenses via the system file picker or share sheet.
  - "Restore from backup…"
  - "Import expenses JSON" accepts the legacy array format, from a file or pasted text. It offers explicit **Append**, **Replace** and **Cancel** buttons; Cancel never touches data.
  - "Clear expenses / tasks / notes…", each with a typed confirmation.
- **Support:** Help & feedback, About.
- Footer: app version, plus "Data stays on this device."

### 6.11 Help & feedback · About
Kept as simple content pages in the new style. The feedback button opens a `mailto:` link through `url_launcher` to the existing support address, with a fallback "Copy email" if no mail app is installed. About shows the app name, version, a description with the typo fixed, the Apache-2.0 licence and open-source licences (Flutter's built-in `showLicensePage`).

### 6.12 Quick-add sheet
A Material 3 modal bottom sheet with three large tiles in a row: **Task** (`tileGreen`), **Note** (`tileBlue`) and **Expense** (`tileOrange`). Each has a 28 dp glyph and a label, is 96 dp tall, and has radius 20. The sheet has a drag handle and dismisses on scrim tap.

### 6.13 System feedback
- **Snackbar:** an ink background with white text and an `accent` action label, floating 12 dp above the glass bar. Used for undo, save confirmations and errors.
- **Dialogs:** M3 basic dialogs with radius 24 and destructive actions in `danger`.
- **Loading:** content placeholders (shimmer is disabled under reduced motion). Spinners are reserved for image processing.

---

## 7. Component inventory (`:core:designsystem`)

| Component | Notes |
|---|---|
| `PlannerTheme` | Light and dark `ThemeData` built from the tokens; a `PlannerColors` `ThemeExtension` for tiles, hero, glass and positive colours; typography; shapes; reduced-motion helpers |
| `GlassNavBar`, `GlassActionButton`, `GlassSurface` | `BackdropFilter`-based, with fallback; animated indicator |
| `AppCard` | White, radius 24, 1 dp border, optional click (with ripple clipped to shape) |
| `SoftTile` | Tinted tile with a label/value slot |
| `HeroCard`, `PillButton` | The dark hero; pill buttons in accent, ghost and on-hero variants |
| `BigNumber` | Animated count-up, tabular figures, ₹ formatting |
| `StatTile`, `ProgressRing`, `CategoryBar` | Insights building blocks |
| `FilterChipRow`, `SegmentedControl` | 48 dp hit areas, count badges |
| `TaskRow`, `ExpenseRow`, `NoteCard` | Feature rows live in their own feature modules and use these primitives |
| `SwipeToAction` | Wrapper around `Dismissible` with themed backgrounds, haptics and accessibility actions |
| `PlannerTopBar` | Large and small variants with scroll collapse |
| `PrimaryButton`, `TextAction`, `IconButton48` | |
| `PlannerTextField`, `AmountField`, `DateChipRow` | |
| `EmptyState`, `UndoSnackbarHost`, `ConfirmDialog` | |
| `CategoryGlyph` | Icon + tile colour per expense category; unknown categories map to Other |

Icons: Material Symbols Rounded (`material_symbols_icons`) (outlined at rest; filled when selected in the nav bar). Emoji are not used as icons.

---

## 8. Accessibility checklist (acceptance criteria for Phase 2)
- [ ] Every interactive element is at least 48×48 dp and has a semantic label or merged semantics.
- [ ] Body text contrast is at least 4.5:1 and large text and icons at least 3:1, in both themes. Checked by a unit test over the token pairs.
- [ ] The UI is usable at 200% font scale; the glass bar labels shrink to icon-only below 360 dp width or above 1.5× font scale.
- [ ] Reduced motion is honoured: no spring, slide or count-up animations.
- [ ] TalkBack (and VoiceOver) works: the tab bar is announced as tabs, swipe actions are also available as custom accessibility actions, and check circles announce done or not done.
- [ ] Back and predictive back work on every screen.

---

## 9. Decisions (answered 2026-12-20)
1. **Platform and stack:** Flutter instead of Kotlin. Android is the shipping target; the code stays cross-platform, so iOS is possible later (it can't be built on this Windows machine).
2. **Tabs:** Home · Planner · Notes · Money, with Insights as a pushed screen. Approved.
3. **Removed:** the drawer, the fake profile, "Sign out" (there is no sign-in or sign-up anywhere) and the accent-colour picker.
4. **Small enhancements:** left to my judgement. Kept: pin, notes search, Insights month stepper, full backup/restore, paise in amounts, the In-progress filter.
5. **Contrast deviations** (ink labels on orange; `accentInk` and `onPositiveContainer` for small text): kept, as no objection was raised.
6. **Folder layout:** the Flutter project was built in `flutter_app/` and moved to the repo root in the cleanup commit before merge (done).

The visual design (every screen, light and dark) is on the design canvas: https://claude.ai/artifact/Kpr4DzbvAN63C2FBc4nzjh
