# Minimap and HUD

The corner minimap shows the island with the player, pod, buildings and pins; the top HUD shows day, time, power and the goal card.

## Sub-features

- `minimap-corner` minimap bottom-right, clear of the goal card and alert strip at 1600x900.
- `hud-top` day/time, power, weather, goal card.

## How to get to it (user POV)

- Visible from the moment the game starts.

## Driving it with verify.ps1

- **Default view.** `-ShotArgs "seed=42"`. The PNG shows the minimap bottom-right with a white player dot, `Day 1 07:01`, the goal card and the hotbar.
- **Clean vs HUD.** `-ShotArgs "seed=42 colony=1 clean=both"` writes `<name>.png` (HUD on) and `<name>_clean.png` (HUD hidden) in the same evidence folder.
- **Logic.** `verify.ps1 -Cmd tests -Areas minimap,hud`. Expect the `minimap clears goal line at 1600x900` ok lines and `ALL PASSED`.

## Gotchas

- Layout checks are at 1600x900 only; other resolutions are not covered.
- Software-rendered (CI) captures differ in lighting; compare only runs on the same machine.
