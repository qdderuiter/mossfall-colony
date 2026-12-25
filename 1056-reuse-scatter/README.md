# A repeat boot reuses the meadow scatter (#1056)

Base is 177a4b33 on main, head is 8e7d4a67. Owner's PC, headless, compute wrapper's exclusive lane, so no other wrapper job ran beside it. The CPU was 26% busy when the job started.

## Repeat boot, step printing off

Seed 42, one first boot and 5 repeat boots per run, in the order the runs were made. Seconds.

| Run | Side | First boot | Repeat boots | Median |
| --- | --- | --- | --- | --- |
| 0 | head | 7.412 | 1.388, 1.351, 1.313, 1.307, 1.339 | 1.339 |
| 1 | base | 7.025 | 2.576, 2.716, 2.331, 2.490, 3.020 | 2.576 |
| 2 | base | 6.954 | 2.395, 2.446, 2.626, 2.657, 2.652 | 2.626 |
| 3 | head | 7.725 | 1.472, 1.406, 1.365, 1.338, 1.358 | 1.365 |
| 4 | head | 7.130 | 1.306, 1.304, 1.325, 1.313, 1.311 | 1.311 |
| 5 | base | 6.786 | 2.706, 2.595, 2.622, 2.713, 2.696 | 2.696 |
| 6 | base | 6.992 | 2.409, 2.669, 2.317, 2.360, 2.369 | 2.369 |
| 7 | head | 6.739 | 1.253, 1.355, 1.336, 1.308, 1.323 | 1.323 |
| 8 | head | 6.848 | 1.342, 1.320, 1.251, 1.294, 1.256 | 1.294 |
| 9 | base | 6.701 | 2.590, 2.608, 2.470, 2.429, 2.683 | 2.590 |

Median of 25 repeat boots: base 2.595 s (2.317 to 3.020), head 1.323 s (1.251 to 1.472). Median of the 5 first boots: base 6.95 s (6.70 to 7.03), head 7.13 s (6.74 to 7.73). The first boot has no stored scatter to use.

## Boot steps

The table of #1055: mean of 5 repeat boots in one process per side, `boot_steps=1`.

| Step | Before mean s | Range s | Share | After mean s | Range s | Share |
| --- | --- | --- | --- | --- | --- | --- |
| scene and HUD | 0.0153 | 0.0150 to 0.0156 | 0.6% | 0.0151 | 0.0150 to 0.0153 | 1.1% |
| map | 0.0025 | 0.0024 to 0.0026 | 0.1% | 0.0025 | 0.0023 to 0.0026 | 0.2% |
| terrain | 0.0036 | 0.0035 to 0.0036 | 0.1% | 0.0036 | 0.0035 to 0.0036 | 0.3% |
| world parts | 0.0000 | 0.0000 to 0.0000 | 0.0% | 0.0000 | 0.0000 to 0.0000 | 0.0% |
| water collision | 0.0385 | 0.0373 to 0.0391 | 1.5% | 0.0380 | 0.0376 to 0.0385 | 2.9% |
| sheet ranks | 0.0497 | 0.0491 to 0.0512 | 2.0% | 0.0490 | 0.0488 to 0.0493 | 3.7% |
| deposit and tree tilesets | 0.0016 | 0.0016 to 0.0017 | 0.1% | 0.0016 | 0.0016 to 0.0017 | 0.1% |
| deposit tiles | 0.0058 | 0.0055 to 0.0059 | 0.2% | 0.0057 | 0.0055 to 0.0058 | 0.4% |
| plants, finds, sites, vents and animals | 0.0010 | 0.0009 to 0.0011 | 0.0% | 0.0009 | 0.0009 to 0.0010 | 0.1% |
| first buildings or save, terrain into the tree | 0.0004 | 0.0004 to 0.0004 | 0.0% | 0.0004 | 0.0004 to 0.0004 | 0.0% |
| light | 0.0001 | 0.0001 to 0.0002 | 0.0% | 0.0001 | 0.0001 to 0.0001 | 0.0% |
| views | 0.6887 | 0.6831 to 0.6934 | 27.7% | 0.6988 | 0.6847 to 0.7135 | 53.1% |
| road, truck, trade ship and cable views | 0.0011 | 0.0011 to 0.0011 | 0.0% | 0.0012 | 0.0011 to 0.0016 | 0.1% |
| meadow | 1.4695 | 1.4011 to 1.5532 | 59.0% | 0.2961 | 0.2739 to 0.3121 | 22.5% |
| shore | 0.1087 | 0.1028 to 0.1263 | 4.4% | 0.1046 | 0.1031 to 0.1096 | 7.9% |
| footprint and forage views | 0.0042 | 0.0040 to 0.0045 | 0.2% | 0.0042 | 0.0041 to 0.0045 | 0.3% |
| finds view | 0.0013 | 0.0012 to 0.0014 | 0.1% | 0.0013 | 0.0012 to 0.0013 | 0.1% |
| site view | 0.0008 | 0.0007 to 0.0010 | 0.0% | 0.0007 | 0.0007 to 0.0008 | 0.1% |
| vent view | 0.0092 | 0.0087 to 0.0106 | 0.4% | 0.0089 | 0.0087 to 0.0096 | 0.7% |
| sky drop and forestry views | 0.0000 | 0.0000 to 0.0000 | 0.0% | 0.0000 | 0.0000 to 0.0001 | 0.0% |
| fauna view | 0.0086 | 0.0085 to 0.0088 | 0.3% | 0.0082 | 0.0079 to 0.0085 | 0.6% |
| milestone decor | 0.0000 | 0.0000 to 0.0000 | 0.0% | 0.0000 | 0.0000 to 0.0000 | 0.0% |
| juice and vein sparkle | 0.0002 | 0.0002 to 0.0002 | 0.0% | 0.0002 | 0.0002 to 0.0002 | 0.0% |
| players | 0.0151 | 0.0149 to 0.0153 | 0.6% | 0.0147 | 0.0139 to 0.0152 | 1.1% |
| stats, goals and sleep | 0.0019 | 0.0018 to 0.0019 | 0.1% | 0.0018 | 0.0018 to 0.0018 | 0.1% |
| camera, status lamps and settler bubbles | 0.0292 | 0.0286 to 0.0313 | 1.2% | 0.0296 | 0.0294 to 0.0298 | 2.2% |
| weather effects | 0.0092 | 0.0088 to 0.0098 | 0.4% | 0.0089 | 0.0087 to 0.0093 | 0.7% |
| beacon fade and ambience | 0.0027 | 0.0004 to 0.0062 | 0.1% | 0.0015 | 0.0004 to 0.0060 | 0.1% |
| music | 0.0150 | 0.0122 to 0.0174 | 0.6% | 0.0127 | 0.0114 to 0.0160 | 1.0% |
| pause menu | 0.0007 | 0.0006 to 0.0009 | 0.0% | 0.0006 | 0.0005 to 0.0006 | 0.0% |
| coop | 0.0003 | 0.0003 to 0.0004 | 0.0% | 0.0003 | 0.0003 to 0.0003 | 0.0% |
| sleep fade and dawn card | 0.0003 | 0.0002 to 0.0004 | 0.0% | 0.0002 | 0.0002 to 0.0003 | 0.0% |
| creative panel | 0.0036 | 0.0035 to 0.0038 | 0.1% | 0.0035 | 0.0034 to 0.0035 | 0.3% |
| photo mode | 0.0008 | 0.0008 to 0.0008 | 0.0% | 0.0008 | 0.0007 to 0.0008 | 0.1% |
| intro | 0.0000 | 0.0000 to 0.0000 | 0.0% | 0.0000 | 0.0000 to 0.0000 | 0.0% |
| all steps | 2.4895 | | 100% | 1.3157 | | 100% |

What is left in the meadow step on head is mostly the yard's soil. That is from an earlier split with temporary prints on a busy PC: plants about 80% of the base step, yard soil 14%, edge cover 6%, building the MultiMeshes under 1%.

## Negative control

With the building, road, path and soil inputs taken out of the key, the three checks for one building, one road and one path failed and the other boot checks passed.

## CI

7 core and features shards per run (2 core, 5 features). The gap is from the last log line before a boot to its `World seed:` line. `ci_runs.txt` has every shard.

| Run | Commit | Summed test time | Boots | Median boot gap |
| --- | --- | --- | --- | --- |
| 51736428445 | base | 2202.4 s | 319 | 3.73 s |
| 51735926784 | base | 2034.5 s | 319 | 3.37 s |
| 51737903718 | head | 1639.3 s | 321 | 1.32 s |
| 51738665334, the PR's own | head | open | open | open |

## Rerun

Copy `boot_bench.gd` to `tests/tmp_boot_bench.gd` in a head and a base worktree and make a scene with it. Run `python bench.py <godot> <head worktree> <base worktree>` through `tools/local-compute.ps1 -Exclusive`, then `python table.py <its output>`. `python ci_boots.py <run id>...` prints the CI numbers.
