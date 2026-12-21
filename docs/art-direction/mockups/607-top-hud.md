# Top HUD Redesign (#607)

Status: **Awaiting owner approval** (`needs:mockup` — pick A, B or C before any game code changes).

> **Owner gate:** Review the three options, the two state mockups for the recommended option (**A**), and confirm A, B or C. Once approved, apply `mockup:approved` on #607 and open a separate implementation PR (after #605 and #606 land).

## Reference captures (current top HUD)

Captured from `origin/main` (`d737d681`) with Godot 4.8 (`Vulkan 1.4.315 - Forward+`), `seed=42 zoom=1.25 demo=1`:

| Capture | Command | What it shows |
| --- | --- | --- |
| Normal (`1600x900`) | `godot --path . --resolution 1600x900 res://tests/screenshot.tscn -- out=<scratch>/ref_1600x900.png seed=42 zoom=1.25 demo=1` | Top-centre capsule (`Day 1 07:00 Blossom 1/8 \| 26 / 8  22 / 600`), boxy `WeatherForecastChip`, boxy `SpeedChip` (`1x`), flush `GoalOverlay` drawer glued across mismatched shapes, `H help L log` badge top-right. |
| Normal (`1280x720`) | `godot --path . --resolution 1280x720 res://tests/screenshot.tscn -- out=<scratch>/ref_1280x720.png seed=42 zoom=1.25 demo=1` | Same layout scaled down; safe margins hold, but the chained pill still dominates the top centre. |
| Low power + alerts (`1600x900`) | `godot --path . --resolution 1600x900 res://tests/screenshot.tscn -- out=<scratch>/ref_low_power_1600x900.png seed=42 zoom=1.25 demo=1 alerts_demo=1` | `4 / 20`, low-battery warning triangle, `60 / 600`, `2 unlinked`, paused `0x`, left-edge `AlertStrip`. **Defect visible:** as `TopBar` widens for `2 unlinked`, `WeatherForecastChip` collides with `SpeedChip` and its third forecast slot gets clipped under `0x`. |
| Long season / forecast text | *(No dedicated `screenshot.gd` flag for season/day or custom forecast strings today.)* | Worst-case real game strings from `scripts/core/seasons.gd` and `scripts/core/weather.gd`: season chip `Blossom 8/8` (longest of `Blossom`, `Lush`, `Amber`, `Frost`), day/clock `Day 128 23:59`, power `120 / 98`, battery `600 / 600`, `Sun 80%`, `2 unlinked`, plus active 3-day forecast icons (`dust_storm`, `rain`, `meteor_shower`). |

*(Note: local reference PNGs were kept in the agent scratch directory and not committed, matching the repo's mockup hygiene.)*

## Problems with the current layout

1. **Awkward join / mismatched shapes:** `TopBar` is a full-radius capsule (`radius = 19 px`, amber rim), `WeatherForecastChip` is a `6 px` rounded square button, and `SpeedChip` is another `6 px` rounded square. The `GoalOverlay` drawer tab hangs flush beneath them across the gaps, emphasizing the seam.
2. **Broken semantic grouping:** Time (`Day 1 07:00 Blossom 1/8`) and weather (`WeatherForecastChip` sun/rain icons) are split apart by the power section in the middle.
3. **Horizontal jitter and overlap:** Width depends on string length (`26 / 8` vs `120 / 98`, `Blossom 8/8` vs `Lush 1/8`, optional `Sun %` and `unlinked` count). Adding `2 unlinked` causes `WeatherForecastChip` and `SpeedChip` to crowd and clip in the live capture.
4. **Competing hierarchy:** Power (`18 px` bold) sits inside the same continuous pill as the clock (`18 px` bold), visually competing for first glance.
5. **Co-op viewport squeeze:** A single wide chained strip with companions is wider than necessary in split-screen viewports (640 px–800 px wide per player).

## Design principles & constraints

Every alternative is evaluated against these criteria:

| Principle | Target |
| --- | --- |
| **Group by meaning** | World state (day, clock, season, 3-day forecast) together; base state (power made/used, battery bar, solar/unlinked alerts) separate. Speed chip is clearly attached to clock/world control. |
| **Visual hierarchy** | 1st: Clock (`18 px`, bold, high contrast) · 2nd: Power ratio & battery (`16–18 px` / coral on short) · 3rd: Season, forecast icons, speed indicator (`12–15 px`, muted/secondary). |
| **Stable positions & widths** | Fixed minimum/reserved slot widths so ticking numbers (`07:00` → `23:59`, `8` → `120`), season swaps (`Lush 1/8` → `Blossom 8/8`), and optional alerts (`Sun 80%`, `2 unlinked`) never shift neighbouring clusters. |
| **Colour never the only signal** | Low power uses **slashed bolt icon + warning triangle + coral border + broken-link icon + text** (`2 unlinked`), never coral colour alone. |
| **Safe margins & minimal height** | `10 px` top margin, `16 px` side clearance from `AlertStrip` (left) and `H help / L log` + chips column (#606, right). Keep bar height `≤ 40 px` (Option B allows a slight arc peak if clearly justified). |
| **Style consistency** | `MenuTheme` sunrise-orbit palette: translucent indigo/teal glass (`#0f1229` → `#0a1f29`), `1 px` hairline border (`SUN #ffb861` / `CORAL #ff7a6b` / `TEAL #52dbc7`), soft drop shadow, clean sans-serif typography. |
| **Adjacent HUD harmony** | Clean visual breathing room above `GoalOverlay` (no glued drawer spanning mismatched corners), clear of `AlertStrip` (left) and Log/event chips (#606, right). |
| **Co-op per viewport** | Must fit comfortably in a half-width viewport (`640 px` at `1280x720`, `800 px` at `1600x900`) without clipping or covering the right-hand badge. |

---

## Option A — Separate aligned clusters *(Recommended)*

Two matching rounded-glass pills (`38 px` tall, `12 px` corner radius, identical vertical baseline at `y = 10 px`) separated by a deliberate `14 px` negative-space gap centred on the viewport:

- **Left cluster (World State):** Sun icon · **Day 1** (`18 px` amber) · **07:00** (`18 px` crisp white) · `Blossom 1/8` (`12 px` teal) · subtle vertical rule · 3-day forecast icons (clear / rain / storm, fixed 3 × `22 px` slots) · `1x` speed pill tucked neatly on the outer right edge of the cluster with matching `12 px` height and border weight (no boxy mismatch).
- **Right cluster (Base State):** Bolt icon (becomes **slashed bolt** on short) · **26 / 8** (`18 px`, reserved 3-digit width) · battery bar (`84 × 8 px` with **warning triangle** when low) · `22 / 600` (`12 px` dim, reserved 4-digit width). Optional `Sun %` and `2 unlinked` appear in a compact **reserved slot or quiet sub-chip** right below/beside the battery bar with **zero horizontal shift** to the main row.
- **GoalOverlay:** Floats centred `6 px` below the pair as its own crisp matching pill (`10 px` radius), no longer awkwardly glued across seams.

![Option A: separate aligned clusters](607-top-hud-a.jpg)

### Recommended Option A — State mockups

- **Low-power & unlinked state:** Slashed bolt, coral rim on the **Base State** cluster only (World State stays calm amber), warning triangle beside the depleted battery bar, `4 / 20`, `60 / 600`, broken-link icon + `2 unlinked` sub-chip cleanly tucked under the power cluster without shifting the left cluster or clipping `0x`.

![Option A: low-power state](607-top-hud-a-low-power.jpg)

- **Long season / forecast text state:** Longest season (`Blossom 8/8`), 3-digit day (`Day 128 23:59`), 3-digit power (`120 / 98`), full battery (`600 / 600`), `Sun 80%`, and 3 active weather forecast icons (dust storm, rain, meteor shower) all fit cleanly within fixed widths at `1600x900` and stay clear of `H help L log` and `AlertStrip`.

![Option A: long-text state](607-top-hud-a-long-text.jpg)

---

## Option B — Time-of-day arc / sun-path strip + compact power chip

A stylized horizon-arc strip inspired directly by `MenuTheme`'s sunrise-orbit aesthetic:

- **Centre world strip:** Subtle curved indigo glass arc showing the sun moving along its day/night orbit path from dawn (`05:00`) to dusk (`20:00`). Below the curve sit **Day 1 · 07:00** (strong primary anchor), `Blossom 1/8`, compact 3-day forecast icons, and `1x` speed tag.
- **Compact power chip:** Separate smaller glass pill to the right (`bolt + 26 / 8 + slim battery bar`), turning coral with slashed bolt and warning triangle when short.

![Option B: time-of-day arc / sun-path strip](607-top-hud-b.jpg)

*Trade-off:* Strongest thematic flair and immediate visual read of remaining daylight, but the arc pushes total top height to `~54–60 px`, reducing headroom above `GoalOverlay` and tightening vertical play space at `1280x720` and in split-screen co-op.

---

## Option C — Compact single status strip (three equal-weight slots)

One unified low-profile rounded glass bar (`38 px` tall, `12 px` radius) divided internally by two subtle vertical hairlines into **three equal-width fixed slots**:

1. **Slot 1 (Time):** Sun icon · `Day 1` · `07:00` · `Blossom 1/8` · `1x`
2. **Slot 2 (Power):** Bolt icon · `26 / 8` · battery bar · `22 / 600`
3. **Slot 3 (Forecast):** 3-day weather icons with tiny day labels (`D1`, `D2`, `D3`)

![Option C: compact single status strip](607-top-hud-c.jpg)

*Trade-off:* Very tidy outline, zero seams between `TopBar` and `WeatherForecastChip`, and rock-solid fixed width. However, equal-width slots give the 3-day forecast icons the same visual weight as the clock and power grid (flattening hierarchy), separate forecast from time across the power slot, and keep a single long horizontal bar at the top edge.

---

## Comparison & Recommendation

| Criterion | Current | A: Aligned clusters | B: Sun-path arc | C: 3-slot single strip |
| --- | --- | --- | --- | --- |
| Group by meaning | Weak (power splits time & weather) | **Strong** (World \| Base) | **Strong** (Orbit \| Power) | Weak (power splits time & forecast) |
| Visual hierarchy | Flat (clock ≈ power) | **Clear** (Clock > Power > Forecast) | **Clear** (Clock/arc > Power) | Flat (3 equal slots) |
| Fixed widths / no jitter | Fails (`2 unlinked` clips chip) | **Pass** (reserved slots + sub-chip) | Moderate | **Pass** (fixed 3 slots) |
| Non-colour low-power signal | Partial (overlaps) | **Pass** (slash + triangle + icon + text) | **Pass** | **Pass** |
| Height & playfield clearance | `38 px` + glued drawer | **`38 px`** + clean `6 px` gap | `~56 px` (arc bulge) | `38 px` + clean `6 px` gap |
| Co-op half-viewport fit | Tight / clips | **Good** (compact dual pills) | Tight (wide arc + chip) | Good |
| Style fit (`MenuTheme`) | Mismatched corners | **Unified** (`12 px` glass) | **Signature** sunrise-orbit | Unified (`12 px` glass) |

**Recommendation: Option A (Separate aligned clusters).** It directly solves the owner's feedback ("awkwardly connected... does not look natural") by giving world state and base state clear visual breathing room with matching geometry, fixes the `2 unlinked` overlap bug structurally via fixed widths and a quiet power sub-chip, keeps height at `38 px`, and scales cleanly down to `1280x720` and co-op split viewports.

## Image generators used

All five images were generated in **one continuous Gemini `image-generator` (Nano Banana) session** seeded with the live Godot 4.8 reference capture (`ref_1600x900.png`, plus `ref_low_power_1600x900.png` for the low-power state). No fallback generator was needed.

| File | Generator | Session | Notes |
| --- | --- | --- | --- |
| `607-top-hud-a.jpg` | Gemini `image-generator` (Nano Banana) | Session 1, turn 1 | Normal state (Option A, recommended) |
| `607-top-hud-a-low-power.jpg` | Gemini `image-generator` (Nano Banana) | Session 1, turn 2 | Low-power & unlinked state (`4 / 20`, `60 / 600`, `2 unlinked`, `0x`, alerts) |
| `607-top-hud-a-long-text.jpg` | Gemini `image-generator` (Nano Banana) | Session 1, turn 3 | Long season/day/forecast state (`Day 128 23:59`, `Blossom 8/8`, `120 / 98`, `600 / 600`, `Sun 80%`) |
| `607-top-hud-b.jpg` | Gemini `image-generator` (Nano Banana) | Session 1, turn 4 | Arc / sun-path alternative (Option B) |
| `607-top-hud-c.jpg` | Gemini `image-generator` (Nano Banana) | Session 1, turn 5 | 3-slot compact single strip alternative (Option C) |

## Known mockup differences

Checked every generated image at full resolution against this spec — **zero garbled or misspelled text** across all five mockups:

1. **Battery fill proportion (`a`, `b`, `c`):** The teal fill bar visually reads ~25% rather than exact `22 / 600` (3.7%). Implementation should keep exact ratio fill with the existing `maxf(BAR_H, BAR_W * battery_k)` floor.
2. **Goal toast fill style (all five):** Rendered as dark indigo-glass with amber text instead of the current solid amber banner fill, illustrating a unified glass look. Step 2 can preserve the solid amber toast fill or adopt the dark-glass style per owner preference.
3. **Slot width ratio (`c`):** Visually, the slots read ~38% / 40% / 22% rather than strict geometric 33% / 33% / 33%, because power data naturally needs more horizontal space than three forecast icons.
4. **Arc height impact (`b`):** The sun-path arc pushes the detached `Goal done` pill noticeably lower toward the silo/drone hub compared to Options A and C.
5. **Fixed-width enforcement (`a` vs `a-long-text`):** In the mockup, the left World State cluster grows slightly for `Day 128 23:59 Blossom 8/8`. In Step 2 code, both clusters must reserve fixed widths sized for worst-case strings (`Day 999`, `23:59`, `Blossom 8/8`, `999 / 999`, `9999 / 9999`) so positions never shift.
