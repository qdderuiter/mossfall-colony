# Planet Colony Survivor

A cozy 2D colony sim prototype made with **Godot 4.7**. You crash-land on a lush alien planet, mine resources and build a colony.

Design doc: https://claude.ai/artifact/M5513nLdChUeEf4Zft76mi

## Play it

1. Open Godot 4.7.
2. Click **Import**, pick `project.godot` in this folder, then **Import & Edit**.
3. Press **F5** (or the play button) to run. The game opens on the main menu: pick **Single player**, choose a colonist, then **Launch**.

## Controls

| Action | Player 1 | Player 2 (later) |
| --- | --- | --- |
| Move | WASD or gamepad 1 stick | Arrow keys or gamepad 2 stick |
| Mine / collect water / use building | Space or E, or gamepad A (hold) | Enter, or gamepad A (hold) |
| Build mode on/off | B, or gamepad Y | Numpad 0, or gamepad Y |
| Switch building | Q / R, or gamepad bumpers | Page Up / Page Down |
| Place building | Space (in build mode) | Enter (in build mode) |
| Remove building (full refund) | X (in build mode), or gamepad X | Delete |
| Pause / slower / faster | P / [ or - / ] or = | same keys |

## Project layout

| Path | What it is |
| --- | --- |
| `scenes/menu/` | Main menu (start screen) and character select |
| `scenes/main.tscn` | The game scene |
| `scripts/core/` | Items, input setup, inventory |
| `scripts/world/` | Map generator, map builder, item pickups |
| `scripts/player/` | Player character |
| `scripts/buildings/` | Crash pod, crate, smelter, drill, drone hub and drones, solar panel, battery, oxygen generator |
| `scripts/ui/` | HUD, and `menu/` for the menu screens (theme, animated space background) |
| `tests/` | Automated checks and a screenshot tool |

## Survival basics

- **Oxygen:** your tank lasts 150 game seconds. It refills next to the crash pod or an oxygen generator. Run dry and you slow down; after 60 more seconds you pass out, lose what you carry and wake at the pod.
- **Power:** the pod makes 6, solar panels up to 8 each in daylight. Batteries store the surplus for the night. Machines slow down when power runs short.
- **Day and night:** a day lasts 10 minutes at 1x.

All art is placeholder, painted in code. It will be replaced with Blender renders.

## Tests

```
godot --headless --path . res://tests/test_runner.tscn --fixed-fps 60
```
