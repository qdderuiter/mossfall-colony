# Machines

Powered, stocked machines run. A smelter shows the material it makes as a world-space badge; a drill has no badge and shows a deposit label.

## Sub-features

- `running-badge` each running smelter shows its output badge (`iron_plate`, `copper_wire`, `glass`, `gold_bar`).
- `unlinked-marker` a machine with no power link shows its status lamp, and the HUD chip counts it.
- `drill-full` a full drill lights its beacon and shows "Output full".
- `restock` a Mk2 drone hub keeps machines stocked from storage.

## How to get to it (user POV)

- Build a smelter, link power (solar, battery, burner generator), load ore with F, watch it work.

## Driving it with verify.ps1

- **Running badges.** `-ShotArgs "seed=42 colony=1 running=4 zoom=1.0"`. The PNG shows four badged smelters in a row left of the base. At the default zoom 1.25 the fourth is off screen.
- **Unlinked.** `-ShotArgs "seed=42 unlinked=1"`. A smelter with a plug marker beside its status lamp, and the HUD power chip reads `1 unlinked`. The plug model is added by the harness; the game's own signals are the lamp and the HUD count (a machine with a lamp shows no status tag).
- **Full drill.** `-ShotArgs "seed=42 demo=1 drill_full=1 face_drill=1 frames=10"`. A faint (fading in) bottom card reads `Drill (Iron ore, normal x1.0): 20/20  FULL`, the prompt reads `[Space] Take`, and the drill's beacon is lit.
- **Drone hub Mk2.** `-ShotArgs "seed=42 restock=smelter frames=230"`. Drones with coloured cargo fly from the silo past the blue hub to three empty smelters; the prompt ends in `[Q] Stop restock`. `restock=upgrade` shows the green Mk2 ghost on a plain hub with `Upgrade: keeps drones and settings`.
- **Logic.** `verify.ps1 -Cmd tests -Areas power,drill,output_icons,drones,drone_restock`.

## Gotchas

- `colony=1` builds the base with a staging helper, not by playing. It proves rendering and badges, not the build flow.
- `running=N` needs `colony=1`.
- `drill_full=1` with the default `frames=90` captures `0/20`: the demo drone hub hauls the output away first. Use `frames=10`.
