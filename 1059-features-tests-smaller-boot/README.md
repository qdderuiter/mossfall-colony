# Features tests that read no HUD boot only what they need (#1059)

Base is 645a5d38 on main, head is db43bcbe. Local numbers are from the owner's PC, headless, in the compute wrapper's exclusive lane. The CPU was 39% busy when the job started, just after another agent's jobs had drained. The scripts are those of #1058, with the CI one reading the features shards.

## The 10 touched areas, base against head

`bench_areas.py` with `area=barks,daily_tasks,labels,letters,medals,pause,rain_fog,settlers,sit,wind_turbine`, two alternating runs per side. The runner adds `smoke` itself. Whole output: `areas_bench.txt`.

| Run | Side | Tests s | Process s | Boots | In boot gaps s | ok lines | FAIL lines |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 0 | head | 80.5 | 83.9 | 41 | 48.9 | 333 | 0 |
| 1 | base | 101.2 | 104.3 | 41 | 67.0 | 333 | 0 |
| 2 | base | 100.8 | 103.6 | 41 | 66.6 | 333 | 0 |
| 3 | head | 80.0 | 82.8 | 41 | 48.4 | 333 | 0 |

The sorted `ok` lines of the four runs are identical. The first boot of a process is in the sums, about 7 s on both sides.

| Boot (head) | Boots in a run | Median gap, run 0 and run 3 |
| --- | --- | --- |
| every step | 26 | 1.369 s, 1.354 s |
| `world, players, goals` | 11 | 0.137 s, 0.125 s |
| `world, players, goals, camera` | 1 | 0.300 s, 0.315 s |
| `world, players, goals, camera, lamps` | 2 | 0.169 s, 0.170 s |
| `world, views, players, goals, camera` | 1 | 0.974 s, 0.846 s |

On base all 41 boots build every step: median gap 1.343 s and 1.339 s.

## CI, features shards

`ci_boots.py <run id>`, whole output in `ci_runs.txt`.

| Run | Side | Event | Summed test time | Boots | Every step: count, median gap | `world, players, goals`: count, median gap | Wall and runner-minutes |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 51769963490 | base | push to main, all tiers | 1510.5 s | 249 | 249, 1.66 s | | 9.8 and 46.2 |
| 51771119176 | base | dispatch, features tier | 1382.0 s | 249 | 249, 1.55 s | | 6.8 and 25.4 |
| 51772034002 | head | dispatch, features tier | 1431.3 s | 249 | 234, 1.62 s | 11, 0.18 s | 6.8 and 26.4 |
| 51772036925 | head | dispatch, features tier | 1379.5 s | 249 | 234, 1.59 s | 11, 0.16 s | 6.4 and 25.3 |

The CI sums show no measurable difference. Two runs of the same base commit differ by 128 s, and the local saving is about 21 s.

## Footprints was moved and put back

A first head (fda27df6) also moved `_test_footprints`. Its own frame cost check then read 0.137 and 0.138 ms against 0.085 ms on base, twice each, on this PC. The check lines were otherwise identical (338 ok, no FAIL). CI showed no such gap: 0.064 and 0.099 ms on base, 0.061 and 0.062 ms on that head. The cause is not known. The timed code also sets parameters on the meadow's material, and the smaller boot has no meadow. The move saved about 0.25 s, so the test keeps the full boot. Those runs are in `areas_bench_with_footprints_moved.txt`.
