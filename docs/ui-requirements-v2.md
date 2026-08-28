# myDay — UI Requirements for Design v2

Single source of truth for the ground-up minimalist redesign. Describes WHAT the UI must do (behavior, data, states, flows), not how it should look. Derived from the current code on branch `feature/ui-redesign`.

---

## 1. Product essence

myDay is a **personal hourly time tracker** for a single user on one iPhone. Every hour of every day can be assigned exactly one of 10 activity categories. The core loop:

> **Log hours** (tap grid cells, pick a category, auto-advance through the day) → **see patterns** (streaks, weekly trends, 30-day charts, a GitHub-style year heatmap, all-time stats).

- Granularity is fixed: 1 entry = 1 hour = 1 unit. No minutes, no overlapping activities, no notes/free text.
- Local-only SwiftData store. No accounts, no sync, no network.
- Data longevity matters: the user round-trips their history via CSV (export, backup, re-import), including a legacy Google-Sheets migration path.

---

## 2. Information architecture

| Surface | Type (current) | Purpose |
|---|---|---|
| **S1. Time Grid** (ContentView) | Root screen inside a `NavigationStack` | The month view: 24 hour-columns × N day-rows. Entry point for all logging. Toolbar: hamburger (menu), legend toggle. Month selector bar. |
| **S2. Activity Picker** (ActivityPickerSheet) | Sheet (`.medium`/`.large` detents) over S1 | Pick the category for one pre-scoped (date, hour). Drives the auto-advance logging loop. |
| **S3. Legend** (LegendView) | Inline animated overlay panel on S1 | Color key: 10 category swatches + names. Toggled from toolbar. |
| **S4. Side Menu** (SideMenuView) | Slide-in panel + dimming scrim over S1 | Exactly 3 actions: View Analytics, Export CSV, Import CSV. |
| **S5. Analytics Overview** (AnalyticsView) | Navigation push from S1 (via S4) | Streak card, per-activity weekly cards (avg + trend). Tapping a card opens S6. |
| **S6. Activity Detail** (ActivityAnalyticsView) | Sheet with its own `NavigationStack`, over S5 | Per-activity: 30-day line chart, past-year heatmap, all-time stat grid, conditional sleep/work/exercise section. |
| **S7. Import date-range picker** (DateRangePickerSheet) | Sheet over S4 flow | From/To date pickers gating which rows of a picked CSV get imported. |
| Result/error alerts | System alerts | Import result summary, import/export errors. |

Navigation graph: S1 → (S2 sheet) / (S3 inline) / (S4 panel → S5 push → S6 sheet) / (S4 → file picker → S7 sheet → alert).

---

## 3. Functional requirements per surface

Tags: **[CORE]** must survive the redesign in some form. **[INCIDENTAL]** implementation artifact — v2 may drop or replace freely.

### S1 — Time Grid

- **R-GRID-1 [CORE]** Display one month at a time as a 2-axis grid: 24 hour slots (columns) × one row per day of the selected month. Both axes scroll (currently one `ScrollView([.horizontal, .vertical])`).
- **R-GRID-2 [CORE]** Each cell shows its state: **empty** (neutral outline) vs **filled** (the assigned category's tint; currently saturated inset square at 0.75 opacity within a lighter 0.18-opacity tint frame).
- **R-GRID-3 [CORE]** Tapping any cell opens the category picker (S2) pre-scoped to that exact (date, hour).
- **R-GRID-4 [CORE]** On appear, the view auto-scrolls the current day's row into view (centered). Currently this re-fires every time the grid reappears (e.g., returning from Analytics) — v2 may choose first-appearance-only.
- **R-GRID-5 [CORE]** Month navigation: previous/next month steppers, direct month + year pickers (year range currently hardcoded to current ±10 — [INCIDENTAL] bound), and a "Today" action that jumps back to the current month.
- **R-GRID-6 [CORE]** Today's row is visually distinguished (currently only the date label gets semibold text + capsule background; the cells themselves are not highlighted — v2 may strengthen this).
- **R-GRID-7 [CORE]** Axis labels stay legible while scrolling: hour labels pinned against vertical scroll, date labels pinned against horizontal scroll, corner cell pinned on both. (Current implementation: three `.visualEffect` offset hacks — [INCIDENTAL] mechanism; the *requirement* is only "headers never scroll away".)
- **R-GRID-8 [CORE]** Each cell has an accessibility label of the form "15:00 – Work" / "15:00 – empty". v2 must keep per-cell a11y and extend it (see §6 gaps).
- **R-GRID-9 [INCIDENTAL]** No loading state exists: cell contents are fetched synchronously during render (see §4 performance). v2 need not add a loading state if the batched-fetch redesign keeps rendering synchronous-fast.
- **R-GRID-10 [CORE]** Writing a category to a cell must repaint that cell immediately (currently via a manual `objectWillChange.send()` — [INCIDENTAL] workaround; requirement is just live update).

### S2 — Activity Picker

- **R-PICK-1 [CORE]** Header shows the scoped slot: date ("Wed, Jul 22") and hour range ("3 PM – 4 PM", clamped so hour 23 does not overflow).
- **R-PICK-2 [CORE]** Presents all 10 categories, each with its tint and display name (currently a 2-column grid of buttons with a color accent bar).
- **R-PICK-3 [CORE]** Single tap on a category commits the entry immediately — no confirm step, no local selection state.
- **R-PICK-4 [CORE]** **Auto-advance:** after a selection, if hour < 23 the picker stays open and re-scopes to (same date, hour + 1); at hour 23 it dismisses. This is the primary "log my whole day in N taps" flow and must be preserved or improved (e.g., drag-to-paint) — never regressed to one-sheet-per-hour.
- **R-PICK-5 [CORE]** Sheet is dismissible at any time via the system drag gesture (no explicit Cancel button exists; v2 may add one).
- **R-PICK-6 [INCIDENTAL]** Detents `.medium`/`.large`; glass button style.

### S3 — Legend

- **R-LEG-1 [CORE-ish]** The user can see a color→category key for all 10 categories somewhere. 
- **R-LEG-2 [INCIDENTAL]** Its current form — a toolbar `questionmark.circle` toggle that animates an inline panel above the month selector — is fully replaceable (see UX debt §7: consider making color meaning self-evident or the legend ambient).

### S4 — Side Menu

- **R-MENU-1 [CORE]** Entry points for: Analytics, Export CSV, Import CSV. That is the complete action set.
- **R-MENU-2 [INCIDENTAL]** The drawer form itself (hamburger → slide-in `.ultraThinMaterial` panel + tap-scrim dismiss) is heavyweight for 3 actions; v2 free to relocate these (toolbar, settings sheet, etc.).
- **R-MENU-3 [CORE]** Export: builds a CSV of **all** entries and hands it to the system share sheet (`ShareLink`). File name pattern `myDay_export_<unixtime>.csv` [INCIDENTAL].
- **R-MENU-4 [CORE]** Import flow, in order:
  1. System file picker restricted to `.commaSeparatedText`, single file.
  2. App scans the file and prefills a From/To date-range picker with the file's actual min/max dates (falls back to today/today on scan failure). "To" is constrained ≥ "From". Cancel aborts everything — no backup, no import.
  3. On confirm: a **mandatory, non-skippable backup** of all current entries is written to the app's Documents folder (visible in Files app, `myDay_backup_<unixtime>.csv`) **before** any import mutation.
  4. Import runs restricted to the chosen date range; result alert reports "Imported N new + M updated entries. Backup saved to Files → myDay." Failures surface in the same alert ("Import failed: …"). Note: a backup-write failure currently also reads as "Import failed" [known rough edge].
- **R-MENU-5 [CORE]** Import conflict resolution is silent upsert: existing (date, hour) → category overwritten; missing → inserted. Malformed rows are skipped, never abort the file.

### S5 — Analytics Overview

- **R-ANA-1 [CORE]** **Streak card:** count of consecutive days ending today where the day has ≥ 1 entry of any category.
- **R-ANA-2 [CORE]** **Per-activity weekly cards:** for each category, average hours/day over the trailing 7 days (today inclusive; divides by 7 regardless of gaps), compared against the previous 7-day window, with a trend indicator: increase / decrease / no-change (threshold |Δ| < 0.0001). Not calendar weeks, not a regression — a two-window comparison.
- **R-ANA-3 [CORE]** Tapping an activity card opens its detail (S6).
- **R-ANA-4 [CORE, currently broken-ish]** Stats must reflect the current data. Today `refresh()` runs only in the view model's `init` — no onAppear/observer — so stats go stale if entries are logged while the view model lives. **v2 requirement: analytics always fresh on appear** (this is a fix, not a feature).

### S6 — Activity Detail (per category)

- **R-DET-1 [CORE]** Header: category name + tint dot.
- **R-DET-2 [CORE]** **Last 30 days** line chart (line + points): hours per day for this activity, 30-day window ending today, days with no entries plotted as 0, fixed y-axis 0–24.
- **R-DET-3 [CORE]** **Past year heatmap** (flagship): 365-day inclusive window ending today; columns = weeks, rows = Mon(top)…Sun(bottom), first column left-padded to weekday-align day 1; horizontally scrollable, auto-scrolled to the most recent week; month labels above the first week-column of each month. Cell color from hours logged that day for this activity, using the category tint with a stepped opacity ramp:
  - 0 h → neutral fill (systemFill gray)
  - 1–2 h → tint @ 0.30
  - 3–5 h → tint @ 0.55
  - 6–8 h → tint @ 0.80
  - 9+ h → tint @ 1.00
  (The exact bucket edges are the current contract; a v2 may re-tune the ramp but must keep a monotonic intensity mapping.)
- **R-DET-4 [CORE]** **All-time stat grid**, first four tiles: Total Hours (entry count), Avg/Day (total ÷ distinct days having *any* entry of *any* category), Active Days (distinct days with ≥1 entry of this activity), Frequency (% of all tracked days that include this activity).
- **R-DET-5 [INCIDENTAL]** Additional tiles: Peak Hour (modal hour-of-day, 12-h formatted, shown only when computable), Best Day (modal weekday), Longest Streak (max historical run of consecutive active days for this activity; independent of the S5 streak, not anchored to today).
- **R-DET-6 [INCIDENTAL]** Conditional category sections (all all-time, all derived from the same entries):
  - **Sleep** — per day finds the largest contiguous block of sleep hours, then: Avg Sleep (mean block length), Avg Bedtime (mean block start), Avg Wake (mean block end), Late Nights (% of sleep-days with block start ≤ 3 AM).
  - **Work** — Weekday Avg vs Weekend Avg (Sat/Sun = weekend), Best Weekday (highest per-occurrence average, weekdays only).
  - **Exercise** — Avg on Active Days (total ÷ this activity's active days), After 7 PM (% of exercise entries with hour > 19).
  These are enrichments a v2 may redesign, merge, or drop; they are the most likely candidates for the deferred AI-insights work.

---

## 4. Data & constraints

### Model
- Single SwiftData `@Model`: **`TimeEntry`** — `id: UUID` (unique), `dayHourKey: String` (unique, `"yyyy-MM-dd-HH"` format `%04d-%02d-%02d-%02d`), `date: Date` (always normalized to `startOfDay`), `hour: Int` (clamped 0–23 in init), `activity: String` (category raw value; unknown values decode to `.misc`).
- **Invariant: exactly one entry per (normalized date, hour)**, enforced at the DB level by the unique `dayHourKey`. All writes (grid picker + CSV import) route through this key.
- `ModelContainer(Schema([TimeEntry.self]))`, on-disk, **no CloudKit, no migration plan** — any v2 model change needs a migration story written from scratch.

### Categories (exactly 10; an 11th, `chores`, is commented out)
| raw value | display name | asset-catalog tint |
|---|---|---|
| sleep | Sleep | `activity_sleep` |
| work | Work | `activity_work` |
| food | Food | `activity_food` |
| productive | Productive | `activity_productive` |
| exercise | Exercise | `activity_exercise` |
| friends | Friends | `activity_friends` |
| leisure | Leisure | `activity_leisure` |
| family | Family | `activity_family` |
| travel | Travel | `activity_travel` |
| misc | Misc / Getting Ready | `activity_misc` |

Every color in the app resolves as `Color("activity_<rawValue>")` from the asset catalog — the designer owns these 10 named color sets (light + dark variants) and they must remain distinguishable at small cell sizes and through the 4-step heatmap opacity ramp.

### CSV contract
- **Canonical app format** (export, backup, and import all use it — breaking it breaks the user's existing backups):
  ```
  date,hour,activity
  2026-07-26,14,work
  ```
  `yyyy-MM-dd` (POSIX), hour 0–23, category raw value; rows sorted by (date, hour) on export.
- **Legacy Google-Sheets import format** (auto-detected by header starting `date,day`): one row per day, columns 3–26 = hours 0–23 as integer codes 0–10 (0 sleep, 1 work, 2 food, 3 productive, 4 exercise, 5 friends, 6 leisure, 7 family, 8 misc, 9 travel, 10 misc), date as `DD/MM` with year inference. [INCIDENTAL — one-time migration path; keep only if the user still needs it.]
- Import semantics: skip malformed rows (counted), upsert on `dayHourKey`, date-range filter applied, whole-file read failures throw.

### Refresh & performance characteristics (v2 must design around these)
- **Grid:** each cell currently issues its own synchronous SwiftData point query in the view body (~720 fetches per fully-materialized month, re-run on invalidation). The v2 data contract should be **one batched month fetch → dictionary keyed by dayHourKey**; the current N+1 pattern is an artifact, not a requirement.
- **Analytics:** streak = one predicate fetch of all history ≤ today; weekly = two windowed fetches; everything on S6 = one **full-table fetch** memoized per view-model instance, with category filtering done client-side. Refresh happens only at view-model init (see R-ANA-4). Fine at current scale (≤ 8,760 entries/year); the redesign should assume a few years of data, not millions of rows.
- Filled-cell rendering, charts, and heatmap all derive purely from `TimeEntry` rows — there is no derived/aggregate storage anywhere.

---

## 5. Known UX debt / opportunities for v2

1. **Logging friction.** One tap per hour via a modal sheet, even with auto-advance. The dominant real-world pattern is runs of identical hours (8 h sleep, 8 h work). Consider drag-to-paint across cells, "fill until" / duration entry, repeat-yesterday, or smart defaults. Auto-advance's fixed march to hour 23 also can't skip already-filled hours.
2. **24-column horizontal scroll discoverability.** Nothing signals that ~two-thirds of the day is off-screen to the right; the triple-`visualEffect` pinning is fragile. Consider a day-first layout (vertical 24-hour day view with a month overview), a zoomed month density view, or at minimum clear scroll affordances.
3. **Legend as a hidden toggle.** Color meaning is behind a `questionmark.circle` button. Ten colors are too many to memorize; make the mapping ambient (labels at density, in-picker reinforcement) or the legend persistent.
4. **Drawer overkill.** A hamburger + scrim + panel for exactly 3 actions. Analytics deserves a first-class entry point (tab or toolbar); import/export belong in a settings/data surface.
5. **Analytics staleness.** Stats only compute at view-model init (R-ANA-4). v2 must guarantee freshness on appear.
6. **No onboarding / empty state.** A fresh install is a wall of empty cells with no guidance; an empty month, empty analytics, and zero-streak all render without explanation.
7. **No today-glance / widget / notifications.** The core loop depends on the user remembering to open the app; a lock-screen/home widget showing today's row and unlogged hours would directly serve the loop. (Out of current scope but the top candidate v2 addition.)
8. **No edit affordances beyond overwrite.** Cannot clear an hour back to empty (only re-assign), no undo, no multi-select.
9. **Today is barely marked** — only the date label; the row/current hour cell should read as "now".
10. **Accessibility gaps.** Only grid cells have explicit labels; the icon-only toolbar buttons (hamburger, legend), month steppers, picker buttons, legend rows, heatmap cells, and stat tiles have none. Cell tap targets are small. v2 must treat a11y labels + Dynamic Type as baseline.
11. **Unused/dead artifacts** the redesign should not carry forward: the `.card()` modifier (defined, never used), `GridViewModel.updateVisibleRange`/`extendRangeIfNeeded` (legacy 7-day-window code), the commented-out 3rd picker column and `chores` category, the ±10-year hardcoded year range, the manual `objectWillChange.send()` workaround, the per-render `DateFormatter` construction.
12. **Backup failure masquerades as import failure** in the alert copy — separate the two outcomes.

---

## 6. Non-goals (inferred from the codebase — do not design for these)

- Multi-user / accounts / auth — no user model exists anywhere.
- Cloud sync / CloudKit / backend — store is a single local SwiftData database; the only "sync" is manual CSV round-tripping.
- Sub-hour granularity, overlapping activities, notes, tags, or custom user-defined categories — the model is a fixed 10-category, one-per-hour grid.
- iPad/macOS layouts, localization (all strings hardcoded English), theming beyond the asset-catalog light/dark colors.
- AI insights (sleep coaching, correlations, narrative summaries) — explicitly deferred to a later phase; v2 layout should merely leave room for them under the per-activity detail.
