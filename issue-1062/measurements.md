# #1062: measurements

Before is `7c485dfc` (the PR base on `main`), after is `0d19b4a7` (the PR head). Every Godot run went through
`tools/local-compute.ps1`, headless, `--fixed-fps 60`, on the owner's PC. Every run is listed.

## Lines in `_unhandled_input` that name a panel

```sh
P='RecipeBook|SettlerCard|WorkPanel|Minimap|WorldMap|StatsPanel|recipe_book|settler_card|work_panel|minimap|world_map|stats_panel'
awk '/^func _unhandled_input[(]/ {f=1; next} /^func / {f=0} f' scripts/ui/hud.gd | grep -cwE "$P"
```

Before 17, after 0. The new check in the `hud` area looks for all 21 panel classes and their fields.

## What each key does

[`probe.gd`](probe.gd) is a scratch scene, not committed. It sends each press with `Input.parse_input_event` and waits
3 physics frames with the key down and 2 with it up, so the player polls the press as well. Run on `7c485dfc` and `0d19b4a7`.

- Panels: every combination of work panel, settler card, map, recipe book and stats (32).
- Player: nothing, colony log, placing, build dock, machine panel, trade screen, mailbox, removal question, Shift-drag selection, seat.
- Modes: playing, typing, in a menu.
- Presses: Esc and the pad's B in every state; M, K, G, H, N, L and the pad's up and left with nothing or the log open.

Of 3,456 presses, 3,442 give the same result. The other 14 are Esc and B while playing, with the settler card open
together with the map, recipe book or stats, no work panel, and nothing of the player's open:

| Open | Left open, before | Left open, after |
| --- | --- | --- |
| card, map | card | map |
| card, recipe book | card | recipe book |
| card, stats | card | stats |
| card, map, recipe book | card, recipe book | map, recipe book |
| card, map, stats | card, stats | map, stats |
| card, recipe book, stats | card, stats | recipe book, stats |
| card, map, recipe book, stats | card, recipe book, stats | map, recipe book, stats |

The first run left the mouse button up in the selection state, so the drag ended before the press arrived. That state
(192 presses) was run again with the button held, and those results replace the first ones.

Not in the probe: a sleeping player, the bulletin board (it opens with the colony log), a second player, and other
screens such as the catch card and the event popup. The trade screen is a stub that stays open with no ship at the pad.

This replaces the first probe, which pushed events through the viewport only. It could not see what the player does with
a polled press, so it missed that at `8ca3b106` one Esc closed the card and also ended what the player had open.

## The new checks at the old head and at this one

Same test file, `area=hud`. At `8ca3b106`:

```
  FAIL one cancel ends the placement and leaves the settler card open ({ "key": { "was open": true, "still open": false, "card": false, "menu": false }, "pad": { "was open": true, "still open": false, "card": false, "menu": false } })
  FAIL one cancel ends the colony log and leaves the settler card open ({ "key": { "was open": true, "still open": false, "card": false, "menu": false }, "pad": { "was open": true, "still open": false, "card": false, "menu": false } })
  FAIL one cancel ends the machine panel and leaves the settler card open ({ "key": { "was open": true, "still open": false, "card": false, "menu": false }, "pad": { "was open": true, "still open": false, "card": false, "menu": false } })
  FAIL one cancel ends the trade screen and leaves the settler card open ({ "key": { "was open": true, "still open": false, "card": false, "menu": false }, "pad": { "was open": true, "still open": false, "card": false, "menu": false } })
  FAIL one cancel ends the removal question and leaves the settler card open ({ "key": { "was open": true, "still open": false, "card": false, "menu": false }, "pad": { "was open": true, "still open": false, "card": false, "menu": false } })
  FAIL one cancel ends the seat and leaves the settler card open ({ "key": { "was open": true, "still open": false, "card": false, "menu": false }, "pad": { "was open": true, "still open": false, "card": false, "menu": false } })
```

At `0d19b4a7`:

```
  ok   one cancel ends the placement and leaves the settler card open ({ "key": { "was open": true, "still open": false, "card": true, "menu": false }, "pad": { "was open": true, "still open": false, "card": true, "menu": false } })
  ok   one cancel ends the colony log and leaves the settler card open ({ "key": { "was open": true, "still open": false, "card": true, "menu": false }, "pad": { "was open": true, "still open": false, "card": true, "menu": false } })
  ok   one cancel ends the machine panel and leaves the settler card open ({ "key": { "was open": true, "still open": false, "card": true, "menu": false }, "pad": { "was open": true, "still open": false, "card": true, "menu": false } })
  ok   one cancel ends the trade screen and leaves the settler card open ({ "key": { "was open": true, "still open": false, "card": true, "menu": false }, "pad": { "was open": true, "still open": false, "card": true, "menu": false } })
  ok   one cancel ends the removal question and leaves the settler card open ({ "key": { "was open": true, "still open": false, "card": true, "menu": false }, "pad": { "was open": true, "still open": false, "card": true, "menu": false } })
  ok   one cancel ends the seat and leaves the settler card open ({ "key": { "was open": true, "still open": false, "card": true, "menu": false }, "pad": { "was open": true, "still open": false, "card": true, "menu": false } })
```

## Cost of one event

`probe.gd -- bench=1`: the mean of 20,000 calls of `hud._unhandled_input`, in µs, `-Exclusive`, base and head
alternating in two worktrees.

| Event | Before 1, 2 | After 1, 2 |
| --- | --- | --- |
| Mouse motion, no panel open | 1.225, 1.221 | 1.794, 1.798 |
| Key, no panel open | 1.268, 1.292 | 1.887, 1.896 |
| Mouse motion, map open | 1.266, 1.341 | 2.361, 2.363 |
| Key, map open | 1.382, 1.376 | 2.414, 2.411 |

An event costs about 0.6 µs more with no panel open and about 1.0 µs more with the map open. The code runs per input
event, not per frame, so frame time was not measured.

## Seconds of the `hud`, `menus`, `pause` and `gamepad` test areas (with smoke)

`godot --headless --path . res://tests/test_runner.tscn --fixed-fps 60 -- area=hud,menus,pause,gamepad`, `-Exclusive`,
one job for the four areas, base and head alternating in two worktrees. Start to finish of the job in
`compute-history.jsonl`, so time in the queue is not in it.

| Run | Before | After |
| --- | --- | --- |
| 1 | 85 | 84 |
| 2 | 81 | 84 |

All four printed `ALL PASSED`: 318 `ok` lines before, 327 after. The gap is inside the 4 s between the two base runs.

## CI

Wall is start to last update of the run, runner minutes the sum of its jobs (`gh run view <id> --json jobs`).

| Run | Wall, min | Runner, min |
| --- | --- | --- |
| Before: 51756735464, push to `main`, with the art tier | 10.1 | 44.1 |
| After: 51773391078, this PR at `0d19b4a7`, without the art tier | 9.8 | 41.4 |

The two runs differ in tiers and trigger, so the gap is not an effect of this change.

## Whole suite

`verify.ps1 -Cmd suite` at `0d19b4a7`, 6 shards, 28.3 min: `RESULT: PASS (failed beside the other shards, passed alone:
place_stroke, building_stream, minimap, menus)`. The first pass failed these checks, and the retry without the other shards passed them:

```
shard 1/6: FAIL (exit 1)
FAIL placing 20 smelters: median 32.56 ms, second worst 43.57 ms (under 16 ms), worst 55.68 ms
FAIL placing 20 drills: median 27.55 ms, second worst 55.44 ms (under 16 ms), worst 487.86 ms
FAIL placing 20 fabricators: median 12.22 ms, second worst 27.85 ms (under 16 ms), worst 29.87 ms
FAIL placing 20 silos: median 22.65 ms, second worst 29.21 ms (under 16 ms), worst 164.66 ms
shard 5/6: FAIL (exit 1)
FAIL default character is the first preset
shard 2/6: FAIL (exit 1)
FAIL pause, 3x and a seated 4x arrive in 5 reliable clock messages and the client can't change them; clocks 1200 ms apart at most at 1x (under 100)
FAIL no frame over 33 ms while building (max 108.04 ms)
```
