# #1052 measurements

Base `bf669453`, head `8fc0e46a`, Godot 4.8 stable, the owner's PC, headless, every Godot job through `tools/local-compute.ps1` with its own `user://`.

## Boot time

First boot of the main scene in a new process, alternating, `-Exclusive`. "Boot" is the sum of the 35 `Boot step:` lines. The columns after it are the steps this PR touches (the scan and the parts, the first group, the worker group) and `meadow`, which it does not touch.

`tests/test_runner.tscn --fixed-fps 60 -- test=world_parts boot_steps=1`

Round 1, one exclusive job per boot. Other agents' jobs ran between some of them. A fifth pair was planned and stopped before its first boot, because it waited behind another agent's suite.

| Pair | First | base boot, s | head boot, s | base scene and HUD (ms) | head scene and HUD (ms) | base world parts (ms) | head world parts (ms) | base plants, finds (ms) | head plants, finds (ms) | base meadow (ms) | head meadow (ms) |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | base | 6.495 | 6.840 | 84.7 | 83.8 | 0.1 | 0.1 | 1165 | 1167 | 1513 | 1578 |
| 2 | head | 7.047 | 8.058 | 106.1 | 82.8 | 0.1 | 0.1 | 1276 | 934 | 1685 | 3191 |
| 3 | base | 5.894 | 6.173 | 82.2 | 80.0 | 0.1 | 0.1 | 929 | 1018 | 1451 | 1486 |
| 4 | head | 5.758 | 6.085 | 78.1 | 80.4 | 0.1 | 0.1 | 938 | 930 | 1392 | 1708 |
| Median | | 6.195 | 6.507 | 83.4 | 81.6 | 0.1 | 0.1 | 1051 | 976 | 1482 | 1643 |

Head was slower in all 4 pairs, but not in the steps this PR touches: the difference was mostly in `meadow`, with 1.5 s in pair 2. Round 2 checks that with all boots back to back in one exclusive job.

| Pair | First | base boot, s | head boot, s | base scene and HUD (ms) | head scene and HUD (ms) | base world parts (ms) | head world parts (ms) | base plants, finds (ms) | head plants, finds (ms) | base meadow (ms) | head meadow (ms) |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | base | 7.019 | 5.809 | 91.8 | 79.6 | 0.1 | 0.1 | 1270 | 961 | 1616 | 1383 |
| 2 | head | 6.093 | 6.076 | 78.4 | 79.2 | 0.1 | 0.1 | 962 | 963 | 1686 | 1617 |
| 3 | base | 5.738 | 5.811 | 79.0 | 79.9 | 0.0 | 0.1 | 953 | 932 | 1326 | 1398 |
| 4 | head | 5.803 | 5.835 | 77.8 | 80.0 | 0.1 | 0.1 | 927 | 922 | 1422 | 1435 |
| 5 | base | 5.903 | 5.731 | 91.1 | 80.0 | 0.1 | 0.1 | 926 | 919 | 1554 | 1366 |
| 6 | head | 5.806 | 6.004 | 82.1 | 80.1 | 0.1 | 0.1 | 934 | 934 | 1409 | 1644 |
| Median | | 5.855 | 5.823 | 80.6 | 80.0 | 0.1 | 0.1 | 944 | 933 | 1488 | 1417 |

Head was faster in 3 of these 6 pairs. The boot shows no measurable difference. Every run passed its checks with 0 script errors.

## Test areas

`area=building,geothermal,save,mirror,worldgen` plus smoke, all four runs at the same time so that they see the same load; another agent's suite ran beside them. Seconds from the start to the exit of the job.

| Round | Base, s | Head, s |
| --- | --- | --- |
| 1 | 304 | 303 |
| 2 | 287 | 298 |

Base 719 `ok` lines, head 722, all passed.

`verify.ps1 -Cmd suite` with `building,geothermal,save,mirror,worldgen,sweep_scripts,script_errors,coop,net_session,settlers,colony,sky_drops,meteor,depots,trade,daily_tasks,letters,roads,forage,finds,poi,forestry,fauna,world_reuse,declared_scripts,menus,intro`: 6 of 6 shards passed.

## The new checks fail when the code is wrong

Three faults at once in a throwaway worktree: `vents` moved to the first group, the first group set up twice, and `_fill_map` called on the main thread. `test=part_setup`: `3 FAILED`, each check by its own fault.

## Parts named in `build` and `_fill_map`

`git show <commit>:scripts/world/world.gd | sed -n '/^func build(/,/^func _exit_tree/p' | grep -oE "[a-z_]+\.setup" | grep -v terrain_view | sort -u | wc -l`: 13 on the base, 0 on the head.

## Round 2 script

```python
"""Boots base and head alternately (ABBA) inside one exclusive compute job."""
import os, subprocess, sys, tempfile
sp, head, base, godot = sys.argv[1:5]
order = [("base", base), ("head", head)]
for i in range(1, 7):
    for side, tree in (order if i % 2 else order[::-1]):
        with tempfile.TemporaryDirectory(dir=os.environ["LOCALAPPDATA"] + "/planet-colony-survivor/u", ignore_cleanup_errors=True) as user:
            r = subprocess.run([godot, "--headless", "--path", tree, "res://tests/test_runner.tscn", "--fixed-fps", "60", "--", "test=world_parts", "boot_steps=1"],
                capture_output=True, text=True, encoding="utf-8", errors="replace", env={**os.environ, "APPDATA": user})
        open(f"{sp}/r2_{side}{i}.txt", "w", encoding="utf-8").write(r.stdout + r.stderr)
        print(side, i, r.returncode, flush=True)
```
