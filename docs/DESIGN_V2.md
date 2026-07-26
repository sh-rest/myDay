# myDay — Design v2: "Ink & Tint"

*Companion to [ui-requirements-v2.md](ui-requirements-v2.md). Every R-* reference resolves there.*

---

## 1. Design concept

**One idea, executed everywhere: the app is monochrome; your life is the color.**

myDay's data *is* color — ten tints mapped to ten ways of spending an hour. So v2 removes every other color from the interface. No accent blue, no tinted buttons, no colored chrome. The shell is ink on paper (label colors + system backgrounds only); the ten category tints appear exclusively where they carry meaning: logged hours. An empty day is a quiet page. A logged day is a painting. The interface disappears; the record remains.

This is the Apple-minimal playbook (Journal, Fitness, Books): system materials, SF type ramp, generous whitespace, one memorable signature. Our signature is the **Day Strip** — today rendered as a single horizontal band of color that becomes the app's identity, its widget, and its logging surface.

**Tone:** calm, archival, precise — a ledger, not a dashboard.

---

## 2. Structural changes (IA v2)

The drawer, hamburger, and legend toggle are gone (debt #3, #4). Three surfaces, native navigation:

```
TabView (2 tabs, iOS native)
├─ TODAY  — the logging surface (new; day-first, debt #2, #1)
│    └─ category palette inline (legend is now ambient — debt #3)
├─ MONTH  — the grid, reframed as overview/heatmap (S1 descendant)
│    └─ tap a day → jumps to that day in Today-style day sheet
└─ toolbar (both tabs):
     ├─ chart icon → Analytics (push)          [S5 → S6 unchanged shape]
     └─ ellipsis  → Data sheet (Export / Import / About)  [S4 replacement]
```

Rationale: the core loop is *log today* (R-PICK-4), but v1 makes today a needle in a 720-cell haystack. Day-first gives logging a full-width surface; the month grid stops pretending to be an input device and becomes what it visually already is — an overview heatmap.

---

## 3. Surfaces

### 3.1 TODAY — the Day view (new primary surface)

**Layout:** a vertical 24-hour ledger, one row per hour (like Calendar's day view, but discrete).

- Row = `HH` numeral (SF Pro, monospaced digits, `.footnote`, `.secondary`) + a full-width **hour bar**.
- Filled bar: category tint fill, category name set *inside* the bar (`.subheadline`, white/black auto-contrast) — this is the ambient legend (R-LEG-1 satisfied in-place; debt #3 dead).
- Empty bar: `quaternarySystemFill`, no border, no label. Silence, not absence.
- The **current hour** row: hairline `primary` underline + `now` marker dot — "now" reads instantly (debt #9).
- Header: huge date numeral (`.largeTitle` weight `.heavy`, e.g. **26**) + weekday/month line (`.subheadline .secondary`), left-aligned. Small progress figure right-aligned: `14 / 24 logged` (`.footnote`, monospaced digits).

**Logging — paint, don't peck (debt #1, replaces S2 for the common case):**
- Bottom of screen: the **palette** — a single horizontal row of 10 tint dots (44pt targets), name label under the selected one only.
- Tap a dot to arm it → drag or tap across hour bars to paint runs (8h sleep = one drag). Haptic tick per hour crossed.
- Painting an already-filled hour overwrites (R-MENU-5 semantics, live per R-GRID-10).
- **Clear** (debt #8): the palette's 11th position is an ⌫ eraser — arm it and paint hours back to empty.
- Auto-advance tap flow (R-PICK-4) survives implicitly: with a color armed, sequential taps walk down the day even faster than v1's sheet.

**Empty state (debt #6):** first launch shows one ghosted example row and a single line — "Paint your first hour." Nothing else.

### 3.2 MONTH — the grid as overview

Keep the v1 2-axis pinned grid mechanics (R-GRID-1..8 — the engineering is fresh and sound) with a reframe:

- Cells shrink to pure tint chips: flat fill, 4pt radius, no inset-border double-shape (the v1 frame+fill was ornament; flat color is the ledger look).
- Today's entire row gets a `secondarySystemBackground` band, not just its label (R-GRID-6 strengthened).
- Tap a **cell or date label** → opens that day as a Day sheet (same component as TODAY) — editing past days uses the same paint interaction; ActivityPickerSheet is retired.
- Month header: `July 2026` in `.title2 .semibold` + ‹ › steppers + tap-title menu with "Today" (R-GRID-5, unchanged logic).
- Scroll affordance (debt #2): on month entry, the grid settles with a soft trailing edge fade — an explicit "more to the right" cue; hour header labels never truncate mid-label.

### 3.3 Analytics (S5/S6 — restyle, not restructure)

Structure survives; decoration is stripped:

- **Streak** becomes a headline figure, not a card: `12` (`.system(size: 56, weight: .heavy)`, monospaced digits) + `day streak` (`.subheadline .secondary`). Numbers are the heroes; cards are v1 vestige.
- Activity rows: tint dot + name + this-week avg (`.headline`, monospaced) + delta glyph `▲ ▼ –` colored **only** by the row's own tint (never green/red — no value judgment on how you spend time). White `secondarySystemBackground` rows, single 16pt radius, `.card()` finally earns its keep.
- Freshness: `refresh()` on `.onAppear` — R-ANA-4 fixed, non-negotiable.
- Detail (S6): chart y-axis becomes adaptive (`0...max(6, peak)`) — the fixed 0–24 domain flattened every non-sleep activity into a floor-line. Heatmap ramp (R-DET-3) and stat grid stay; stat tiles lose their boxes and become an aligned two-column type table (label `.caption .secondary` / value `.headline` monospaced). Ink, not chrome.

### 3.4 Data sheet (S4 replacement)

`.ellipsis.circle` toolbar → `.medium` detent sheet, plain grouped List: Export, Import, About. Import flow (R-MENU-4) unchanged, with the alert copy split: backup failure ≠ import failure (debt #12).

---

## 4. Design tokens

| Token | Value |
|---|---|
| **Type** | SF Pro, system ramp only. Numerals always `.monospacedDigit`. Hero figures `.heavy`. No custom fonts — the restraint *is* the brand. |
| **Color (chrome)** | `label` / `secondaryLabel` / `quaternarySystemFill` / `systemBackground` / `secondarySystemBackground`. **Zero accent color** (`tint(.primary)` app-wide). |
| **Color (data)** | The 10 `activity_*` asset tints (light+dark variants already shipped) — the only saturation on screen. |
| **Radius** | 4pt (grid chips) · 8pt (hour bars) · 16pt (cards/sheets). Nothing else. |
| **Spacing** | 4pt base grid; screen margins 20pt; section gaps 32pt. |
| **Motion** | One signature: painted hours bloom in with `.spring(duration: 0.25)` scale 0.6→1. Everything else default. No scattered micro-animations. |
| **Haptics** | `.selection` per hour painted; `.success` on completing all 24. |
| **A11y (baseline, debt #10)** | Every interactive element labeled; hour bars "3 PM, Work" / "3 PM, empty, double-tap to paint Sleep"; Dynamic Type through `.accessibility3`; palette dots 44pt; grid honors Differentiate Without Color via pattern overlays. |

---

## 5. Deferred by design (explicit non-goals for v2 build)

- **Widget** (debt #7) — the Day Strip is designed to *become* the widget; ship v2 first, widget is the fast follow.
- AI insights — S6's type-table layout leaves a labeled slot beneath the conditional sections.
- Legacy Sheets import, `chores`, sub-hour granularity — per requirements non-goals.

## 6. What v2 deletes from v1

Hamburger + drawer + scrim · LegendView + toggle · ActivityPickerSheet (+ auto-advance sheet machinery) · cell double-shape rendering · fixed 0–24 chart domain · `updateVisibleRange`/`extendRangeIfNeeded` legacy shims · per-render DateFormatters · manual `objectWillChange` workaround (superseded by batched month fetch → `[String: TimeEntry]`, per requirements §4).

---

*The measure of v2: open the app, and the only things you see in color are the hours of your life.*
