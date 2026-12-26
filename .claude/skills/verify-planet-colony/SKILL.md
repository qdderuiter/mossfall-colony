---
name: verify-planet-colony
description: Drive the real Mossfall Colony game (Godot 4.8, 3D view over a hidden 2D Logic layer) to prove a change works. Use after changing gameplay, HUD, machines, world or art, to run the headless test areas and to capture the running game with real input (mining, walking, building ghosts, demo bases) as PNG evidence.
---

# Verify Mossfall Colony

The game is a desktop Godot app. A user touches the main menu, then a top-down 3D view with keyboard input (WASD move, Space/E use, B build, F load, C copy). Two harnesses already exist in the repo and this skill wraps them:

- `tests/test_runner.tscn`: headless logic checks, `ok` lines per check, ends with `ALL PASSED`.
- `tests/screenshot.tscn`: boots the real `scenes/main.tscn`, presses the real `p1_*` input actions, then writes a PNG. The `key=value` args are listed in the header of `tests/screenshot.gd`.

Everything goes through `tools/local-compute.ps1`, the repo's compute-slot wrapper (95% CPU and 80% RAM cap; lanes shared with other agents, at most 6 jobs at once on the owner's PC, with more slots on a PC with more RAM). Never start Godot directly.

## Launch

Nothing stays running: every drive is one launch that boots, acts, captures, and quits. Launch = one `verify.ps1` call (run from the repo root):

```powershell
powershell -NoProfile -File .claude/skills/verify-planet-colony/verify.ps1 -Cmd shot -Name mine-right -ShotArgs "seed=42 mine=right frames=240"
powershell -NoProfile -File .claude/skills/verify-planet-colony/verify.ps1 -Cmd tests -Areas minimap,hud
powershell -NoProfile -File .claude/skills/verify-planet-colony/verify.ps1 -Cmd suite
```

- Every call runs `--import` first (needed so new `class_name` scripts and assets register), unless only Markdown changed since the last one. A worktree without `.godot/` first gets the cache of the most recently imported worktree (`tools/seed-godot-cache.ps1`), so only changed assets are imported.
- `-ShotArgs` is one quoted, space-separated string of `key=value` pairs. A comma list or a PowerShell array silently becomes one bad argument and the capture shows the default scene.
- Ready = the script printed `RESULT: PASS`. A `shot` opens a real window for a few seconds (headless Godot writes no pixels).
- Exit code 0 pass, 1 fail, 75 no compute slot in time (nothing ran: retry, do not call it a failure).
- `-Cmd suite` runs every area, split into one shard per slot of the `suite` lane, side by side. `-Tier core|features|art|sweeps` or `-Areas a,b` narrows it and `-Shards N` sets the split. The first shard waits for 3.5 GB of free RAM and each further one until its start leaves 5 GB free (3.5 GB on a 16 GB PC), so a PC short of RAM runs them one after another, which takes about an hour in all. Areas with a failed check run once more when at most 2 other jobs run, because checks against the clock (frame budgets, co-op clocks) can fail while the shards crowd the CPU; the suite fails when a check fails there too, and a pass names the areas that needed the second run. `place_stroke` fails its frame-time checks next to other shards, so a suite of two or more shards runs it only once, after them, in that same quiet job. CI's art job also runs `python tests/test_power_cable.py`, which this does not.
- The suite skips every area that already passed on the same files, in any worktree, and names the ones it skipped. When nothing is left it starts no Godot. `-NoSkip` runs them too, for example when you suspect a flaky pass. The passes are in `%LOCALAPPDATA%\planet-colony-survivor\area-passes.sqlite`: per area, the key of [`tools/area_keys.py`](../../../tools/area_keys.py) that it last passed on. Only `-Cmd suite` reads and writes them. Don't edit the checkout while a suite runs: an area whose files changed by the end is not stored, but an edit that you undo before the end is not noticed.
- While a job runs, a terminal shows a block with the test area, the percentage, the time left and the failed checks so far. Redirected output, such as an agent's, gets the same as one line a minute. The time left comes from `AREA_SECONDS` in `tests/test_runner.gd` and corrects itself as areas finish; expect it to be rough on a busy PC. A capture's time left is the median of the last 30 that passed on this PC. An import or a `-Tests` run shows its step only.
- `-Cmd watch` shows this for every local job on the PC, whoever started it, until Ctrl+C. Redirected, it prints the state once and exits. A checkout from before this feature shows its area without a percentage.
- Teardown: none needed. The wrapper stops a job after 30 minutes, a suite shard after 120.

## Doctor

```powershell
powershell -NoProfile -File .claude/skills/verify-planet-colony/verify.ps1 -Cmd doctor
```

Read-only. Shows the Godot exe and version (must be 4.8), the repo commit and dirty-file count, whether `.godot/imported` exists, and the compute lanes. If every `general` slot is BUSY, wait or check `tools/local-compute.ps1 -Status -Tail 20` for a hung job before blocking. Godot is found via `GODOT_EXE`, else `Godot_v*-stable_win64_console.exe` next to the main checkout.

## Drive

Pick the feature file in [features/README.md](features/README.md), copy its `-ShotArgs`, run it. The harness pre-places the player (for example `mine=right` stands the player left of the nearest deposit, facing it, then holds `p1_use`), so the real mining code runs. Stable handles are the screenshot arg names and the `p1_*` input actions in `scripts/core/input_setup.gd` (`up down left right use build next prev demolish rotate cancel undo load quick_stack fish slow scan copy`).

Rules:
- Use the arg that exercises the real code path (`mine=`, `walk=`; `ghost=`, `fish=1` and `demo=1` only stage the state, so prove their input with the test area). Do not set state through test-only args when a real-input arg exists.
- `seed=42` for comparison shots. `frames=N` is the number of frames the harness waits; 60 fps, so mining a deposit needs about 240.
- For logic changes also run the matching test area: `-Cmd tests -Areas <area>`; areas are `tests/{core,features,art,sweeps}/test_<area>.gd`. Smoke always runs.
- While writing a test, `-Cmd tests -Tests <name>` runs only `_test_<name>`, without smoke. Run the area before reporting done.
- `colony=1`, `unlinked=1`, `paused=1`, `charge=` and `cables=` shots stage a paused game, so a `GAME PAUSED` card sits over the middle. That is expected.
- Open the PNG and describe what you see. A PASS only means the PNG exists and no `SCRIPT ERROR` was logged.

## Evidence

Each call writes `%LOCALAPPDATA%\planet-colony-survivor\verify\<yyyyMMdd-HHmmss>-<name>-<pid>\` holding `<name>.png` (shots), `tests.log` or one `shard-<n>.log` per suite shard (and `quiet.log` for the quiet job), plus a copy of the Godot log. It is outside the repo on purpose: `repo-hygiene.yml` rejects committed `tmp_*.png`.

Proof standard (matches COLLABORATION.md "Pull request images"):
- `logic` change: the new `ok` lines from `tests.log` and `ALL PASSED`.
- `UI` or `visual` change: one focused capture of the affected element, labeled Before (base revision) and After, same seed and zoom.
- Show the action and its result in the frame: for mining, the `+1 Iron ore` toast and the filled hotbar slot, not only the player.
- Verify side effects the screen shows (hotbar count, goal counter, power readout) and say what you read from them.
- A harness `demo=1` or `colony=1` base is built by `tests/screenshot.gd` helpers, not by playing: say so, and prefer `mine=`/`walk=` when the claim is about player input.

## Cleanup

Nothing is left running. Do not delete the evidence folder. The harness writes saves to `user://screenshot_saves`, never to the real saves. A `tests` or `suite` run gets an empty `user://` folder of its own and removes it afterwards, so it also starts from the default settings, like CI; a folder left by a run that was stopped from outside is removed by a later run once it is a day old. Never kill Godot by process name: other agents' jobs run in the other lane. If your own job hangs, find its pid with `-Status` and stop only that pid.

## Isolation

Instances run side by side only through the wrapper's slots. Test runs at the same time each have their own `user://`; captures share one. Rendered captures and `perf_report.tscn` timings share the owner's GPU and desktop: never use a capture for FPS numbers (use the `-Exclusive` perf job in COLLABORATION.md).

## Helpers

`verify.ps1`, invocation shown above: `-Cmd doctor|tests|suite|shot|watch`, `-Areas`, `-Tests`, `-Affected` (tests and suite: the areas [`tools/affected_areas.py`](../../../tools/affected_areas.py) picks for your changes since `origin/main`), `-Tier`, `-Shards`, `-NoSkip` (suite: also the areas that already passed on the same files), `-Name`, `-ShotArgs`. It copies the job log next to the evidence and fails a run whose log contains `SCRIPT ERROR` (the test runner fails itself on script errors too; this is the backstop).
