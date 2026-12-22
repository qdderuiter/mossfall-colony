# Menus

Settings, new-game options, load slots and the in-game pause menu.

## Sub-features

- `settings` Video, Audio, Controls and Gameplay tabs.
- `options` rule presets and world seed before launch.
- `load` autosave and three slots.
- `pause` resume, save, load, settings, join player 2, quit.

## How to get to it (user POV)

- Main menu for settings, new game and load. Esc in game for the pause menu.

## Driving it with verify.ps1

- **Pause menu.** `-ShotArgs "seed=42 pause=1"`. A `COLONY ON HOLD` panel with the colony summary card.
- **Main menu screens.** `verify.ps1` does not wrap these. From the repo root, with `scene=settings`, `options` or `load`:
  `powershell -NoProfile -File tools/local-compute.ps1 -Label menu -ImportFirst -Exe godot -ArgList "--path . --resolution 1600x900 --fixed-fps 60 res://tests/menu_screenshot.tscn -- scene=settings out=C:/path/menu.png"`
- **Logic.** `verify.ps1 -Cmd tests -Areas menus,save,pause`.

## Gotchas

- Set `APPDATA` to a scratch folder first: the menu harness is a separate scene and settings are read from `user://`.
- `scene=load` writes two fake saves into `user://shot_saves`.
