# Build placement

The build dock (B) lists buildings by group; choosing one shows a placement ghost in front of the player, green when valid, red when blocked.

## Sub-features

- `dock-open` the dock with a group tab (`gather`, `make`, `power`, `base`).
- `ghost-valid` a ghost on open ground.
- `ghost-blocked` a ghost on water (`ghost_bad=1`).
- `ghost-drag` a row of ghosts (`drag=<n>`).
- `cables` pole wires, ground cable and the cable route ghost (`cables=laid|ghost|bad`).

## How to get to it (user POV)

- Press B, switch group with Q/E, pick a card with 1-9 (or player 1's WASD), rotate with R, place with Space. Each player's dock names their own keys: `WASD move · Space place · R rotate · Esc leave` for player 1, `Arrows move · Enter place · End rotate · Backspace leave` for player 2.

## Driving it with verify.ps1

- **Dock.** `-ShotArgs "seed=42 build_menu=1 build_all=1 tab=make"`. The PNG shows the dock with the Make group focused and the Smelter card selected (`need 3 Rock`). Without `build_all=1` the tabs hold fewer cards (`Gather 2  Make 2  Power 3  Base 4`) and the same args still show the Gather cards (Drill, Shore pump).
- **Valid ghost.** `-ShotArgs "seed=42 ghost=smelter"`. The PNG shows a green smelter ghost in front of the player, a tag `Smelter / Rock 15/15  Iron ore 5/5`, and the bottom bar `Placing Smelter  R rotate  Space or click place  X remove  Esc cancel` over a `Cost:` line.
- **Blocked ghost.** `-ShotArgs "seed=42 ghost=smelter ghost_bad=1"`. The ghost is red on a lake and the tag reads `Can't build on water`.
- **Cables.** `-ShotArgs "seed=42 cables=ghost elapsed=200"`. The PNG shows a wire between two poles, a cable with cyan lenses, one with dark lenses (no source), and a green 5-cell route from a smelter to a crate tagged `Power cable / Cable 15/5`. `cables=bad` ends the route on open ground: orange, `End at a building, pole or cable`. Logic: area `cables`.
- **Logic.** `verify.ps1 -Cmd tests -Areas building,build_menu,building_paint,place_stroke,cables`.
- Clicking the dock's `Paint` button (bottom left) is covered by the `build_menu` area; swatches and painting by `building_paint`.

## Gotchas

- The harness stages the ghost and sends no B or Space press. `drag=` and `cables=` do place and pay for pieces, but by calling `place_here()`: use the `building` test area to prove input.
- `rot=<0..3>` sets the ghost rotation; `drag=<n>` is ignored with `ghost_bad=1` and lays a row only for the row pieces (`Buildings.is_draggable`: crate, solar, power_pole, lamp_post, planter); a machine stays one.
- Building ids come from `scripts/core/buildings.gd`; an unknown id raises a `SCRIPT ERROR` and the shot fails.
- `place_stroke` has a wall-clock limit (placing 20 silos, under 16 ms). On 2026-12-23 it measured about 17 ms on the owner's PC with a game window open. Compare with the base revision before blaming a change.
