# #1062: measurements

Before is `7c485dfc` (the PR base on `main`), after is `8ca3b106` (the PR head). Every Godot run went through
`tools/local-compute.ps1`, headless, `--fixed-fps 60`, on the owner's PC. Every run is listed.

## Lines in `_unhandled_input` that name a panel

```sh
P='RecipeBook|SettlerCard|WorkPanel|Minimap|WorldMap|StatsPanel|recipe_book|settler_card|work_panel|minimap|world_map|stats_panel'
awk '/^func _unhandled_input[(]/ {f=1; next} /^func / {f=0} f' scripts/ui/hud.gd | grep -cwE "$P"
```

Before 17, after 0. The new check in the `hud` area looks for all 21 panel classes and their fields.

## What each key does

[`probe.gd`](probe.gd) is a scratch scene, not committed. It sends Esc, M, K, G, H, N, L and the pad's B, up and left
through the viewport, in every combination of open work panel, settler card, map, recipe book, stats and log (64),
while playing, typing and in a menu: 1,920 presses. It was run on `0fc32f50` and on this diff on `0fc32f50`, before the
rebase over #1092, which touches no game script.

1,890 results are the same. The other 30 are all "playing, Esc or B, settler card open together with the map, recipe
book, stats or log, and no work panel". Example:

| Press | Open | Left open, before | Left open, after |
| --- | --- | --- | --- |
| Esc or B | card, map | card | map |
| Esc or B | card, stats | card | stats |
| Esc or B | card, map, recipe book | card, recipe book | map, recipe book |

Before, the settler card's branch asked for the action `"cancel"`, which is not in the InputMap. The base run logged
"The InputMap action "cancel" doesn't exist" in every state with the work panel or card open; after logged none.

## Cost of one event

`probe.gd -- bench=1`: the mean of 20,000 calls of `hud._unhandled_input`, in µs, `-Exclusive`, base and head
alternating in two worktrees.

| Event | Before 1, 2, 3 | After 1, 2, 3 |
| --- | --- | --- |
| Mouse motion, no panel open | 2.338, 1.200, 1.300 | 1.832, 1.829, 1.949 |
| Key, no panel open | 2.451, 1.263, 2.202 | 1.866, 1.879, 2.032 |
| Mouse motion, map open | 2.459, 1.281, 1.297 | 2.369, 2.341, 2.506 |
| Key, map open | 2.545, 1.357, 1.372 | 2.393, 2.385, 2.406 |

Run 1 of the base was slower than its other two, cause unknown. Going by runs 2 and 3, an event costs about 0.6 µs more
with no panel open (mouse motion) and about 1.1 µs more with the map open. The code runs per input event, not per frame,
so frame time was not measured. An earlier version of this diff searched all panels on every event and cost 25 to 31 µs;
the sorted list of closable panels replaced it.

## Seconds of the `hud` test area (with smoke)

`godot --headless --path . res://tests/test_runner.tscn --fixed-fps 60 -- area=hud`, `-Exclusive`, base and head
alternating in two worktrees. Start to finish of the job in `compute-history.jsonl`, so time in the queue is not in it.

| Run | Before | After |
| --- | --- | --- |
| 1 | 35 | 34 |
| 2 | 33 | 33 |
| 3 | 34 | 34 |

All six printed `ALL PASSED`: 157 `ok` lines before, 160 after.

## CI

Wall is start to last update of the run, runner minutes the sum of its jobs (`gh run view <id> --json jobs`).

| Run | Wall, min | Runner, min |
| --- | --- | --- |
| Before: 51756735464, push to `main`, with the art tier | 10.1 | 44.1 |
| After: 51759137444, this PR, without the art tier | 6.2 | 37.5 |

The two runs differ in tiers and trigger, so the gap is not an effect of this change. The art tier passed locally at
`8ca3b106`: `verify.ps1 -Cmd suite -Tier art`, `RESULT: PASS`.
