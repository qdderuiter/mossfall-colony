# #1060: measurements

Before is `fd31b8f7` (the PR base on `main`), after is `b80f9793` (the PR head). Every Godot run went through
`tools/local-compute.ps1 -Exclusive` with its own `-UserDir`, headless, `--fixed-fps 60`, on the owner's PC.
Runs alternate: base 1, head 1, base 2, head 2, base 3, head 3. Every run is listed.

## Lines in `hud.gd` that wire one of the 13 start panels

```sh
P='QuickHotbar|TopBar|EventDialog|RecipeBook|AlertStrip|SettlerCard|NameDialog|DepositList|PinnedRecipesPanel|WorkPanel|FishingHud|Minimap|WorldMap|hotbar|top_bar|event_dialog|recipe_book|alert_strip|settler_card|name_dialog|deposit_list|pinned_panel|work_panel|fishing_hud|minimap|world_map'
awk '/^func (_ready|_build_weather_chips|add_player)[(]/ {f=1; next} /^func / {f=0} f' scripts/ui/hud.gd | grep -cwE "$P"
```

Before 63, after 2. The two that stay are outside this ticket: the last-event chip calls `event_dialog.reopen_last()`,
and `add_player` gives each player's build menu to `alert_strip.menus` (the build menu is a panel of #1061).

## Wall seconds of the `hud` test area (with smoke)

Command: `godot --headless --path . res://tests/test_runner.tscn --fixed-fps 60 -- area=hud`, timed around the wrapper.

| Run | Before | After |
| --- | --- | --- |
| Same folder, 1 | 42.8 | 41.4 |
| Same folder, 2 | 41.8 | 41.4 |
| Same folder, 3 | 42.2 | 43.0 |
| Two folders, 1 | 42.2 | 43.2 |
| Two folders, 2 | 42.0 | 42.9 |
| Two folders, 3 | 42.7 | 43.2 |

"Two folders" ran the base in a second worktree; "same folder" swapped `scripts/ui` and `tests/features/test_hud.gd`
between the two commits inside one worktree. The 0.9 s gap of the two-folder runs is not there in one folder, so it
came from the folder and not from the change. The new test function itself takes 0.21 s (one probe run, 214.68 ms).
All twelve runs printed `ALL PASSED`: 151 `ok` lines before, 154 after.

## Boot

Boot steps of the first three boots of a process, in ms, from `-- area=smoke boot_steps=1`. The HUD is built in
"scene and HUD"; `add_player` runs in "players". The first boot of a process is the cold one.

| Run | Before: scene and HUD | After: scene and HUD | Before: players | After: players |
| --- | --- | --- | --- | --- |
| 1 | 31.4, 14.4, 15.3 | 30.5, 15.5, 15.2 | 16.8, 15.0, 15.0 | 15.8, 15.0, 15.1 |
| 2 | 30.8, 14.7, 14.5 | 30.7, 15.8, 15.9 | 15.8, 15.0, 14.9 | 17.1, 15.3, 15.2 |
| 3 | 30.1, 14.7, 14.7 | 30.6, 14.7, 14.9 | 15.9, 15.0, 15.1 | 16.7, 15.1, 15.0 |

A bare HUD added to the tree, median of 40 after 5 warm-up builds, in ms (a scratch scene, not committed):

| Run | Before | After |
| --- | --- | --- |
| 1 | 13.159 | 13.392 |
| 2 | 13.135 | 13.523 |
| 3 | 13.067 | 13.448 |

Whole boot, seconds of `add_child(main)` for four boots in one process (same scratch scene, seed 42):

| Run | Before | After |
| --- | --- | --- |
| 1 | 5.76, 5.51, 5.38, 5.32 | 5.83, 5.14, 5.40, 5.28 |
| 2 | 5.74, 5.39, 5.33, 5.37 | 5.93, 5.24, 5.23, 5.15 |
| 3 | 5.68, 5.06, 5.08, 5.13 | 6.14, 5.13, 5.30, 5.18 |

The first boot of a process was 0.07 to 0.46 s slower after than before in these runs, in two folders. The two steps
this change touches cost the same in the first boot (table above), so the change does not explain that gap. An earlier
set of the same scratch scene, at `6a9154cd` with and without this diff, gave first boots of 5.77, 5.73, 5.68 s before
and 5.68, 5.84, 5.65 s after.

Frame time was not measured. The change removes one check per frame from `HUD._process` and adds none.

## Captures

Before at `6a9154cd`, after with this diff on `6a9154cd`, before the rebase onto `fd31b8f7`; the two commits between
do not touch the HUD. 1600x900, seed 42. Largest difference of any pixel between before and after, of 255:

| Capture | Arguments | Largest difference |
| --- | --- | --- |
| `hud-colony.png` | `seed=42 demo=1 settlers=2 marks=2 card=settler pins=iron_plate,glass,circuit` | 12 |
| `hud-world-map.png` | `seed=42 paused=1 world_map=1` | 1 |
| `hud-recipe-book.png` | `seed=42 paused=1 recipe_book=1` | 2 |

The children of the HUD after a boot (index, script, anchors, offsets, visibility, grow direction) were dumped at
`6a9154cd` with and without this diff: all 35 lines are the same. Only node names differ.

## Suite

`verify.ps1 -Cmd suite` at `b80f9793`: PASS in 17.9 min, six shards, 4,313 `ok` lines, no `SCRIPT ERROR`.
`place_stroke`, `building_stream`, `minimap` and `menus` failed beside the other shards and passed alone. Three are
checks against the clock. The fourth, "default character is the first preset" in `menus`, fails on plain `fd31b8f7`
too when `gear` runs before it: `verify.ps1 -Cmd tests -Areas "gear,menus"` there gives `FAILED AREAS: menus`.
