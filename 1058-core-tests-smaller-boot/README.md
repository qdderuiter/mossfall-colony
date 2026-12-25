# Core tests that read no view boot only the simulation (#1058)

Base is 0fc32f50 on main, head is 0dc7e970. Local numbers are from the owner's PC, headless, in the compute wrapper's exclusive lane, so no other wrapper job ran beside them. The CPU was 17% to 22% busy when the jobs started. A run of the tool tests (43 s) ran beside run 0 of the area comparison, which is a head run.

## What a moved test function boots

22 test functions in 12 core areas moved, with 24 boot calls that make 25 boots in a run.

| Boot | Boots in a run | Repeat boot, median of 25 | Range |
| --- | --- | --- | --- |
| every step, as before | | 1.315 s | 1.263 to 1.548 |
| `world, players, goals` | 22 | 0.122 s | 0.120 to 0.153 |
| `world, views, players, goals` | 2 | 0.823 s | 0.811 to 1.025 |
| `world, players, goals, camera, lamps` | 1 | 0.153 s | 0.151 to 0.191 |

Made with `bench_boots.py`: 5 processes, each with one first boot and then 5 rounds of one repeat boot per kind. `boot_bench.txt` has every boot. `boot_bench.gd` is the scene, run as `tests/tmp_boot_bench.tscn` and not committed.

## Per step

`python tools/boot_needs.py --times steps.log`, where `steps.log` is one process with `boot_steps=1`. The whole output, with one line per boot call, is `boot_needs_report.txt`. A function counts for a step when one of its boots reads a part the step makes, or when its text cannot tell what it reads.

| Step | Needs | Repeat boot, median of 5 | core functions that need it | features functions that need it |
| --- | --- | --- | --- | --- |
| `scene` | - | 0.015 s | 58 | 160 |
| `world` | - | 0.102 s | 58 | 160 |
| `light` | world | 0.000 s | 34 | 141 |
| `views` | world | 0.687 s | 36 | 144 |
| `traffic` | views | 0.001 s | 34 | 141 |
| `cover` | views | 0.405 s | 34 | 142 |
| `map_views` | views | 0.024 s | 34 | 142 |
| `decor` | cover | 0.000 s | 34 | 141 |
| `effects` | views | 0.000 s | 34 | 141 |
| `players` | world | 0.015 s | 36 | 149 |
| `goals` | world | 0.002 s | 38 | 145 |
| `camera` | players | 0.000 s | 35 | 147 |
| `lamps` | camera | 0.029 s | 35 | 143 |
| `weather` | camera | 0.009 s | 34 | 141 |
| `travel` | camera | 0.000 s | 34 | 141 |
| `sound` | camera | 0.013 s | 34 | 141 |
| `pause_menu` | world | 0.001 s | 34 | 141 |
| `coop` | views players goals pause_menu | 0.000 s | 34 | 141 |
| `sleep` | goals | 0.000 s | 34 | 141 |
| `creative` | players | 0.004 s | 34 | 141 |
| `photo` | camera | 0.001 s | 34 | 141 |
| `intro` | light views effects camera sound | 0.000 s | 34 | 141 |
| `hud` | - | in `scene` | 35 | 146 |

## The 12 touched areas, base against head

`bench_areas.py` runs `area=big_water,building,crystals,drill,goals,mirror,power,save,spire,storage,weather,worldgen` on both checkouts in turn. The test time runs from the first area line to `ALL PASSED`. Two runs per side, on the owner's word that two are enough. The runner adds the `smoke` area itself.

| Run | Side | Start | Tests s | Process s | Boots | In boot gaps s | ok lines | FAIL lines |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 0 | head | 09:35:18 | 163.8 | 167.1 | 50 | 85.8 | 1037 | 0 |
| 1 | base | 09:38:05 | 206.1 | 209.5 | 50 | 117.6 | 1037 | 0 |
| 2 | base | 09:41:35 | 201.4 | 204.6 | 50 | 114.7 | 1037 | 0 |
| 3 | head | 09:44:59 | 160.7 | 163.8 | 50 | 83.4 | 1037 | 0 |

base, 2 runs: tests 203.8 (201.4 to 206.1) s, process 207.1 (204.6 to 209.5) s, boot gaps 116.2 (114.7 to 117.6) s
   boots of [all]: 50 a run, median gap 1.352 s (run medians 1.336 to 1.367), 116.2 s a run
head, 2 runs: tests 162.2 (160.7 to 163.8) s, process 165.4 (163.8 to 167.1) s, boot gaps 84.6 (83.4 to 85.8) s
   boots of [all]: 25 a run, median gap 1.421 s (run medians 1.415 to 1.428), 63.5 s a run
   boots of [world, players, goals]: 22 a run, median gap 0.127 s (run medians 0.123 to 0.130), 18.8 s a run
   boots of [world, players, goals, camera, lamps]: 1 a run, median gap 0.617 s (run medians 0.572 to 0.662), 0.6 s a run
   boots of [world, views, players, goals]: 2 a run, median gap 0.827 s (run medians 0.827 to 0.827), 1.7 s a run

| Area | Base median s | Head median s |
| --- | --- | --- |
| smoke | 12.9 | 12.2 |
| big_water | 11.2 | 6.4 |
| building | 13.1 | 10.9 |
| crystals | 1.8 | 0.3 |
| drill | 24.9 | 21.9 |
| goals | 5.2 | 2.5 |
| mirror | 8.9 | 7.5 |
| power | 10.4 | 3.1 |
| save | 15.6 | 9.6 |
| spire | 2.2 | 0.5 |
| storage | 31.9 | 28.4 |
| weather | 4.2 | 2.5 |
| worldgen | 61.2 | 56.5 |

The test time fell by 41.6 s (20%), from 203.8 s to 162.2 s. The time in boot gaps fell by 31.6 s. A boot gap is the time from the log line before a boot to its `World seed:` line, so it ends when the boot ends. The other 10 s is inferred, not measured: after a smaller boot the test's frames and the freeing of the run have fewer nodes to handle. What limits the rest is the tests' own frames and the 25 boots of every step that are left in these areas.

Both sides printed 1037 `ok` lines and no `FAIL` line, and made 50 boots.

## CI, core shards

`ci_boots.py <run id>`, output in `ci_runs.txt`. The test time of a shard runs from `Running test tier` to `ALL PASSED`.

| Run | Commit | Event | Summed test time | Boots | Boots of every step: count, median gap | `world, players, goals`: count, median gap | Core jobs, runner-minutes | Wall and runner-minutes, all successful jobs |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 51754601895 | base | push to main, all tiers | 436.0 s | 78 | 78, 1.60 s | | 8.1 | 9.3 and 45.5, 13 jobs |
| 51756395678 | base | dispatch, core tier | 443.5 s | 78 | 78, 1.66 s | | 8.2 | 4.9 and 8.3, 6 jobs |
| 51756697183 | head | dispatch, core tier | 265.0 s | 78 | 51, 1.12 s | 22, 0.12 s | 5.2 | 3.1 and 5.4, 6 jobs |
| 51757934257 | head | dispatch, core tier | 302.1 s | 78 | 51, 1.31 s | 22, 0.14 s | 5.8 | 3.9 and 6.0, 6 jobs |

The other kinds on head, in both runs: `world, views, players, goals` 2 boots (0.53 s and 0.61 s), `world, players, goals, camera, lamps` 1 boot (0.75 s and 0.71 s), and the two smaller boots of `test_world_reuse.gd`, `camera` and `world, players` (0.15 s and 0.12 s). On base those two print no `Built only:` line, so they count as boots of every step there.

The CI sums fell by more than the boot gaps did (about 83 s). A boot of every step also had a shorter gap in the head runs, 1.12 s and 1.31 s against 1.60 s and 1.66 s, and this change does not touch that boot. So the head runs had faster runners, and the CI sums show the direction. The local comparison is the measurement. The base runs were made on a temporary branch at 0fc32f50 (the dispatch) and by the push of 0fc32f50 to main.

## Left on the boot of every step

- `test_game_rules.gd` `_test_rules_change_the_world`: its second boot loads a save as a co-op mirror, and `main.gd` says an online session needs the whole run.
- `test_seasons.gd` `_test_shipped_path`: reads `main.hud`.
- `test_world_reuse.gd` `_test_boot_steps`: tests the boot of every step.
- 13 core functions and 23 features functions need everything for one reason only: they fetch the player with `main.get_node("Logic/Objects/Player1")`. The script stays literal there, as the ticket asks. They are candidates once a test can ask for the player another way.
