# Menus

Settings, new-game options, load slots, co-op, multiplayer and the in-game pause menu.

## Sub-features

- `settings` Video, Audio, Controls and Gameplay tabs.
- `tutorial` the offer to someone who has not played yet, and the level itself.
- `options` rule presets and world seed before launch.
- `load` autosave and three slots.
- `co-op` host new, host saved, join by address, same screen.
- `multiplayer` host new or saved for Steam friends; only with the GodotSteam plug-in.
- `pause` resume, save, load, photo mode, settings, join player 2, quit, plus work, banner and tips.

## How to get to it (user POV)

- Main menu for settings, load (shown once a save exists), co-op, multiplayer, and new game (the tutorial offer if no save has a minute of play, then character select, then options). Esc in game for the pause menu; `Join player 2` is there only in a Same screen run.

## Driving it with verify.ps1

- **Pause menu.** `-ShotArgs "seed=42 pause=1"`. A `COLONY ON HOLD` panel with the colony summary card (`GAME MENU` online).
- **In-game settings.** `-ShotArgs "seed=42 pause=1 settings_tab=2"` shows the Controls tab (`0` to `3`: Video, Audio, Controls, Gameplay).
- **Tutorial.** `-ShotArgs "tutorial=2 mine=right frames=200"` plays step 2 with real mining; `tutorial=4 build_menu=1 focus=crate`, `tutorial=done`, and `pad=1` for gamepad texts. The offer is the main menu scene `tutorial_offer`, without `saves=1` (fake saves count as played). Test area `tutorial`. `focus=crate` highlights Garden plot in Make, not the crate, so do not read that capture as the crate being picked.
- **Main menu screens.** `verify.ps1` does not wrap these. From the repo root, with `scene=settings`, `options`, `load`, `coop`, `multi` (stand-in Steam), `menu_steam`, `same_screen`, `menu`, `characters`, `pause`, `loading` or `tutorial_offer`. It prints no `RESULT` line, so check that the PNG exists and the log has no `SCRIPT ERROR`:
  `powershell -NoProfile -File tools/local-compute.ps1 -Label menu -ImportFirst -Exe godot -ArgList "--path . --resolution 1600x900 --fixed-fps 60 res://tests/menu_screenshot.tscn -- scene=settings out=C:/path/menu.png"`
- **Logic.** `verify.ps1 -Cmd tests -Areas menus,save,pause`.

## Gotchas

- Set `APPDATA` to a scratch folder first: the menu harness is a separate scene and settings are read from `user://`. Keep the path short (`$env:TEMP\pcs-menu`): a deep one makes Godot log `Unable to create shader cache directory`.
- `scene=load` writes two fake saves into `user://shot_saves` and deletes them afterwards.
