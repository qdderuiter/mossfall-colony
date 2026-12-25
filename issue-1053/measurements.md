# #1053 measurements

Base `54fd0260`, head `55f095d2`, Godot 4.8 stable, the owner's PC, headless, every Godot job through `tools/local-compute.ps1` with its own `user://`.

## Frame time

One `-Exclusive` job on 2026-12-25, so no other compute job ran beside it. Base and head alternate, in the order of the table (base first in odd pairs, head first in even ones).

`--headless --fixed-fps 60 res://tests/perf_report.tscn -- seed=42 colony=1 frames=600`, in ms:

| Pair | base avg | head avg | base p50 | head p50 | base p95 | head p95 | base max | head max |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | 0.886 | 0.871 | 0.856 | 0.851 | 1.069 | 1.013 | 1.536 | 1.188 |
| 2 | 0.915 | 0.868 | 0.850 | 0.844 | 1.288 | 1.017 | 1.580 | 1.426 |
| 3 | 0.862 | 0.900 | 0.839 | 0.852 | 1.006 | 1.204 | 1.190 | 1.696 |
| 4 | 0.862 | 0.868 | 0.838 | 0.842 | 1.011 | 1.019 | 1.195 | 1.174 |
| Median | 0.874 | 0.870 | 0.845 | 0.848 | 1.040 | 1.018 | 1.366 | 1.307 |

Head was faster in 2 of 4 pairs. No measurable difference.

`World._process` alone, the mean of 20000 calls in the same colony, in microseconds (throwaway script below):

| Pair | base | head |
| --- | --- | --- |
| 1 | 83.760 | 88.299 |
| 2 | 82.358 | 87.589 |
| 3 | 87.187 | 86.148 |
| Median | 83.760 | 87.589 |

Head was slower in 2 of 3 pairs. The medians differ by 3.8 microseconds, 0.4% of a headless frame.

## Test areas

`tests/test_runner.tscn --fixed-fps 60 -- area=...`, seconds from the start to the exit of the job. The PC was busy: another agent's suite of up to 6 shards ran beside all of these, and in round 1 also two or more test jobs. Those two jobs held the other `general` slots, so in round 1 the jobs of half 2 started one after the other and are not a fair pair.

| Round | Areas (plus smoke) | Base, s | Head, s |
| --- | --- | --- | --- |
| 1 | save, trade, forage, forestry | 293 | 294 |
| 1 | fauna, daily_tasks, letters, depots, sky_drops, settlers | 377 | 310 |
| 2 | save, trade, forage, forestry | 201 | 200 |
| 2 | fauna, daily_tasks, letters, depots, sky_drops, settlers | 237 | 224 |

`ok` lines: base 145 and 180, head 149 and 180. All passed.

`verify.ps1 -Cmd suite -Areas save,building,mirror,sweep_scripts,script_errors,net_session,coop,settlers,colony,mood,sky_drops,meteor,spire,weather,seasons,machine_sparkle,power,depots,mover_stream,trade,trade_items,daily_tasks,letters,forage,forestry,palms,fauna,geothermal,world_events,world_reuse,declared_scripts,paused_world,pause,poi`: 6 of 6 shards passed, none needed a second run.

## The new checks fail when the code is wrong

Four faults at once in a throwaway worktree: the host group ticks on a mirror too, every part gets the real delta, `_process` names `fauna`, and `forage` ticks after `forestry`. `test=part_tick`: `4 FAILED`, each check by its own fault.

## Parts named in `_process`

`git show <commit>:scripts/world/world.gd | sed -n '/^func _process(/,/^func give_items/p' | grep -oE "[a-z_]+\.(update|step)\(" | grep -vE "power|machine_sparkle|ticking" | sort -u | wc -l`: 9 on the base, 0 on the head.

## Scripts

```gdscript
extends Node
## Throwaway (#1053): microseconds of one World._process of a colony, at 60 fps steps.
const CALLS := 20000


func _ready() -> void:
	SaveSystem.dir = "user://perf_saves"
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.world_seed = 42
	add_child(main)
	await get_tree().process_frame
	load("res://tests/screenshot.gd").place_colony(main.world, main.get_node("Logic/Objects/Player1"))
	for i in 45:
		await get_tree().process_frame
	var start := Time.get_ticks_usec()
	for i in CALLS:
		main.world._process(1.0 / 60.0)
	print("PROBE us per World._process: %.3f" % ((Time.get_ticks_usec() - start) / float(CALLS)))
	get_tree().quit()
```

```python
"""Alternates base and head (ABBA) in one exclusive job: perf_report frame time, then the World._process probe."""
import json, os, subprocess, sys, tempfile
sp, head, base, godot = sys.argv[1:5]
order = [("base", base), ("head", head)]
def run(tree, *args):
    with tempfile.TemporaryDirectory(dir=os.environ["LOCALAPPDATA"] + "/planet-colony-survivor/u", ignore_cleanup_errors=True) as user:
        r = subprocess.run([godot, "--headless", "--path", tree, "--fixed-fps", "60", *args], capture_output=True, text=True,
            encoding="utf-8", errors="replace", env={**os.environ, "APPDATA": user})
        return r.returncode, r.stdout + r.stderr
for i in range(1, 5):
    for side, tree in (order if i % 2 else order[::-1]):
        code, out = run(tree, "res://tests/perf_report.tscn", "--", "seed=42", "colony=1", "frames=600")
        open(f"{sp}/f_{side}{i}.txt", "w", encoding="utf-8").write(out)
        d = json.loads(out[out.index("\n{") + 1:out.rindex("\n}") + 2])
        print("frame", i, side, code, {k: round(d[k], 3) for k in d if k.startswith("frame_ms")}, "errors", out.count("SCRIPT ERROR"), flush=True)
for i in range(1, 4):
    for side, tree in (order if i % 2 else order[::-1]):
        code, out = run(tree, "res://tests/tick_probe.tscn")
        print("probe", i, side, code, [l for l in out.splitlines() if "PROBE" in l], "errors", out.count("SCRIPT ERROR"), flush=True)
```
