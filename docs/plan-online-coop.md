# Plan: online co-op

Status: proposed (issue #522). Investigated on 2026-12-21 at `7d4feb18`; line numbers refer to that commit. No game code changes with this document. The work is in #587 to #603 (section 7).

## Short version

- **The host runs the colony, the client shows it.** The client sends what its player wants to do, and the host decides. Lockstep is out: the same run at 60 and 30 fps ends with different stock (section 2).
- **It is cheap.** A typical colony costs about 4 kB/s to one client including packet headers, a large one about 8.4 kB/s, and joining takes a 3 kB snapshot (section 3).
- **The work is in the game code, not the network.** `Player` and the HUD assume one keyboard and one main player, and eight UI scripts write to the world or a player directly.
- **ENet first** (local network and direct IP), **Steam later** as a second transport under the same code. No relay server of our own.
- **17 tickets.** Sixteen give online co-op over ENet; Steam is the last one and waits for the owner.

## 1. State inventory

"Event" is a reliable message when something happens. "Stream" is an unreliable position update 20 times a second. "Changed fields" is a comparison twice a second that sends only what differs. "Snapshot" is part of the join message, built from `main.gd:224` `save_data()`. "Recomputed" means the client works it out itself.

| State | Where it lives | On join | While playing |
|---|---|---|---|
| Terrain, water, purity, starting deposits | `WorldGen`, from the seed (`scripts/world/world_gen.gd`) | Seed only; recomputed, checked by a map hash | Never changes |
| Players: position, facing, mining | `scripts/player/player.gd` | Snapshot | Stream; the own colonist is predicted (#598) |
| Players: bag, gear, hotbar | `Inventory`, `Gear` | Snapshot | Event on change |
| Settlers: position, state | `scripts/npc/settler.gd` | **Not in the save**: first stream message | Stream |
| Settlers: name, job, mood, haul route, visitors | `scripts/npc/colony.gd` | Snapshot (`colony`) | Event on change |
| Drones, buddy bots | `scripts/buildings/drone.gd`, `scripts/npc/buddy_bot.gd` | Drones **not in the save**: first stream message | Stream, including what they carry |
| Animals | `scripts/world/fauna.gd:53` (`RefCounted`, not nodes) | Friendship in the snapshot, positions from the stream | Stream; taming is an event |
| Buildings: placed, removed, upgraded, painted | `World.buildings`, `Building.to_save()` | Snapshot | Event |
| Buildings: buffers, recipe, state | same | Snapshot | Changed fields; timers and progress run on locally |
| Power | `scripts/world/power_grid.gd` | Snapshot (`power_stored`) | Supply, demand, stored and ratio per network, twice a second |
| Deposits | `World.hit_deposit` (`world.gd:210`) | Snapshot (`deposits`, differences from the seed) | Event per hit |
| Trees and forestry, forage, finds | `scripts/world/forestry.gd` and the `forage` and `finds` records | Snapshot | Event, with the result of any host roll |
| Pickups on the ground | `scripts/world/pickup.gd` | Snapshot (`pickups`) | Event: appeared (with its pop direction), taken |
| Meteors and craters | `World.spawn_meteor` | Landed ones in the snapshot; a **falling one is not saved** | Event with the salt; the spot follows from seed and salt |
| Weather and seasons | `scripts/core/weather.gd`, `seasons.gd` | Recomputed from seed, clock and the host's `seasons` setting | Recomputed |
| Clock | `scripts/core/game_clock.gd` | Snapshot (`elapsed`) | Elapsed time twice a second; pause and speed are events |
| Goals, daily tasks, letters, medals | `scripts/core/goal_tracker.gd` and records in `World.snapshot()` | Snapshot | Event per changed entry |
| Statistics | `scripts/core/stats.gd` | Snapshot | On request, when the panel opens |
| Alerts | `scripts/core/alerts.gd` | Recomputed from world state | Recomputed |
| Fog of war | `scripts/world/fog.gd`, used only by `tests/core/test_save.gd` | Nothing to send today | If it ships: recomputed from player positions |
| Map pins, camera, open panels, audio | HUD and `GameSettings` | Local to each player | Local |

What this means for the code:

- **The save is almost the join message.** It lacks settler and animal positions, drones and a falling meteor. The first stream message and one event cover those.
- **Some local settings change the simulation.** `adjacent_handoff` and `seasons` (`scripts/core/game_settings.gd`) and the auto-pause options must be the host's for the whole session, without overwriting the client's own settings.
- **Host rolls travel as results.** The tuning crystal (`world.gd:230`), bonus items (`machine.gd:354`), saplings (`forestry.gd:39`) and the pickup pop (`pickup.gd:29`) use random numbers that do not come from the world seed.

## 2. Architecture

**Decision: host-authoritative, on Godot's high-level multiplayer (`MultiplayerAPI`, RPC) with `ENetMultiplayerPeer`.** The host is a normal game with a player in it. The client loads the same scene in *mirror mode*: nothing in it advances the colony (#589).

```
client                                     host
input frame ---- unreliable, 20 Hz ----->  Player slot 2 (as if a gamepad were bound)
request -------- reliable -------------->  checks it, then does it or refuses with a reason
movers    <----- unreliable, 20 Hz ------  positions, facing, flags
buildings <----- reliable, 2 Hz ---------  changed fields, power, clock
events    <----- reliable, at once ------  placed, mined, picked up, goal done, paused
```

### Why not lockstep

Lockstep sends only inputs and needs both machines to compute exactly the same thing. A test ran the same colony (seed 42) several times with the same scripted player and compared the runs every game second.

| Two runs with | Length | Result |
|---|---|---|
| Fixed 60 fps, all random numbers seeded | 120 s | Identical in every category |
| Fixed 60 fps, as the game is today | 120 s | Drones differ from second 31, stores from 33; 128 against 123 iron plates |
| 60 against 30 fps, seeded | 120 s | Stores differ from second 12, drones up to 309 px apart; 137 against 141 iron ore |
| Real frame time, seeded | 45 s | Drones differ from second 2, stores from 19; 45 ore and 42 plates against 43 and 41 |

So the simulation repeats itself only when every frame has the same length. Lockstep would need a fixed-step loop for the whole simulation, every random number seeded and every setting and input in step. Even then, equal floating point on two different processors is unproven; this was one PC. One missed case splits the two worlds for good, where a host-run world corrects itself. Rejected.

### Packed messages, not one synchronizer per object

`MultiplayerSynchronizer` on each mover cost 7.8 kB/s against 3.2 kB/s for one packed message, and carried only the position. Animals are not nodes, so it cannot follow them directly. Spawning also has to be in step: the first synchronizer run showed nothing on the client, because the host created its synchronizers before the client had matching nodes. Use RPC with packed bytes, in one place per kind of state.

### What stands in the way today

- **Input:** `player.gd` reads devices directly: movement through the local camera (`:193`), Shift (`:411`, `:711`, `:771`, `:952`) and the mouse for player 1 only (`:819`). #587 puts one input frame per player in between.
- **One player's menu stops everyone on that machine:** `GameSession.menu_open`, `typing` and `map_open` are static (`player.gd:150`). On the host, that would freeze the remote player too. #596.
- **The HUD belongs to `players[0]`** (`scripts/ui/hud.gd`, 23 `players[0]` references on `7d4feb18`); mailbox and bulletin board react to player 1 only. #597.

### UI that writes to the world directly

Everything else goes through `Player`. These calls need a request to the host (#595):

| Panel | Call |
|---|---|
| `hud.gd:199`, `:208` | `colony.accept_visitor()`, `colony.wait_visitor()` |
| `work_panel.gd:107`, `:192`, `:193` | `colony.set_auto_jobs()`, `settler.set_job()` |
| `work_panel.gd:220`, `:222` | `settler.haul_to`, `settler.haul_from` |
| `settler_card.gd:75` | `settler.settler_name` |
| `inventory_bar.gd:100`, `:132`, `:143` | `inventory.move_stack()`, `inventory.sort()`, `player.equip()` |
| `quick_hotbar.gd:66` | `player.use_hotbar()` |
| `colony_log.gd:250` | `player.claim_task()` |
| `mailbox_dialog.gd:180` | `player.claim_letter_gift()` |
| `pause_menu.gd:352` | `world.set_colony_identity()` |

The clock is written from `pause_menu.gd:129` and `:141`, `event_dialog.gd:142` and `:158`, `alert_strip.gd:78`, `hud.gd:216`, `:406` and `:495`, and the hotkeys in `game_clock.gd:188`. Those become pause and speed requests (#596).

### Local co-op (#200)

Local co-op (#530) did half of the preparation: players have an index, a device binding, join and leave, and a kept slot (`scripts/player/coop.gd`). A remote peer takes the place of a device in that model, and the spike did exactly that with `main.spawn_player(2, ...)` and an empty device list.

- **Changes online:** no shared camera, no 1.6x zoom and no pulling a far player back; each screen follows its own colonist.
- **Stays the same:** resting at 4x keeps "the fastest seat wins" (`GameClock.set_speed_override` is per player).
- **Limit:** this plan was for two players. Since #790 `Coop.MAX_PLAYERS` is 4 online; one shared screen still holds `Coop.LOCAL_PLAYERS`, 2.
- **Bug found on the way (#588):** if player 2 leaves while resting, the game stays at 4x. A save made after they left does not contain them either.

## 3. Spike: measured bandwidth and object count

### How it was measured

The spike is on branch `spike/522-online-coop` at `1bd6c02a`, in `tests/spike/`. **It will not be merged.** A host process built a scripted colony and started a second game process as the client. The client loaded the snapshot, received the streams and sent only its input; its colonist walked and mined four regolith that way.

Machine: Ryzen 5 5600X, 16 GB RAM, RX 6650 XT, Windows 11 Pro, Godot 4.8 stable. The runs went through `tools/local-compute.ps1`, at lower priority and sometimes beside other jobs. The commands, on the spike branch:

```
godot --headless --path . --fixed-fps 60 res://tests/spike/determinism.tscn -- out=<file> seconds=120 size=typical seeded=1
godot --headless --max-fps 60 --path . res://tests/spike/net_spike.tscn -- role=host size=typical mode=packed speed=1 seconds=30 port=<port> bport=<port> out=<file> client_out=<file>
```

### Results

One client, 30 seconds per run, movers at 20 Hz, buildings and clock at 2 Hz. "Wire" counts ENet's bytes. UDP and IP headers add about 28 bytes per packet, included in the row below it.

| Host to client | Small | Typical | Large | Typical at 3x speed | Typical, synchronizers |
|---|---|---|---|---|---|
| Buildings (with pod, board, mailbox) | 21 | 40 | 150 | 40 | 40 |
| Movers: players / drones / settlers / animals | 2 / 6 / 2 / 2 | 2 / 9 / 6 / 2 | 2 / 24 / 20 / 2 | 2 / 9 / 6 / 2 | 2 / 9 / 6 / 2 |
| **Replicated objects** | **33** | **59** | **198** | **59** | **59** |
| **Wire, B/s** | **1,848** | **3,212 and 3,170** (two runs) | **7,541** | **4,150** | **7,815** |
| With UDP/IP headers, B/s (calculated) | 2,650 | 4,000 | 8,370 | 4,950 | 8,520 |
| Packets per second | 28.5 | 28.5 | 29.7 | 28.6 | 25.0 |
| Payload: movers, B/s | 878 | 1,646 | 3,796 | 1,618 | not split out |
| Payload: buildings, B/s | 502 | 1,098 | 3,226 | 2,062 | 1,120 |
| Join snapshot, raw / zstd, bytes | 9,940 / 2,524 | 15,652 / about 3,000 | 44,636 / 4,198 | 16,312 / 3,122 | 15,652 / about 3,000 |
| Host CPU, movers + buildings, ms per second | 1.3 | 2.0 | 4.9 | 2.2 | buildings only: 0.7 |

- **Client to host:** 84 to 93 B/s in 6.5 packets per second.
- **Not sent, only counted:** the whole goals record once a second would add about 590 B/s, so send the changed goal only. Whole building records instead of changed fields: about 2,600 B/s typical and 8,580 large.
- **Accuracy:** at the end of every packed run all buildings and deposits were equal on both sides, and the worst position error was 0.17 px. The synchronizer run ended at 2.5 px.
- **Delay:** 95 to 99 ms from key to visible motion for the client's own colonist, on localhost and without prediction. That is why #598 exists.
- **Joining:** building the snapshot took the host about 3 ms. The client then needed 7.6 to 8.6 s to load the scene (9.4 s with a window), while the host kept playing. Changes made in the meantime arrived correctly.

### Lessons for the implementation

- **A loading client looks dead.** The first run failed because the client's 8 s load outlasted ENet's default timeout. Raise it with `set_timeout` on both ends, as #590 asks.
- **`process_mode = DISABLED` is not mirror mode.** Signals still reached `GoalTracker`, so the client counted goals of its own. #589 switches the simulation off by name instead.

### Parts worth reusing

Rewrite these with tests rather than copying them:

- the packed mover record of 7 bytes: `u16` id, `u16` x and y in quarter pixels (256 cells x 64 px x 4 fits exactly), `u8` flags. It is sent until 5 ticks after the last movement, with a full list every 20 ticks;
- the changed-field comparison of `Building.to_save()` (`CLOCKS` at `tests/spike/net_spike.gd:19` and the pass at `:316` on `spike/522-online-coop`; `Building.to_save()` itself leaves nothing out) that skips `timer`, `progress`, `starve_timer`, `charge` and `left`;
- the version handshake and the zstd snapshot built from `save_data()`;
- calling `World.hit_deposit` on the client for each deposit event, so map and views update through the existing code;
- the two-process test, where the host starts its own client on 127.0.0.1.

### Not tested

Two PCs, a real network, packet loss, a different processor, more than one client, a network session longer than a minute, and power and inventories on the client. #602 covers loss, length and two PCs.

## 4. Discovery and joining

**Local network (#600).** The host broadcasts a small JSON packet over UDP once a second: protocol number, game version, save version, colony name, players, limit and port. The spike's packet was 105 bytes and was found in about 350 ms, but only over loopback. Real broadcast can be stopped by a firewall, guest Wi-Fi or a VPN, so joining by address always stays available. The shown name is the colonist's, never the computer or account name.

**Direct IP (#590, #601).** Address and port, with the last one remembered. Over the internet the host must forward a UDP port, and the menu should say so. Windows will ask the host for firewall permission the first time.

**Checks before the snapshot, in this order:**

1. **Protocol number**, a new constant raised whenever a message changes.
2. **Game version** (#520): `GameVersion.text()` must be equal. Comparing it exactly is strict, and right while every release can change recipes.
3. **Save format:** `SaveSystem.FORMAT` (1) and `World.SAVE_VERSION` (6) must be equal.
4. **Map hash:** the client builds the map from the seed and compares it, which catches generators that differ within one version.

A refusal names both values, for example "The host plays 1.1.0, you have 1.0.0". Development builds can share a version text, and the protocol number and map hash are what protect those.

The snapshot comes from another machine, so the client treats it as untrusted: limit its size after decompression, and decode it without objects.

## 5. Transport

| | ENet, direct | Steam | Own relay ([noray](https://github.com/foxssake/noray)) |
|---|---|---|---|
| Internet play | Host forwards a port | Works through Valve's relay | Works, through punchthrough or relay |
| Finding friends | Local list, or an address | Invites and lobbies | A code to share |
| IP address hidden | No | [Yes](https://partner.steamgames.com/doc/features/multiplayer/steamdatagramrelay) | Only when relayed |
| Cost | None | [$100 per app](https://partner.steamgames.com/doc/gettingstarted/appfee), not refundable, recouped after $1,000 revenue | A server to rent and keep running |
| New dependency | None | GodotSteam | noray and its client code |
| Main risk | Few people can or want to forward ports | Plug-in must match our Godot version | We run a service for as long as the game exists |

**Recommendation:** ENet now, Steam as its own later layer (#603), no relay unless Steam is dropped. Both sit behind Godot's `MultiplayerPeer`, so the session, stream and request code stays the same. For that reason the code uses transfer modes and not ENet channels: at least one Steam peer, [steam-multiplayer-peer](https://github.com/expressobits/steam-multiplayer-peer), has no channels.

### What shipping on Steam needs

1. **Prototype on the [shared test app ID 480](https://partner.steamgames.com/doc/sdk/api/example).** This needs no fee and no app of our own, only two Steam accounts. Lobbies on 480 are mixed with those of other developers, so filter on our own key.
2. **Check the plug-in first.** [GodotSteam](https://godotsteam.com/) 4.24 (2026-11-08) supports Godot 4.8. Its documentation says the multiplayer peer is only in its own engine build, while the changelog of the plug-in version mentions fixes to it. If a custom engine build turns out to be needed, that affects CI, export and every contributor, and it is a new decision.
3. **Steamworks account and the $100 fee.** There are [21 days](https://partner.steamgames.com/doc/gettingstarted/onboarding) between paying and releasing, and the tax check can take up to 30.
4. **Store page** public for [at least two weeks](https://partner.steamgames.com/doc/store/releasing) before release; review usually takes 3 to 5 working days.
5. **The game must keep working without Steam**, with ENet as the fallback.

I found no statement from Valve on whether its relay costs anything, so check that before relying on it.

## 6. Saves, leaving and coming back

- **The host owns the save.** The client never writes one: dawn, F5 and quitting do nothing to its files (`main.gd:205`). The file stays an ordinary single-player save, so the host can continue alone.
- **Joining a loaded world is the only kind of joining.** New or loaded, the host sends `save_data()` and the client goes through the existing `load_data` path (`main.gd:251`).
- **Dropping out:** the colonist leaves the map after the timeout and the host keeps their bag and gear in their slot. This differs from leaving on purpose in local co-op, where bag items go to the nearest crates. A short dropout should not empty someone's pockets.
- **Coming back:** the same install gets its own slot back, also after the host saved and loaded. For this the game makes a random id once, and the host stores it with the slot (#599). It is not derived from the computer or any account.
- **The host stops:** the host saves, the client sees "The host ended the game" and returns to the menu. If the host crashes, the last autosave counts. The host role does not move to the client.
- **The save needs one addition:** `save_data()` only writes players who are present. #588 adds those who left, and older saves still load.

## 7. Estimate and landing order

One ticket is one pull request. S is a small change in a few files, M one feature with its own tests, L is the largest that still fits one review.

| Order | Ticket | Size | Waits for |
|---|---|---|---|
| **A. Prepare, useful without a network** | | | |
| 1 | #588 Leaving player lets go of the clock and stays in the save (bug) | S | nothing |
| 2 | #587 Per-player input frame | M | nothing |
| 3 | #589 Mirror mode | M | nothing |
| **B. Join and see the same colony** | | | |
| 4 | #590 Host and join by IP: handshake, version check, snapshot | L | #589 |
| 5 | #591 Stream players, drones, settlers, animals | M | #590 |
| 6 | #592 Stream buildings, power and the clock | M | #590 |
| 7 | #593 Stream world edits | M | #590 |
| 8 | #594 Stream inventories, goals, tasks, letters, settler records | M | #590 |
| 9 | #597 HUD and camera follow your own colonist | M | #590 |
| **C. Play together** | | | |
| 10 | #595 Client requests | L | #587, #592, #593, #594 |
| 11 | #596 Shared time online | S | #592 |
| 12 | #598 Movement prediction | M | #587, #591 |
| 13 | #599 Disconnect, rejoin, host quit | M | #588, #590 |
| **D. Ship it** | | | |
| 14 | #600 LAN discovery | S | #590 |
| 15 | #601 Multiplayer menu | M | #590, #600 |
| 16 | #602 Soak test with a bad connection, two-PC playtest | M | #591 to #595, #598, #599 |
| **E. Later, separate** | | | |
| 17 | #603 Steam transport | L | #601, #602 |

That is 3 small, 11 medium and 3 large tickets. The longest chain to a playable release is five deep: #589, #590, #592 (or #593, #594), #595, #602. Tickets that share a hot file (`player.gd`, `main.gd`, `hud.gd`) should not run at the same time, so in practice group B runs two or three at once.

**Largest risks:** #595 can outgrow one review and may be split by panel. New features added meanwhile can add direct writes to the world again; after #595, new panels must use a request.

### Decisions for the owner

| Decision | Recommendation | Owner answer (2026-12-21) | Blocks |
|---|---|---|---|
| New save key for players who left | Yes; old saves keep loading | Yes, add it | #588 |
| Online pause: your menu stops only you, the pause key stops both | Yes | Yes, as planned | #596 |
| Random install id stored in the host's save | Yes; it holds nothing personal | Yes, a random id | #599 |
| Steamworks account, $100 fee, GodotSteam dependency | Decide after #602 and a test on app ID 480 | Yes, plan it for later | #603 |

## 8. Soak test results (#602)

### Two processes on one PC

`tests/net_soak.tscn` hosts the typical colony of section 3 and starts a second game that joins it through a UDP relay. The relay holds every packet 50 ms each way and drops 2% of them, and a bot plays on each side. Every 10 game seconds both sides hash what the client mirrors, at the same place in the order of the reliable messages. It takes a little over an hour, locally or in CI (the "playtest soak sim" workflow with `mode=net`):

```
godot --headless --max-fps 60 --path . res://tests/net_soak.tscn
```

Run on 2026-12-22 at `37397127`, on the PC of section 3 with other jobs beside it:

| Measure | Result | Limit |
|---|---|---|
| Length | 60.0 game minutes at 1x | |
| Round trip on the client | 122 ms median (100 ms added plus both games' frames), 113 to 1520 ms | |
| Packets dropped | 2,103 of 104,628 to the client, 1,902 of 96,800 to the host | |
| Checksums | 361, none differ | all match |
| Positions once everything stops | within 0.16 px | |
| Host to client, average | 7.03 kB/s with UDP/IP headers, 6.24 without | 10 kB/s |
| `SCRIPT ERROR` | none | none |

- **Not in the checksum:** running timers and game time (each side counts its own), positions and drone cargo while things move (compared once everything has stopped), and statistics (sent on request).
- **Saplings broke the bandwidth budget (#710, fixed since this run).** Each growing one cost about 370 B/s, and a 3-minute run with `saplings=40` sent 19.81 kB/s. Its cell now goes out only when something about it changes, with the growth numbers alone every 5 s and when the clock stops: the same run sends 5.23 kB/s.
- **Not covered:** a real network, a second processor, fishing, taming, LAN discovery, and dropping out and rejoining.

### Two PCs on one network

**Not done yet.** It needs the owner and two PCs.

1. Run the same build on both; another version is refused.
2. On the first PC: **Multiplayer**, then **Host saved** or **Host new**. Allow the Windows firewall prompt.
3. On the second PC: **Multiplayer**, then pick the game under **Games on your network**, or **Join by address**.
4. Play an evening and fill in the table.

| Question | Answer |
|---|---|
| Date and game version | |
| Found in the list, or address typed | |
| Join time, from pressing join to standing in the colony | |
| Dropouts | |
| Anything that differed between the two screens | |

## 9. Four players in a large colony (#842)

The same soak with three joined games, 1000 structures and 30 more settlers, 250 ms of delay each way, 5% loss each way, and one client killed halfway that joins again:

```
godot --headless --max-fps 60 --path . res://tests/net_soak.tscn -- clients=3 structures=1000 rtt=500 loss=5 drop=1 minutes=30
```

Add `frames=1800` to time the host's frames with and without the clients. That needs a free processor core for each game, so run it alone.

Run in CI on 2026-12-24 at `503343ef` for 30 game minutes, all on one runner ([run 51522360741](https://github.com/qdderuiter/planet-colony-survivor/actions/runs/51522360741)):

| Measure | Result | Limit |
|---|---|---|
| Round trip on the clients | 606 ms median (500 ms added plus both games' frames) | |
| Packets dropped to the clients | 5,948 of 117,871 | |
| Drop and rejoin | one client killed, back after 107 s in its old seat | |
| Checksums | 181, none differ | all match |
| Positions once everything stops | within 0.31 px | |
| Host to each client, a game second with UDP/IP headers | at most 5.15 kB/s | 10 kB/s |
| `SCRIPT ERROR` | none | none |

### What had to change

- **Building updates were too big.** A full update at 1000 structures is 294 kB, and each client got 15 to 18 kB/s. Updates now go out packed with zstd (12 kB for a full one).
- **A lost heartbeat looked like a lost host.** A reliable beat waits behind any lost packet. Beats are now unreliable, two a second.
- **ENet throttled a jittery connection to nothing**, and dropped every unreliable message. It no longer slows down (the streams are a few kB/s).
- **A loading client stalled its own connection.** It answered nothing for seconds, so the host's round-trip estimate grew to 6.8 s with a variance of 7 s. A reliable message sent then and lost was not sent again for over half a minute, and held up all behind it: that client got no orders, buildings or events, and was sometimes dropped. A loading client now answers ENet between the nodes its load adds (variance peaks at 0.8 s).

### Host frame time

**Over the limit: p95 is 87% above offline, not 10%.** Measured headless on the PC of section 3 with all four games on it, at `503343ef`:

| Host frame work, 1800 frames | p50 | p95 | p99 |
|---|---|---|---|
| Offline, before the clients join | 9.49 ms | 12.35 ms | 13.83 ms |
| With 3 clients | 13.72 ms | 21.27 ms | 29.49 ms |
| Offline, after they leave | 7.32 ms | 10.36 ms | 11.87 ms |

- About half of the extra p95 is the three other games competing for the processor: with three unconnected games beside it, offline p95 went from 11 ms to 16 ms.
- The streams and the network poll take about 1 ms of a frame on average. The building comparison runs every 30th frame and took up to 17.5 ms; spreading it over frames is the next thing to try.
- Not measured: a host with its clients on other PCs, and a host that draws.
