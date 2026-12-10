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
| `scripts/player/` | Player character, colonist sprite and its recolor shader |
| `assets/characters/` | Rendered colonist sprite sheets (color + recolor mask) |
| `tools/blender/` | Blender script that models and renders the colonist |
| `scripts/buildings/` | Crate, smelter, drill, drone hub and drones |
| `scripts/ui/` | HUD, and `menu/` for the menu screens (theme, animated space background) |
| `tests/` | Automated checks and a screenshot tool |

The colonist is rendered in Blender; the rest of the art is still placeholder, painted in code.

## Colonist art

`tools/blender/colonist_sprites.py` builds the space-suited colonist from primitives and renders it
from the game camera: 8 directions, an idle frame and an 8-frame walk cycle. Suit, visor and trim are
rendered in grey and recolored in game from a mask sheet, so every preset (and later custom colors)
uses the same art. To re-render, open Blender and in the Python console run:

```
g = {}; exec(open(r"<repo>/tools/blender/colonist_sprites.py").read(), g)
g["build"]()
for d in range(8): g["render_direction"](d, r"<out>/frames")
```

then pack the frames into `assets/characters/colonist_color.png` and `colonist_mask.png`
(9 columns x 8 rows of 256 px cells, rows = directions) with `tools/blender/pack_sheets.py`.

## Tests

```
godot --headless --path . res://tests/test_runner.tscn --fixed-fps 60
```
