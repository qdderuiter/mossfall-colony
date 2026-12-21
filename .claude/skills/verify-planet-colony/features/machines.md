# Machines

Powered, stocked machines (smelter, drill) run and show the material they make as a world-space badge.

## Sub-features

- `running-badge` each running smelter shows its output badge (`iron_plate`, `copper_wire`, `glass`, `gold_bar`).
- `unlinked-marker` a machine with no power link shows a plug marker and "No power link".
- `drill-full` a full drill lights its beacon and shows "Output full".

## How to get to it (user POV)

- Build a smelter, link power (solar, battery, burner generator), load ore with F, watch it work.

## Driving it with verify.ps1

- **Running badges.** `-ShotArgs "seed=42 colony=1 running=4 zoom=1.25"`. The PNG shows badged smelters in a row left of the base: orange disc, glass and gold bar badges.
- **Unlinked.** `-ShotArgs "seed=42 unlinked=1"`. A smelter with a plug marker beside its status lamp, and the HUD power chip reads `1 unlinked`.
- **Full drill.** `-ShotArgs "seed=42 demo=1 drill_full=1 face_drill=1 frames=10"`. The bottom card reads `Drill (Iron ore, normal x1.0): 20/20  FULL`, the prompt reads `[Space] Take`, and the drill's beacon is lit.
- **Logic.** `verify.ps1 -Cmd tests -Areas power,drill,output_icons`.

## Gotchas

- `colony=1` builds the base with a staging helper, not by playing. It proves rendering and badges, not the build flow.
- `running=N` needs `colony=1`.
- **Open gap:** `colony=1 running=4` at seed 42 shows three badged smelters, not four. The cause is not investigated (the fourth grid cell may be blocked by the base layout); `place_running_machines` is in `tests/screenshot.gd`. Do not claim four until it is explained.
- `drill_full=1` with the default `frames=90` captures `0/20`: the demo drone hub hauls the output away first. Use `frames=10`.
