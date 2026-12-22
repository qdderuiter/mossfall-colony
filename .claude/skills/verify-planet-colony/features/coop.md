# Local co-op

A second player joins from the pause menu and shares the screen.

## Sub-features

- `two-players` both players, names and hotbars.
- `far-apart` an edge arrow points to the other player.

## How to get to it (user POV)

- Pause, choose `Join player 2`, pick a character.

## Driving it with verify.ps1

- **Far apart.** `-ShotArgs "seed=42 players=2 coop=far"`. Labels `P1 Nova` and `P2 Kael`, two hotbars and a blue arrow at the left edge.
- **Logic.** `verify.ps1 -Cmd tests -Areas coop`.

## Gotchas

- The harness stages the join; it does not use the menu. Online co-op is covered only by test areas, not by this capture.
