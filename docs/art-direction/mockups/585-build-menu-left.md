# Build menu (B): left-aligned layout mockup (#585)

Status: **Option B approved** on 2026-12-22 (coordinator, under the owner's instruction; the owner can overrule). The text below is the proposal as reviewed, measured before the cable and Drone hub Mk2 cards were added (Base now holds 12: 6 + 6).

## Baseline (PR #605 / `feat/577-build-dock-declutter`)

This mockup builds directly on the de-cluttered build dock from PR #605 ([after_1600x900.png](https://github.com/qdderuiter/planet-colony-survivor/blob/3fdddca0/docs/evidence/577/after_1600x900.png) and [after_1280x720.png](https://github.com/qdderuiter/planet-colony-survivor/blob/3fdddca0/docs/evidence/577/after_1280x720.png)) and the translucent dark teal-indigo glass palette from `scripts/ui/menu/menu_theme.gd` and `docs/art-direction/mockups/449-settings-video.jpg`.

In `feat/577-build-dock-declutter`, `BuildMenu._layout()` centers the card grid inside `DOCK_MIN_W` (`600.0 px`):

```gdscript
var start_x := maxf(PAD, (dock_w - grid_w) * 0.5)
```

Because each tab uses a different square grid width (`grid_dim(n)`), the first card jumps horizontally whenever the player switches tabs:

| Tab | Cards | Grid (`cols × rows`) | `grid_w` | Current `start_x` (centered) | Target `start_x` |
| --- | ---: | --- | ---: | ---: | ---: |
| Gather | 3 | 2×2 | 174 px | **213 px** | **8 px (`PAD`)** |
| Make | 5 | 3×2 | 264 px | **168 px** | **8 px (`PAD`)** |
| Power | 5 | 3×2 | 264 px | **168 px** | **8 px (`PAD`)** |
| Base | 11 | 4×3 | 354 px | **123 px** | **8 px (`PAD`)** |

Meanwhile, the info header, tab row, and collapsed `Paint` pill already start at `PAD = 8.0`.

## Mockup images

| File | Option | State shown | Generator |
| --- | --- | --- | --- |
| `585-build-menu-left-a.jpg` | A — Left-edge vertical dock | `Gather 3` (default), `Drill` selected, Paint collapsed | Gemini (`image-generator` / Nano Banana) |
| `585-build-menu-left-a-base.jpg` | A — Left-edge vertical dock | `Base 11` (long tab), `Storage crate` selected, Paint collapsed | Gemini (`image-generator` / Nano Banana), same session |
| `585-build-menu-left-b.jpg` | B — Bottom-left anchored dock | `Gather 3` (default), `Drill` selected, Paint collapsed | Gemini (`image-generator` / Nano Banana), same session |
| `585-build-menu-left-b-base.jpg` | B — Bottom-left anchored dock | `Base 11` (long tab), `Storage crate` selected, Paint collapsed | PIL composite from `585-build-menu-left-b.jpg` + the 11 Gemini-generated Base cards from `585-build-menu-left-a-base.jpg` + crisp 2-line header (Gemini image quota returned HTTP 429 `RESOURCE_EXHAUSTED` before image 4) |

![Option A — Gather 3](585-build-menu-left-a.jpg)
![Option A — Base 11](585-build-menu-left-a-base.jpg)
![Option B — Gather 3](585-build-menu-left-b.jpg)
![Option B — Base 11](585-build-menu-left-b-base.jpg)

## Anchor rule (applies to both options)

- **Hard invariant:** `first_card.position.x == dock_left_content_padding` on **every tab** and **every resolution** (`1280×720`, `1600×900`, or wider).
- No horizontal centering (`(dock_w - grid_w) * 0.5` is removed), no per-tab dynamic origin, and no content-dependent offset.
- For **Option B**, the dock itself is anchored at `position.x = MARGIN` (`16 px`) above the bottom-left inventory bar (`player 1`). Player 2 continues to mirror to the right screen edge.
- For **Option A**, the vertical rail anchors at `x = MARGIN` (`16 px`), and the card grid's first column always starts at `rail_w + divider + PAD`.

## Comparison: Option A vs Option B

| Aspect | Option A — Left-edge vertical dock | Option B — Bottom-left anchored dock |
| --- | --- | --- |
| **Dock position** | Left screen edge, below top HUD | Bottom-left corner, directly above the inventory bar (`MARGIN = 16 px`) |
| **Tabs** | Vertical rail (~96 px wide) stacked top to bottom; active tab has soft cyan fill + 2 px left bar | Horizontal tab row above the grid starting at `PAD`; active tab has soft cyan fill + 2 px bottom bar (matches PR #605) |
| **Card flow** | Left-to-right, top-to-bottom starting at the top-left of the content area (2–3 cols) | Left-to-right, top-to-bottom starting at `PAD` (up to 6 cols inside 600 px) |
| **Gather (3 cards)** | 2 rows (2 + 1) | 1 row (3 left-aligned cards; row 2 reserved) |
| **Base (11 cards)** | 4 rows (3 + 3 + 3 + 2), ~460 px tall | **2 rows (6 + 5), 296 px tall** |
| **Header** | 2 lines max (name/size/power/cost, then description) — narrower width wraps long descriptions sooner | 2 lines max across the full 584 px inner width (no extra wrapping) |
| **Bottom bar / Paint** | Collapsed `Paint` pill left, 4 hints right (`Arrows move · Space place · R rotate · Esc leave`) | Collapsed `Paint` pill left, 4 hints right (`Arrows move · Space place · R rotate · Esc leave`) |
| **Alert strip (`POS = (16, 46)`)** | Vertical dock overlaps `y = 46..210`, forcing `AlertStrip._left_edge()` to shove alerts rightward over the colony | Dock top is at `y = 340` (`1280×720`) or `y = 520` (`1600×900`): clears the alert strip **vertically** by >120 px with no overlap |
| **Viewport impact** | Covers left playfield on tall tabs (`Base 11` height grows steeply) | Keeps upper playfield and colony center open; fixed `296 px` height matches PR #605 |

## Behaviour at `1280×720` and `1600×900`

Constants from PR #605 (`CARD_W = 84`, `CARD_H = 84`, `GAP = 6`, `PAD = 8`, `MARGIN = 16`, `BOTTOM = 84`, `INFO_H = 38`, `TAB_H = 28`, `SECTION_GAP = 6`, `PAINT_ROW_H = 22`):

- **Option B (recommended):**
  - Inner width inside `DOCK_MIN_W = 600 px` is `584 px`, which holds **6 cards per row** (`6 × 84 + 5 × 6 = 534 px <= 584 px`).
  - Both `Gather` (3 cards → 1 row) and `Base` (11 cards → 2 rows: 6 + 5) fit inside the **same fixed height `296.0 px`** — **10 px shorter than `main` (`306.0 px`)** and **90 px shorter than PR #605's 3-row Base dock (`386.0 px`)**.
  - At **`1280×720`**: `position = (16, 340)`, `end = (616, 636)`. Clears the top bar + goal toast (`y < 100`), clears `AlertStrip` (`y = 46..210`), clears the inventory bar (`y = 636..720`), and leaves the right half of the screen (colony + player) unobstructed.
  - At **`1600×900`**: `position = (16, 520)`, `end = (616, 816)`. Same exact internal layout and `first_card_x = PAD = 8.0`; even more vertical clearance.
- **Option A:**
  - At **`1280×720`**: `Base 11` in 3 columns × 4 rows needs `~460 px` height (still `< 574 px` available between top HUD and inventory bar), but expands vertically from Gather (~290 px) to Base (~460 px) and collides with `AlertStrip`'s vertical band.

## What stays the same

- All hotkeys: `B` toggle, `Q`/`E` switch tab, `Arrows` move focus, `Space` place, `R` rotate, `1`–`9` pick nth card in the open group, `X` remove, `Esc` close.
- Focused card styling (elevated fill + 2 px accent border), unselected card styling (quiet low-contrast border), affordable green dot, unaffordable dim + first missing item in red.
- Paint bar collapses to one `Paint` pill unless expanded or actively in `Player.BuildState.PAINTING`. All 12 swatches, `Reset`, Shift paint-all, undo, and save/load remain identical.
- Tooltips (`Q/E switches group`, `1-9 picks card · X removes buildings`, `Paint building accent (Shift: all of type, Reset: default)`) and `H` help overlay stay identical.
- Unlocks, reveal rules, and player 2 right-edge mirror stay identical.

## Recommendation: **Option B (Bottom-left anchored dock)**

Option B is recommended for implementation in step 2:

1. **Corner anchor & Fitts's law:** Anchoring the dock to the bottom-left screen corner directly above the inventory bar gives a repeatable screen-edge target that pairs naturally with the player's existing inventory gaze zone.
2. **Stable card positions across tabs:** Card 1 (`x = PAD = 8 px`) never moves between `Gather`, `Make`, `Power`, and `Base`. Players build muscle memory for slot 1–6 instead of re-hunting a centered block after every tab press.
3. **Natural left-to-right scan order:** Header line, tab labels, card numbers `1`–`9`, and the collapsed `Paint` pill all share one clean vertical left edge.
4. **No content-dependent offsets or dock jumping:** Flowing cards into rows of up to 6 lets every current tab (3, 5, 5, and 11 cards) fit inside a constant `600 × 296 px` dock — **shorter than `main` (306 px)** and **90 px shorter than PR #605's Base dock (386 px)** — with zero resize jump when switching tabs.
5. **Clean HUD clearance at 1280×720:** Option B stays strictly below the `AlertStrip` band (`y = 46..210`) without shoving alerts into the playfield, and keeps the vertical width free of extra tab-rail chrome.

## Known mockup differences

Minor image-generator artifacts inspected directly in the saved files (do not copy into code):

- `585-build-menu-left-a.jpg`: in the bottom-right hint line, the `s` in `Esc leave` renders slightly tight (almost reads `Eac leave`). Code uses the exact string `Arrows move  ·  Space place  ·  R rotate  ·  Esc leave`.
- `585-build-menu-left-a-base.jpg`: Card 4 (`Habitat dome`) has tight kerning that looks slightly like `Habitat dorne`. Code uses `Buildings.def("habitat").name` (`Habitat dome`).
- `585-build-menu-left-b.jpg`: Card 3 (`Vein extractor`) renders `need 3 Iron plate` instead of `need 5 Iron plate` (with 5 plates in inventory and a 10-plate cost, actual delta is `need 5 Iron plate`).
- `585-build-menu-left-b-base.jpg`: composited in Python/PIL from the Option B dock (`585-build-menu-left-b.jpg`) and the 11 Base cards from Option A (`585-build-menu-left-a-base.jpg`, so Card 4 inherits the `Habitat dorne` kerning) with a PIL-drawn 2-line header, because Gemini image generation hit HTTP 429 quota before the 4th render. The `Base 11` cards are scaled to 6 per row inside the 1344×756 mockup dock to illustrate the exact 6+5 row flow.
- All four images show `1344×756` (16:9); exact pixel metrics at `1280×720` and `1600×900` are specified above from `BuildMenu` constants.

## Owner gate

- [ ] Owner reviews Options A and B and confirms the chosen layout (recommended: **Option B**).
- [ ] Owner adds `mockup:approved` to #585 before step 2 implementation starts.
