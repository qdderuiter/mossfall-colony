# Local co-op

A second player joins from the pause menu and shares the screen, only in a run opened from Multiplayer, Same screen.

## Sub-features

- `two-players` both players, names and inventory bars.
- `far-apart` an edge arrow points to the other player.

## How to get to it (user POV)

- Main menu: `Multiplayer`, `Same screen`, then a new or saved colony. In any other run nobody can join.
- Pause, choose `Join player 2`, pick a character. Or press A on a free gamepad. The arrow keys join from the pause menu only.

## Driving it with verify.ps1

- **Far apart.** `-ShotArgs "seed=42 players=2 coop=far"`. Labels `P1 Nova` and `P2 Kael`, two inventory bars and a blue `P1` arrow at the left edge.
- **Logic.** `verify.ps1 -Cmd tests -Areas coop`.

## Gotchas

- The harness stages the join; it does not use the menu. This capture does not cover online co-op: run `-Areas net_session,four_players,lan_beacon,mover_stream,prediction,building_stream,world_events,section_stream,requests`. Its menu is in [menus.md](menus.md) (`scene=multi`).
