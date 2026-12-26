# Minimap and HUD

The corner minimap shows the island with the player, pod, buildings and pins; the status block on top of it shows day, time, season, forecast, speed and power, and the goal line sits top left (a click or J opens the hint and the chapter's goals).

## Sub-features

- `minimap-corner` minimap bottom-right, clear of the goal line and alert strip at 1600x900.
- `hud-status` status block (day/time, season, forecast, speed, power, battery, unlinked and sun row with `alerts_demo=1`) and the goal line (`line=open`, `line=folded`).
- `pause-banner` and `pinned-recipes`.
- Clicking the minimap is covered only by the `minimap` test area.

## How to get to it (user POV)

- Visible from the moment the game starts.

## Driving it with verify.ps1

- **Default view.** `-ShotArgs "seed=42"`. The PNG shows the minimap bottom-right with a white player dot, `Day 1 07:00`, `Blossom 1/8`, the `1x` chip, the goal line and the inventory bar. The quick-build hotbar stays hidden until something has been built.
- **Paused with pins.** `-ShotArgs "seed=42 paused=1 pins=iron_plate,glass,circuit hint_size=large pause_banner=Storm_in_12_h"`. A `GAME PAUSED` / `Press P to resume` card, a `Paused: Storm in 12 h  Space to resume` banner, a `Pinned recipes (3/3)` panel top right and a `0x` speed chip.
- **Clean vs HUD.** `-ShotArgs "seed=42 colony=1 clean=both"` writes `<name>.png` (HUD on) and `<name>_clean.png` (HUD hidden) in the same evidence folder.
- **Logic.** `verify.ps1 -Cmd tests -Areas minimap,hud,pause,pinned_recipes`. Expect the `minimap clears goal line at 1600x900` ok lines and `ALL PASSED`.

## Gotchas

- Captures are 1600x900. The `hud` area also checks 1280x720, split views and 1920x1080 at 80-150% UI scale; the minimap clearance lines are 1600x900 only.
- Software-rendered (CI) captures differ in lighting; compare only runs on the same machine.
