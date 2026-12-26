# Mossfall Colony verification map

The maintained source for verifying user-facing behavior. Read this index, then the feature file for the recipe. Every recipe runs through `../verify.ps1` (see `../SKILL.md`), from the repo root.

Status: each feature was driven live and the PNGs read on 2026-12-26 (seed 42); not every variant arg was captured. Every listed test area passed except `place_stroke`, which misses its wall-clock limit on the owner's PC ([build-placement.md](build-placement.md)).

## Baseline preconditions

- `verify.ps1 -Cmd doctor` shows Godot 4.8 and a free `general` lane.
- Use `seed=42` and the default zoom (1.25) unless the recipe says otherwise.
- The harness boots `scenes/main.tscn` directly, so it skips the main menu and character select (see `menus`, which uses `tests/menu_screenshot.tscn`).

## Driving conventions

- `-ShotArgs` is one quoted string of space-separated `key=value` pairs.
- Prefer real-input args (`mine=`, `walk=`) over staging args (`fish=1`, `demo=1`, `colony=1`) when the claim is about player behavior.
- Open the PNG and read the visible state; a PASS only means the file exists and no `SCRIPT ERROR` was logged.

## Proof and skip reporting

- Capture the action and its result in one frame, plus the matching test area for logic.
- Report a recipe that cannot reach its end state with the exact command and the unmet precondition. Do not weaken the recipe.

## Features

| ID | Feature | File |
| --- | --- | --- |
| `mining` | Mine deposits with real `p1_use` input | [mining.md](mining.md) |
| `build-placement` | Build bar and placement ghost | [build-placement.md](build-placement.md) |
| `machines` | Machines, drills, drone hubs, crates: tags, warning signs, panels | [machines.md](machines.md) |
| `fishing` | Cast, bite and catch at a shore | [fishing.md](fishing.md) |
| `minimap-hud` | Corner minimap, goal line and HUD layout | [minimap-hud.md](minimap-hud.md) |
| `menus` | Settings, game options, load, multiplayer and pause menus | [menus.md](menus.md) |
| `coop` | One player per computer, a friend's seat, pad dropout | [coop.md](coop.md) |
| `vehicles` | Rover, depots, haul trucks and roads | [vehicles.md](vehicles.md) |
| `trade` | Trade ship offers at the trade pad | [trade.md](trade.md) |
| `hud-screens` | Goal marker, charter, mail and board cards, help, stats, map, log, recipes, photo mode | [hud-screens.md](hud-screens.md) |
