# Machines

Powered, stocked machines run. A smelter shows the material it makes as a world-space badge; a drill has no badge and shows a deposit label. A stopped machine or drill, or a drone hub with nowhere to deliver, shows a warning sign (bolt, item or crate). Facing a machine, drill, hub or crate shows a small tag with `[Space] Open` or `Take`, and `Space` opens its panel.

## Sub-features

- `running-badge` each running smelter shows its output badge (`iron_plate`, `copper_wire`, `glass`, `gold_bar`).
- `unlinked-marker` a machine with no power link shows a bolt warning sign, and the HUD counts it.
- `drill-full` a full drill's panel reads `Full, take the ore` (the bolt wins while unpowered).
- `restock` a Mk2 drone hub keeps machines stocked from storage.
- `panels` machine and recipe screen, drill, drone hub, crate or silo.

## How to get to it (user POV)

- Build a smelter, run a Power cable to it from a generator or the crash pod (or from a pole on such a network), load ore with F or from the panel, watch it work.

## Driving it with verify.ps1

- **Running badges.** `-ShotArgs "seed=42 colony=1 running=4 zoom=1.0"`. The PNG shows four badged smelters in a row left of the base. At the default zoom 1.25 the fourth is off screen.
- **Unlinked.** `-ShotArgs "seed=42 unlinked=1"`. A smelter with a bolt warning sign and a plug marker, and the HUD reads `1 unlinked`. The plug model is added by the harness; the game's own signals are the sign and the HUD count.
- **Full drill.** `-ShotArgs "seed=42 demo=1 drill_full=1 face_drill=1 frames=10"`. A tag over the drill reads 20 iron ore and `[Space] Take`, under a bolt sign and `No power link`: the demo base has no cables, so the HUD also reads `3 unlinked`.
- **Drone hub Mk2.** `-ShotArgs "seed=42 restock=smelter frames=230"`. Drones with coloured cargo fly from the silo past the blue hub to three empty smelters; the faced smelter's tag reads `[Space] Open`. Restock is the `Refill by drone` switch in the panel (Q still toggles it). `restock=upgrade` shows the green Mk2 ghost on a plain hub with `Upgrade: keeps drones and settings`.
- **Stopped base.** `-ShotArgs "seed=42 stopped_base=1"`. Warning signs on the stopped drill and smelters, a `[Space] Open` tag on the faced one.
- **Bottleneck view (#917).** `-ShotArgs "seed=42 stopped_base=1 bottlenecks=1"`. Press O: the signs reach the whole colony, and a full output has a blue crate in place of the amber triangle. It covers machines, drills, vein extractors, shore pumps, burner generators, the signal spire and drone hubs.
- **Running tag.** `-ShotArgs "seed=42 demo=1 machine_tag=running"`. A timer, the ready count and `[Space] Open` over the machine (`stopped`, `full`, `done` are the other states).
- **Machine panel.** `-ShotArgs "seed=42 demo=1 machine_panel=1"`. A `Smelter` panel with Load, Take, Change, Clear, Overdrive, Refill by drone, Crystal slot, Remove and Close (`empty`, `recipes`, `machine=fabricator`).
- **Drill panel.** `-ShotArgs "seed=42 demo=1 face_drill=1 drill_panel=1"`. Take, Upgrade to Drill Mk2, Remove, Close.
- **Hub panel.** `-ShotArgs "seed=42 hub=full hub_panel=1"`. `Nothing to do, storage nearby is full`, Upgrade to Drone hub Mk2, and a crate sign over the hub.
- **Crate or silo panel.** `-ShotArgs "seed=42 demo=1 crate_panel=open"` (`crate_panel=face` for its tag, `crate_id=silo ui_scale=1.25` for the 24 slots at 1280x720). Stacks, Store matching, Store all, Take all, priority, filters, icon, Rename.
- **Crash pod (#1179).** `-ShotArgs "seed=42 zoom=2.0 pod=face"` for its contents and tag, `pod=open` for its panel.
- **Logic.** `verify.ps1 -Cmd tests -Areas power,drill,output_icons,drones,drone_restock,building_panel,drill_panel,hub_panel,storage_panel,upgrade_card`.

## Gotchas

- `colony=1` builds the base with a staging helper, not by playing. It proves rendering and badges, not the build flow.
- `running=N` needs `colony=1`.
- `drill_full=1` with the default `frames=90` captures `0/20`: the demo drone hub hauls the output away first. Use `frames=10`.
