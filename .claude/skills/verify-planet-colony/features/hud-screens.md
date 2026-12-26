# HUD screens

The goal marker, the charter choice, the mail and board cards, and the full-screen or side panels opened by a key.

## Sub-features

- `goal-marker` an amber diamond and label on the goal's place; an edge arrow with the distance when out of view.
- `charter` the permanent colony choice after the first habitat.
- `rewards` cards over the mailbox and bulletin board.
- `screens` help (H), stats (G), world map (M), colony log (L), recipe book (K), photo mode (F12).
- `tuning` the live tuning panel (F2, debug builds, off in co-op).

## How to get to it (user POV)

- The marker and cards appear by themselves. The charter dialog opens after the first habitat, or from the pause menu. The screens open with their key.

## Driving it with verify.ps1

- **Marker.** `-ShotArgs "seed=42 goals=1"` shows `Iron deposit 0 / 6` on a deposit. `seed=42 fish=1` shows the edge arrow `Rock 12 m`.
- **Charter.** `-ShotArgs "seed=42 demo=1 settlers=3 charter=ask"`. `Choose your colony's charter` with Workshop, Garden, Survey and `Decide later`.
- **Mail and board.** `seed=42` has a parcel card over the mailbox; `gifts=claimed` an envelope; `mailbox=1` opens the letter; `tasks=done` a card over the board.
- **Screens.** `help=1`, `demo=1 stats=items`, `world_map=1`, `log=1`, `recipe_book=1`, `photo=0`, each with `seed=42`.
- **Logic.** `verify.ps1 -Cmd tests -Areas goal_marker,charter,stats,recipe_book,photo_mode,tuning`.

## Gotchas

- These args open the screen directly; they do not prove the key press.
- The tuning panel has no screenshot arg in either harness: prove it with the `tuning` area.
- `away=x,y` only works together with `stored=`; use `at=x,y` to stand elsewhere.
