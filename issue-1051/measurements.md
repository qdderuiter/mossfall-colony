# #1051 measurements

Base `cdbaa833`, head `d1bd55a7`, Godot 4.8 stable, the owner's PC, headless, every Godot job through `tools/local-compute.ps1` with its own `user://`. The head runs used the same files as `d1bd55a7`.

## Boot time

First boot of the main scene in a new process, 5 alternating pairs, `-Exclusive`. "Boot" is the sum of the `Boot step:` lines of that first boot. The scan falls in the step "scene and HUD", because the scene makes its `World` there.

`tests/test_runner.tscn --fixed-fps 60 -- test=world_parts boot_steps=1`

| Pair | First | Base boot, s | Head boot, s | Base "scene and HUD", ms | Head "scene and HUD", ms |
| --- | --- | --- | --- | --- | --- |
| 1 | base | 5.954 | 5.762 | 30.9 | 79.2 |
| 2 | head | 6.203 | 5.982 | 30.2 | 79.2 |
| 3 | base | 5.789 | 5.827 | 30.8 | 77.8 |
| 4 | head | 5.690 | 6.084 | 30.6 | 78.5 |
| 5 | base | 5.752 | 5.743 | 31.0 | 80.1 |
| Median | | 5.789 | 5.827 | 30.8 | 79.2 |

Every run passed its checks, printed 35 steps and had 0 script errors. The step is 48 ms slower in every pair. The whole boot varies by 0.5 s between runs, so it shows no measurable difference.

## What the scan spends its time on

First scan of each folder after `scenes/main.tscn` is loaded, new process per run, 3 runs per build. Not exclusive.

| Build | `buildings`, ms | `core`, ms | `features`, ms | `world`, ms | Sum per run, ms |
| --- | --- | --- | --- | --- | --- |
| Editor binary (what the tests use) | 45.7, 45.9, 49.0 | 5.7, 3.5, 3.7 | 0.7, 0.7, 1.1 | 9.0, 9.2, 11.3 | 61.1, 59.3, 65.1 |
| Exported release build | 24.2, 23.9, 25.9 | 3.3, 3.3, 3.4 | 0.2, 0.2, 0.3 | 6.8, 7.1, 6.8 | 34.5, 34.5, 36.4 |

The main scene leaves 13 of the scripts in `scripts/buildings` unloaded (`battery`, `bonfire`, `bulletin_board`, `burner_gen`, `crash_pod`, `fabricator`, `grow_dome`, `refinery`, `shore_pump`, `silo`, `solar`, `vein_extractor`, `wind_turbine`) and one in `scripts/world` (`fog`). The scan loads them for the first time. A later call in the same process takes 0.03 to 0.06 ms.

## Exported release build

`godot --headless --path . --export-release "Windows Desktop" export/probe.exe`, then `probe.exe --headless`, from a throwaway worktree whose main scene is the probe below. No other file differs from the head.

```
template=true debug=false
shapes without a world: ["forage", "finds", "poi", "forestry", "roads", "vents", "trucks", "fauna", "daily", "letters", "trade"]
World seed: 42
save keys: ["forage", "finds", "poi", "forestry", "roads", "vents", "trucks", "fauna", "daily", "letters", "trade"]
fits: true
same after a load: 0 parts differ
```

```gdscript
extends Node
## Prints the world parts this build finds, first without a world, then in a real run: save, load and join check.


func _ready() -> void:
	print("template=%s debug=%s" % [OS.has_feature("template"), OS.is_debug_build()])
	var shapes: Dictionary = SnapshotShape.SAVE.world
	print("shapes without a world: ", World.part_scripts().map(func(s: Script) -> String: return s.WORLD_PART.key + ("" if shapes.has(s.WORLD_PART.key + "?") else " MISSING")))
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.world_seed = 42
	add_child(main)
	await get_tree().process_frame
	var world: World = main.world
	var snap: Dictionary = world.snapshot()
	print("save keys: ", snap.keys().slice(-11))
	print("fits: ", SnapshotShape.fits({"world": snap}, SnapshotShape.SAVE))
	world.restore(JSON.parse_string(JSON.stringify(snap)))
	var again: Dictionary = world.snapshot()
	print("same after a load: ", World.part_scripts().filter(func(s: Script) -> bool: return JSON.stringify(again[s.WORLD_PART.key]) != JSON.stringify(snap[s.WORLD_PART.key])).size(), " parts differ")
	get_tree().quit()
```

## Test areas

`area=save,mirror,net_session,coop` plus smoke, base and head at the same time so that both see the same load. Seconds from the start to the exit of the job.

| Round | Base, s | Head, s |
| --- | --- | --- |
| 1 | 418 | 421 |
| 2 | 408 | 411 |

Base 135 `ok` lines, head 136, all passed.

`verify.ps1 -Cmd suite` with `save,mirror,net_session,coop,declared_scripts,sweep_scripts,world_reuse,script_errors,geothermal,depots,drones,roads,building,forestry,fauna,letters,daily_tasks,trade`: 6 of 6 shards passed.
