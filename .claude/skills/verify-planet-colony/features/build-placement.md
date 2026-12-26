# Build placement

The build bar (B) replaces the bag bar: group buttons, then the open group's buildings in item slots, with a card over the selected one. Choosing one shows a placement ghost in front of the player, green when valid, red when blocked. The bar stays while placing what was picked in it.

## Sub-features

- `bar-open` the bar with a group button (`gather`, `make`, `power`, `base`, then Paint).
- `ghost-valid` a ghost on open ground.
- `ghost-blocked` a ghost on water (`ghost_bad=1`).
- `ghost-drag` a row of ghosts (`drag=<n>`).
- `cables` pole wires, ground cable and the cable route ghost (`cables=laid|ghost|bad`).
- `copy-paste` Shift-drag copies a layout, V or Ctrl+V pastes it; C (with the mouse over a building) places another of it.

## How to get to it (user POV)

- Press B, switch group with Q/E, pick with 1-9, a click, or WASD and Space, rotate with R, place with Space. Esc goes back to the bar, Esc again closes it. Placing from the hotbar shows no bar. The card draws key caps for the bound keys (`Q E` group, `Space` pick, `Esc` close). A building that an open goal asks for is listed even while locked.

## Driving it with verify.ps1

- **Bar.** `-ShotArgs "seed=42 build_menu=1 build_all=1 tab=make"`. The PNG shows the bar with the Make group open and the Smelter card over its slot. `build_paint=1` opens the Paint group and `build_place=smelter` holds a ghost with the bar open.
- **Valid ghost.** `-ShotArgs "seed=42 ghost=smelter"`. The PNG shows a green smelter ghost in front of the player, a tag `Smelter / No power: run a cable to it from a generator or the crash pod / Rock 15/15  Iron ore 5/5`, and the bottom bar `Placing Smelter  R rotate  Space or click place  X remove  Esc cancel` over a `Cost:` line.
- **Blocked ghost.** `-ShotArgs "seed=42 ghost=smelter ghost_bad=1"`. The ghost is red on a lake and the tag reads `Can't build on water`.
- **Cables.** `-ShotArgs "seed=42 cables=ghost elapsed=200"`. The PNG shows a wire between two poles, a cable with cyan lenses, one with dark lenses (no source), and a green 5-cell route from a smelter to a crate tagged `Power cable / Cable 15/5`. `cables=bad` ends the route on open ground: orange, `End at a building, pole or cable`. Logic: area `cables`. `cables=turbine speed=1` holds a cable from a pole to the free cell behind a wind turbine, which lights up green; `cables=turbine_laid` lays it.
- **Paste.** `-ShotArgs "seed=42 demo=1 paste=1"` sends a real Shift+drag and Ctrl+V. The PNG shows green and red ghosts, a `Paste 3 of 7` tag, the toast `Copied 7 buildings, V pastes them` and the bar `Pasting 7 buildings  R turn  Space or click place  Esc cancel`.
- **Logic.** `verify.ps1 -Cmd tests -Areas building,build_menu,building_paint,place_stroke,cables,blueprint`.
- Paint by keys and placing from the bar are covered by the `build_menu` area; painting by `building_paint`.

## Gotchas

- The harness stages the ghost and sends no B or Space press. `drag=` and `cables=` do place and pay for pieces, but by calling `place_here()`: use the `building` test area to prove input.
- `rot=<0..3>` sets the ghost rotation; `drag=<n>` is ignored with `ghost_bad=1` and lays a row only for the row pieces (`Buildings.is_draggable`: crate, solar, power_pole, road, lamp_post, planter); a machine stays one.
- Building ids come from `scripts/core/buildings.gd`; an unknown id raises a `SCRIPT ERROR` and the shot fails.
- `place_stroke` has a wall-clock limit (20 placements each of smelter, drill, fabricator and silo; the second-worst frame under 16 ms). On 2026-12-23 it measured about 17 ms on the owner's PC with a game window open, and on 2026-12-26 19 to 23 ms in the retry, on plain `main`. Compare with the base revision before blaming a change.
