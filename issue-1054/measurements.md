# #1054 measurements

Base `04d12676`, head `521a820b`, Godot 4.8 stable, the owner's PC, headless, every Godot job through `tools/local-compute.ps1` with its own `user://`.

## Cost of one call

One `-Exclusive` job on 2026-12-25. Base and head alternate: base first in odd pairs, head first in even ones. Microseconds, from the throwaway script below, on seed 42.

`placement_error("crate", cell)` on 500 free cells, so every part is asked, mean of 20000 calls:

| Pair | base | head |
| --- | --- | --- |
| 1 | 8.92 | 10.75 |
| 2 | 9.07 | 10.46 |
| 3 | 9.39 | 11.03 |
| 4 | 8.97 | 11.45 |

`upgrade_error(cottage)` with two free cells to grow into, mean of 20000 calls:

| Pair | base | head |
| --- | --- | --- |
| 1 | 9.62 | 13.23 |
| 2 | 10.32 | 14.07 |
| 3 | 13.79 | 14.08 |
| 4 | 9.57 | 15.02 |

`World.new().free()`, mean of 100 (a game makes one world per run):

| Pair | base | head |
| --- | --- | --- |
| 1 | 57.7 | 76.4 |
| 2 | 58.4 | 96.4 |
| 3 | 68.0 | 77.4 |
| 4 | 56.8 | 81.0 |

## Test areas

`verify.ps1 -Cmd tests -Areas building,geothermal` (plus smoke), four jobs side by side (two base, two head). Seconds from the creation of the job log to its last line: base 66 and 66, head 69 and 65. `ok` lines: base 505, head 517. All passed.

`verify.ps1 -Cmd suite -Areas building,geothermal,save,power,storage,drill,forestry,poi,fauna,sky_drops,roads,trade,depots,palms,garden,forage,milestones,wishes,upgrade_card,build_menu,daily_tasks,letters,settlers,mirror,coop,net_session,paused_world,world_events,declared_scripts,sweep_scripts,script_errors`: 6 of 6 shards passed, none needed a second run.

## The texts on the base commit

`_check_blocking_texts` of `tests/core/test_building.gd` ran unchanged on the base commit. All 8 checks passed there: the five texts, both orders, the tap and the hot spring.

## The new checks fail when the code is wrong

Five faults at once in a throwaway worktree: an animal comes first for an upgrade too, the text of a site differs, a vent also blocks a tap, rows of test parts are ignored, and `placement_error` names `fauna`. `test=part_blocks` gives `5 FAILED`. Failing: the stub part, the text of the site, the two orders, the tap, and the check on the names.

## Script

```gdscript
extends Node
## Throwaway (#1054): microseconds of one placement_error and one upgrade_error, and of making a World's parts.


func _ready() -> void:
	SaveSystem.dir = "user://perf_saves"
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.world_seed = 42
	add_child(main)
	await get_tree().process_frame
	var world: World = main.world
	var free: Array[Vector2i] = []
	for y in range(0, world.gen.grid, 3):
		for x in range(0, world.gen.grid, 3):
			if free.size() < 500 and world.placement_error("crate", Vector2i(x, y)) == "":
				free.append(Vector2i(x, y))
	var start := Time.get_ticks_usec()
	for i in 40:
		for cell in free:
			world.placement_error("crate", cell)
	var place := (Time.get_ticks_usec() - start) / (40.0 * free.size())
	var home: Building
	for cell in free:
		if home == null and world.placement_error("cottage", cell) == "" and world.placement_error("cottage", cell + Vector2i.RIGHT) == "":
			home = world.place_building("cottage", cell)
	assert(world.upgrade_error(home) == "")
	start = Time.get_ticks_usec()
	for i in 20000:
		world.upgrade_error(home)
	var upgrade := (Time.get_ticks_usec() - start) / 20000.0
	start = Time.get_ticks_usec()
	for i in 100:
		World.new().free()
	print("PROBE cells=%d place=%.2f upgrade=%.2f new_world=%.1f" % [free.size(), place, upgrade, (Time.get_ticks_usec() - start) / 100.0])
	get_tree().quit()
```
