# Working together

How an agent works one ticket, from claim to merge. The shared rules (git, tests, GDScript, verification) are in [AGENTS.md](AGENTS.md). Dispatch, routing, quota and review dispatch are the coordinator's job, in [docs/coordinator.md](docs/coordinator.md).

## Responsibilities

| Owner | Scope |
| --- | --- |
| Claude | Everything except the rows below: gameplay, simulation, UI, HUD, camera, VFX, audio, save/load, co-op, docs, and ticket refinement |
| Codex | 3D models, rigs, animations, LODs, and their asset shaders |
| Gemini | Mockup images |

For shared assets, Codex supplies the asset and import settings, and Claude wires visual nodes, playback, simulation and persistence. Agree on shared file edits in the issue so each PR can merge independently.

## Story shape

One independently testable player outcome, about three listed files, at most three concrete acceptance bullets with one `check()` each in a single test function, and an evidence level. Asset creation and its runtime use are separate tickets so each can be verified on its own.

**Test policy:** lock simulation, saves, and player progression; never iterating art (no pixel/RGB/shader-string/vertex-normal assertions). Verify the look with screenshots. Tests run in 4 tiers via `-- tier=core|features|art|sweeps|all`. `core` (two shards), `features` (five shards) and `sweeps` (checks that generate many seeds) run in parallel on a PR, unless [its files pick fewer areas](#test-areas-of-a-pull-request); `art` runs on `main`, on asset/shader PRs, and when a test file that `test_runner.gd` loads changes.

## Start a session

1. Read the issue and check routing, dependencies, and claims. For a missing dependency, link it, name the required asset/node/behavior, and mark `status:blocked`.
2. Check `git worktree list` and `git branch -a --list "*<issue>*"`. Resume existing work and cancel duplicates. Otherwise claim with a signed issue comment giving branch, model, effort, and expected touched files, add `status:in-progress`, and recheck competing claims. Earliest claim wins. Create one isolated worktree/branch per issue from `origin/main`. Leave the main checkout (the owner's playtest copy) and other agents' checkouts alone.
3. Start at the ticket's effort. After two test or visual failures caused by reasoning complexity, raise it one step and record why in the PR. Record the model and effort you used in the PR.
4. Edit `README.md` only when controls, player-facing layout, or the art pipeline change.
5. **Checkpoint WIP before pausing or hitting quota limits:** commit work in progress on the ticket branch with a `[wip]` prefix (never commit `tmp_*.png*` or `__pycache__/`) and push the branch so work is never stranded uncommitted.
6. Push, open the PR with `Closes #<N>` and the evidence, keep the routing labels, and replace `status:in-progress` with `status:review`.

## Test areas of a pull request

[`tools/affected_areas.py`](tools/affected_areas.py) maps files whose effect stays within a few areas to those areas. When every changed file of a PR has an entry, CI runs only those areas plus smoke, as the one job `tests (affected)`. A `tests/<tier>/test_<area>.gd` picks its own area and the areas that extend it, unless `test_runner.gd` loads it (`test_models.gd`): then it runs every tier. Markdown picks only the areas that read it. A PR whose files all stay outside the game (documentation, `.claude/`, most of `.github/` and `tools/`, or the release files) starts no Godot: the job `tests (no game changes)` reports for it. Beside other files, those files add nothing. Any other file runs the full tiers, and so does a selection too long for one job. The full tiers include the seed sweeps only when the PR changes a script on the sweeps list or a file of an unknown kind. `tests (core)`, `tests (features)` and `tests (sweeps)` report either way, and a push to `main` runs every tier.

Every script under `scripts/` is either in that table or on its shared list, which runs everything; a test in `tools/test_affected_areas.py` fails otherwise. A script belongs on the shared list when its areas don't fit one job, when most of the game is built on it, or when you are unsure. An entry names every area that reaches its scripts, with one exception: the `scripts/audio/` and `scripts/ui/menu/` folder entries name the areas that check them, because sounds and widgets run almost everywhere. The sweeps list, `SWEEP_SCRIPTS`, holds every script Godot loads for the seed sweeps; the `sweep_scripts` area fails when one is missing. A new feature's folder, `scripts/features/<name>/`, gets one line. Locally, `verify.ps1 -Cmd tests -Affected` runs the same choice, and always includes the sweeps when that is everything.

A later push to the PR skips every area that passed on an earlier run and that no file changed since then reaches. `select-tiers` names the skipped areas in its log. A tier with fewer areas left takes fewer shards, and when nothing is left the job `tests (every area passed before)` reports without Godot. The picker's choice comes first: a selection too long for one job still becomes the full tiers, and the skipped areas then drop out of those. The job `store-passes` keeps the key of every area that passed ([`tools/area_keys.py`](tools/area_keys.py)) in the Actions cache of the PR; a PR without one reads the cache of `main`. A shared file changes every key, also when it arrives with a newer `main`, because CI tests the PR merged into `main`. A push to `main` and a manual run skip nothing. To run every area of a PR again, for example when you suspect a flaky pass, start this workflow by hand on its branch.

A PR with picked areas can break an area it did not run, which then shows on `main` after the merge. Whoever turned on that PR's auto-merge reads the `main` run and, when it is red, opens the fix or revert PR before starting other work. The coordinator checks that this happened.

## Cloud CI first and local compute

The repository is public, so free GitHub Actions (`ubuntu-latest`) does the parallel compute instead of the owner's PC:

- **`godot-tests.yml`**: Godot `4.8-stable` headless `--import` and `tests/test_runner.tscn` on every PR and push to `main`. Fails on a failed check, a missing `ALL PASSED`, or any `SCRIPT ERROR`. Logs are uploaded as artifacts; `workflow_dispatch` runs any tier.
- **`blender-export.yml`**: headless `python tools/blender/export_glb.py --asset <group>` when `tools/blender/**` changes or on dispatch; the `.glb` files are uploaded as artifacts.
- **`godot-screenshots.yml`**: manual sanity captures with `xvfb-run` and Mesa `lavapipe` (software Vulkan). Good for layout checks. Lighting and AA differ from the owner's RX 6650 XT, and software captures are **never** used for FPS (#283 stays local).
- **`godot-playtest-sim.yml`**: manual multi-day headless soak sims (e.g. `mode=spire`) with the log as an artifact.
- **`review-gate.yml`**: the required `review-approved` status; see [Review and merge](#review-and-merge).
- **`repo-hygiene.yml`**: Conventional Commit PR titles, no committed `tmp_*.png*` / `__pycache__/` / `*.pyc`, `tools/*.ps1` parse and analyzer checks, and a warning for open issues without routing labels.
- **`changelog.yml`** keeps one rolling `chore/changelog` PR with `## Unreleased`; **`release.yml`** (`release-please`) stays manual until a playable MVP.

Never run the full suite or a whole tier as one job: it holds a `general` slot for about an hour. Run it as shards with [`verify.ps1 -Cmd suite`](.claude/skills/verify-planet-colony/SKILL.md), which has a lane of its own; CI runs every tier on every push to `main`. Use `powershell -NoProfile -File tools/local-compute.ps1` for the affected test areas, captures, playtests, #283 hardware FPS, or to reproduce a CI failure. It routes jobs into lanes that share 95% of the CPU threads, with an 80% RAM cap. At most 6 jobs run at once on the owner's PC, all lanes together, and further ones wait: **`fast`** (1 slot: Blender exports and standalone `--import`), **`general`** (2 slots, 4 from 32 GB of RAM: tests and screenshots), **`suite`** (3 slots, 5 from 32 GB: the shards of a suite run; the first shard waits for 3.5 GB of free RAM, a further one until its start leaves 5 GB free, 3.5 GB on a 16 GB PC), **`soak`** (1 low-priority slot: `playtest_sim mode=spire`), and **`exclusive`** (`-Exclusive` or `perf_report.tscn`: drains every lane for clean FPS numbers). `verify.ps1` gives each test run a `user://` folder of its own; a test started with `local-compute.ps1` directly needs `-UserDir <new folder>`, or two runs at once share their saves. A worktree without `.godot/` starts from the import cache of the most recently imported worktree, so only changed assets are imported. `-ImportFirst` does nothing when only Markdown changed since the last import. Output streams to `%LOCALAPPDATA%\planet-colony-survivor\logs\`.

```powershell
powershell -NoProfile -File tools/local-compute.ps1 -Status -Tail 20
powershell -NoProfile -File tools/local-compute.ps1 -Label "import" -Exe godot -ArgList "--headless --path . --import"
powershell -NoProfile -File tools/local-compute.ps1 -Label "#N tests" -ImportFirst -Exe godot -ArgList "--headless --path . res://tests/test_runner.tscn --fixed-fps 60 -- area=power,drill"
powershell -NoProfile -File tools/local-compute.ps1 -Label "#N capture" -ImportFirst -Exe godot -ArgList "--path . --resolution 1600x900 --fixed-fps 60 res://tests/screenshot.tscn -- out=tmp.png seed=42 zooms=1.25 clean=both"
powershell -NoProfile -File tools/local-compute.ps1 -Label "#283 perf" -Exclusive -Exe godot -ArgList "--path . --resolution 1600x900 --fixed-fps 60 res://tests/perf_report.tscn -- seed=42"
```

`-ImportFirst` runs `--import` and your test or capture under one slot instead of queueing twice. Import after creating a worktree or switching/merging branches so Godot registers new `class_name` scripts. Run only the affected test areas with `-- area=<name>[,<name>]` (`smoke` always runs); areas are the files `tests/{core,features,art,sweeps}/test_<name>.gd`, with shared helpers in `tests/test_base.gd`. While working on one test, `-- test=<name>[,<name>]` runs only those `_test_<name>` functions. The wrapper stops each step after 30 minutes; raise `-MaxMinutes` only for a longer render or sim. Menu capture uses `tests/menu_screenshot.tscn` with `scene=menu|settings|multi|characters`. Use the screenshot script's args for region, dusk, movement, or a demo base, and capture everything a ticket needs in one launch per scene.

## Pull request images

**Capture only what verifies the change:** HUD work → the affected HUD element or screen; texture, material or model work → a close-up of the affected asset; lighting or time of day → that time-of-day view; invisible logic or audio → the passing `ok` lines (plus a short audio metric or listening note). No filler zooms, extra regions, or unrelated views.

| Level | Evidence |
| --- | --- |
| `logic` | Paste the new passing `ok` lines from the test log. |
| `UI` | One labeled Before and After capture of the affected HUD/screen only. |
| `visual` | Focused labeled Before and After of the affected asset, surface, or view (`seed=42`, one zoom and region unless the ticket names more). |

If the ticket names no level, use `logic` for invisible changes and `visual` for visible ones. Use the base revision for Before and the PR revision for After, with matching settings and reproduction steps. Use a rendered Godot window, because headless mode produces no screenshots. Inspect the images you describe and check they render in the PR. Name the commit you captured at. Captures stay valid after later commits or merges from `main` that don't change what they show. Embed the evidence in the PR and the linked issue before review. If captures are blocked, keep the PR in draft, record the blocker, and finish the pair before marking it ready.

## Review and merge

- The author opens the PR and stops. A separate reviewer (spawned by the coordinator, see [docs/coordinator.md](docs/coordinator.md#review-dispatch)) checks the diff, acceptance, evidence, and mergeability against rules read from `origin/main`. For images it starts with the UI After or the visual After (at 1.25× when the ticket asks for several zooms) and opens others only if needed.
- Review starts as soon as the PR is ready, while CI runs. Auto-merge waits for the required checks, so the reviewer doesn't wait for or rerun them.
- **Only these block:** a code bug shown by a failing test, command output or an exact code path; an unmet acceptance bullet; required evidence that is missing or misleading; a merge conflict. Wording, typos, PR text and capture commits that don't mislead are listed as notes under an approval, and the coordinator fixes them.
- A branch that is only behind `main` is fine. Merge `main` in only to resolve a conflict or when the PR needs a change from it.
- The reviewer posts one comment whose **first line** is either `APPROVED @ <full or short head sha>` or `CHANGES NEEDED`, with reasons below it. The approval turns the required `review-approved` check green. Only merges from `main` may follow the approved commit; any other new commit needs a new review.
- Save-format, co-op networking and release-pipeline PRs need a [second approval](docs/coordinator.md#review-dispatch): the first reviewer leaves auto-merge off.
- **A PR that is done and reviewed merges by itself (owner, 2026-12-24).** This covers every PR, with or without a ticket, from any agent or thread: don't ask the owner first. Done means everything the ticket or request asks for is in the PR: acceptance met, required evidence embedded, no placeholder standing in for a missing asset, and any owner check the ticket names (a mockup pick, a prototype playtest) passed. Reviewed means approved as above, twice where a second approval is needed. Such a PR has squash auto-merge on (`gh pr merge --squash --auto --delete-branch`) and merges once `conventional-pr`, `tests (core)`, `tests (features)` and `review-approved` are green. After merge, remove `status:review` and the ticket worktree.
- A PR that is not done stays in draft, or has auto-merge off, and says what is missing. Merging a PR that is not done or not reviewed is the owner's decision. If evidence or checks cannot be verified, the PR stays open. Approval does not replace the owner's mockup gate.

## Model contract

Use the [art reference](docs/art-direction/reference.png), the [house style anchor and modeling direction rules](docs/art-direction/README.md#house-style-anchor), and the existing Blender generators. One cell is 1.47 m (`scripts/world/space.gd`). Use Blender Z up, front -Y, exporting Y up, front +Z. Ground the origin at the footprint center unless the asset needs a different pivot. Keep `snake_case` names and `anim_`, `lamp_`, and `emit_` identifiers so Godot runtime hookups can use them. Match the 60/30/10 palette in `tools/blender/building_models.py` (`IVORY` hull, `CHARCOAL`/`BRUSHED` framing, `ORANGE`/`CYAN` accents), use a base/body/crown hierarchy with `>= 0.04 m` readable features, and separate adjacent `IVORY` parts with trim or recesses. Avoid ink outlines, cel-shading, grunge noise, text/decals, and coplanar faces. Check mesh/material/draw cost against an equivalent asset (`tests/perf_report.tscn`) and verify shadows and animation at gameplay zoom. Commit intended outputs and their import metadata.
