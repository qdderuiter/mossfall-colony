# Planet Colony Survivor verification map

The maintained source for verifying user-facing behavior. Read this index, then the feature file for the recipe. Every recipe runs through `../verify.ps1` (see `../SKILL.md`), from the repo root.

Status: every recipe below was driven live and its PNG read on 2026-12-21 (revision 91d725f, seed 42), and every listed test area passed. One harness gap is open: `running=4` shows three smelters (see `machines`).

## Baseline preconditions

- `verify.ps1 -Cmd doctor` shows Godot 4.8 and a free `general` lane.
- Use `seed=42` and the default zoom (1.25) unless the recipe says otherwise.
- The harness boots `scenes/main.tscn` directly, so it skips the main menu and character select (`tests/menu_screenshot.tscn` covers those; not wrapped by `verify.ps1`).

## Driving conventions

- `-ShotArgs` is one quoted string of space-separated `key=value` pairs.
- Prefer real-input args (`mine=`, `walk=`, `fish=1`) over staging args (`demo=1`, `colony=1`) when the claim is about player behavior.
- Open the PNG and read the visible state; a PASS only means the file exists and no `SCRIPT ERROR` was logged.

## Proof and skip reporting

- Capture the action and its result in one frame, plus the matching test area for logic.
- Report a recipe that cannot reach its end state with the exact command and the unmet precondition. Do not weaken the recipe.

## Features

| ID | Feature | File |
| --- | --- | --- |
| `mining` | Mine deposits with real `p1_use` input | [mining.md](mining.md) |
| `build-placement` | Build dock and placement ghost | [build-placement.md](build-placement.md) |
| `machines` | Powered machines running with output badges | [machines.md](machines.md) |
| `fishing` | Cast, bite and catch at a shore | [fishing.md](fishing.md) |
| `minimap-hud` | Corner minimap and HUD layout | [minimap-hud.md](minimap-hud.md) |
