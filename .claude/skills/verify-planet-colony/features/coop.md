# Co-op

One computer is one player. Friends join online or on the LAN from their own computer.

## Sub-features

- `solo` a second gamepad and the arrow keys add nobody.
- `pad-drop` the reconnect banner and the pause when the gamepad disconnects.
- `friend` a remote player's own bag, names over heads and the edge arrow to a partner out of view.

## How to get to it (user POV)

- Main menu: `Multiplayer`, then host a new or saved colony, or join one from the list or by address. Its menu capture is `scene=multi` in [menus.md](menus.md). A joined client can't choose the charter, and live tuning is off in co-op.

## Driving it with verify.ps1

- **Logic.** `verify.ps1 -Cmd tests -Areas coop,net_session,four_players,lan_beacon,mover_stream,prediction,building_stream,world_events,section_stream,requests`.

## Gotchas

- No screenshot argument seats a friend. `net_session` and `requests` drive real client processes.
