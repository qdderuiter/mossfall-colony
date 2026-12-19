# Working together

Before planning or implementation, check [open issues](https://github.com/qdderuiter/planet-colony-survivor/issues). Work through **active milestone tickets first** (currently `MVP — Playable Colony & Mood`), then remaining ready tickets in P1, P2, P3 order and numeric sequence. The owner can override routing or priority. Skip trackers, blocked tickets, and existing claims.

**Delegated one ticket?** Read your issue, [Responsibilities](#responsibilities), [Start a session](#start-a-session), [Cloud CI & local compute](#cloud-ci-first-godot-480--thin-local-compute), [Pull request images](#pull-request-images), and the applicable technical notes in [CLAUDE.md](CLAUDE.md) or [Model contract](#model-contract). The coordinator handles backlog and quota. Start with the issue's listed files, search for symbols with `rg`, and open only relevant ranges. In particular, find the relevant `_test_*` function before opening `tests/test_runner.gd`. Narrow reads save quota and keep unrelated logic out of context.

## Responsibilities

| Owner | Scope |
| --- | --- |
| Claude | Gameplay, simulation, power, production, logistics, AI, save/load, co-op, docs, and ticket refinement |
| Gemini | UI, HUD, menus, accessibility, camera, VFX, audio, catalogs, and Godot visual hookups |
| Codex | Blender assets, rigs, animations, LODs, asset shaders, cinematics, and art direction |

For shared assets, Codex supplies the asset and import settings, Gemini wires visual nodes and playback, and Claude wires simulation and persistence. Agree on shared file edits in the issue so each PR can merge independently.

## Automatic routing & delegation protocol (T3 Code)

- Use the issue's `## Routing` provider, model, and effort. Match its `agent:*`, `model:*`, and `effort:*` labels. **GitHub milestone + labels are the sole source of truth for dispatch.** **For the playable MVP, every Gemini ticket uses `antigravity` / `gemini-helium` with `thought_level` and label `model:gemini-helium`.** Keep the ticket's effort. This gives the backlog one Gemini default while keeping separate provider quota available for gameplay and art.
- **Claude quota pooling (single policy):** `claude-sonnet-5-5` tickets may run on `antigravity` or `claudeAgent` interchangeably—prefer the provider named on the ticket and fall back to the other when rolling or weekly quota runs low.
- Execute directly when the current session matches. Otherwise check `orchestrator_capabilities` before the first `delegate_task`, use `isolation: "worktree"`, and pass only the issue, files, acceptance checks, and evidence. Use `thought_level` on Antigravity, `effort` on Direct Claude, and `reasoningEffort` on Codex. Changing the coordinator's model replays its history and costs quota.
- Use up to two active delegates per provider (`antigravity`, `claudeAgent`, `codex`). The owner can raise that to three. Finish open PRs as rolling or weekly quota runs low, and resume the same model after reset.
- **Hot-file serialization (across all providers):** run tickets touching the same hot file one at a time. This applies to `scripts/ui/hud.gd` (so two Gemini slots mean at most one `hud.gd` ticket plus one non-HUD ticket), `scripts/main.gd`, `tests/test_runner.gd` (until #357 lands), `tests/screenshot.gd`, and shared core files when overlapping (`items.gd`, `recipes.gd`, `player.gd`, `stopgap_views.gd`). List expected touched files in the claim comment. Only edit `README.md` when controls or player-facing layout actually change.
- Start at the listed effort. After two test or visual failures due to reasoning complexity, raise it one step and record why in the PR.
- **Assets — cheapest model that meets the reference (MVP first):** start Codex asset tickets at the listed effort; use `gpt-6.1-terra` for single meshes/shaders and `gpt-6.3-astra` only for rigs, multi-clip animation, or cinematics. Record the model and effort in the PR. The first version is playable and matches silhouette, palette, and scale; detail passes are separate later tickets.
- **Codex mockup gate (active milestone only):** if the highest-priority ready Codex ticket **in the active milestone** has `needs:mockup` or an unchecked Nano Banana box, start its gate immediately. Send a structured brief using the [Nano Banana mockup brief template](docs/art-direction/README.md#nano-banana-mockup-brief-template) with the [art reference](docs/art-direction/reference.png) attached (clean 3D Blender-style render, no ink outlines, 60/30/10 palette) to `image-generator` (Nano Banana). Show the owner, save the approved PNG under `docs/art-direction/mockups/<issue>.png`, switch to `mockup:approved`, then dispatch. Approval catches art-direction mismatches before expensive asset work.

### Coordinator model choices

- Coordinate on Direct Claude Sonnet 5.5 at medium. Use Opus for planning or workflow changes. No separate Gemini orchestrator is needed because tickets specify their own routing.
- Use Direct Claude Haiku 5.5 at medium for summaries, routine drafts and ticket refinement, with context below 100k. If confidence is below 4/5, scope exceeds three files or touches a shared contract/save schema, or context approaches 100k, send a compact second-opinion request. Use Antigravity Sonnet 5.5 at low for gameplay or architecture and Helium at low for UI or scenes. Use Antigravity Opus 5.5 at medium only when Sonnet identifies a cross-cutting design gap.
- Follow issue routing for heavier gameplay and art. Direct Claude covers small gameplay loops and Claude quota spillover when ticket routing allows it. Check both rolling and weekly limits.
- Hand off at a clean checkpoint around 180k–250k context to avoid context drift. Record issue, branch, SHA, routing, passing commands, remaining checks, next step and gotchas in `docs/handoffs/<issue>-<slug>.md`. Resume from that file and the ticket in a fresh session. Remove temporary handoffs after merge.

## Auto-drafting tickets & backlog re-prioritisation

When an owner question implies a nontrivial change, offer to draft a ticket using the matching [.github issue template](.github/ISSUE_TEMPLATE). Draft Haiku-first. After adding issues, use Haiku to collect the backlog and Antigravity Sonnet at low to check priority, dependencies and routing. Sync issue titles, routing labels, [the manifest](docs/routing-manifest.md), and trackers #97 and #183 as applicable. Opus can assess major dependency shifts.

## Story shape

One independently testable player outcome, about three listed files, at most three concrete acceptance bullets with one `check()` each in a single test function, and an evidence level. Split asset creation from its runtime use so each can be verified independently. **Test policy:** lock simulation, saves, and player progression—never iterating art (no pixel/RGB/shader-string/vertex-normal assertions). Verify look with screenshots. Tests run in 3 tiers via `-- tier=core|features|art|all` (`core` and `features` run in parallel on every PR; `art` runs on `main` and asset/shader PRs). For oversized stories, have Haiku draft small children from issue text, check they stand alone, post each with `Split from #N`, then close the parent with the links.

## Start a session

1. Read the issue and check routing, dependencies, and claims. For a missing dependency, link it, name the required asset/node/behavior, and mark `status:blocked`.
2. Check `git worktree list` and `git branch -a --list "*<issue>*"`. Resume existing work and cancel duplicates. Otherwise claim with a signed issue comment giving branch, model, effort, and expected touched files, add `status:in-progress`, and recheck competing claims. Earliest claim wins. Create one isolated worktree/branch per issue from `origin/main`. Keep the main checkout for playtesting and leave other agents' checkouts alone.
3. **Checkpoint WIP before pausing or hitting quota limits:** commit work-in-progress on the ticket branch with a `[wip]` prefix (never commit `tmp_*.png*` or `__pycache__/`) and push the branch to `origin` so tokens are never stranded uncommitted.
4. Run the required checks and capture evidence. Link the PR with `Closes #<N>`, keep routing labels, and replace `status:in-progress` with `status:review`.

For a manual setup, `powershell -NoProfile -File tools/setup-agents.ps1` prepares the sibling agent checkouts from the main checkout.

## Cloud CI first (Godot 4.8.0) & thin local compute

Because this repository is public, **free GitHub Actions (`ubuntu-latest`)** handles parallel multi-agent compute instead of queueing on the owner's PC:

- **`.github/workflows/godot-tests.yml`** — runs Godot `4.8-stable` Linux headless `--import` and `tests/test_runner.tscn` on every PR and push to `main` (parallel `core`/`features` matrix; `art` runs on `main` and asset/shader PRs; manual `workflow_dispatch` supports choosing any tier). Uploads logs as artifacts.
- **`.github/workflows/blender-export.yml`** — runs headless `python tools/blender/export_glb.py --asset <group>` (via `bpy`, `pillow`, `numpy`) when `tools/blender/**` changes or on manual dispatch, uploading exported `.glb` files as artifacts.
- **`.github/workflows/godot-screenshots.yml`** — manual `workflow_dispatch` sanity captures via `xvfb-run` + Mesa `lavapipe` (software Vulkan). Good for layout/regression checks; lighting/AA can differ from hardware RX 6650 XT and **never** use software captures for FPS (`#283` stays local).
- **`.github/workflows/godot-playtest-sim.yml`** — manual `workflow_dispatch` runner for long multi-day headless soak sims (e.g. `mode=spire`), uploading the simulation log as an artifact so long runs never stall the owner's PC.
- **`.github/workflows/repo-hygiene.yml`** — validates **Conventional Commit PR titles** (and warns on non-conventional branch names), blocks committed `tmp_*.png*` / `__pycache__/` / `*.pyc` on PRs, and warns on open non-tracker issues missing routing labels.
- **`.github/workflows/changelog.yml`** — generates a concise `## Unreleased` `CHANGELOG.md` from commits on `main` and keeps one rolling PR (`chore/changelog`) updated. No tags or GitHub Releases are cut until a playable MVP is ready.
- **`.github/workflows/release.yml`** — `release-please` kept on manual `workflow_dispatch` only, ready to activate SemVer tags and GitHub Releases post-MVP.

**Branch, commit & merge convention:** never push directly to `main`. Branch from `origin/main` as `<type>/<slug>` (`feat/`, `fix/`, `chore/`, `docs/`, `test/`, `refactor/`, `perf/`, `ci/`), write Conventional Commits (`feat(power): ...`, `fix(save): ...`, `chore(ci): ...`), and **squash-merge** PRs into `main` so SemVer bumps and `CHANGELOG.md` stay clean.

**Default agent flow:** edit in your worktree → push branch / open PR → let CI run in parallel → Haiku reviewer checks the CI run and artifacts directly. Use `powershell -NoProfile -File tools/local-compute.ps1` only for local playtesting, `#283` hardware FPS checks, final visual sign-off, or reproducing a CI failure. The wrapper routes jobs into lanes (auto-detected unless `-Lane` is passed) within a dynamic 80% CPU/RAM cap: **`fast`** (1 slot: Blender exports & standalone `--import`), **`general`** (2 concurrent slots: tests/screenshots), **`soak`** (1 isolated low-priority slot: `playtest_sim mode=spire`), and **`exclusive`** (`-Exclusive` or `perf_report.tscn`: drains all lanes for clean FPS timings). All output is tee'd live to `%LOCALAPPDATA%\planet-colony-survivor\logs\`; inspect with `-Status -Tail 20`.

```powershell
powershell -NoProfile -File tools/local-compute.ps1 -Status -Tail 20
powershell -NoProfile -File tools/local-compute.ps1 -Label "import" -Exe godot -ArgList "--headless --path . --import"
powershell -NoProfile -File tools/local-compute.ps1 -Label "#N tests" -ImportFirst -Exe godot -ArgList "--headless --path . res://tests/test_runner.tscn --fixed-fps 60"
powershell -NoProfile -File tools/local-compute.ps1 -Label "#N capture" -ImportFirst -Exe godot -ArgList "--path . --resolution 1600x900 --fixed-fps 60 res://tests/screenshot.tscn -- out=tmp.png seed=42 zooms=1.25,2.0 clean=both"
powershell -NoProfile -File tools/local-compute.ps1 -Label "#283 perf" -Exclusive -Exe godot -ArgList "--path . --resolution 1600x900 --fixed-fps 60 res://tests/perf_report.tscn -- seed=42"
```

Use `-ImportFirst` to run `--import` and your test/capture under a single slot acquisition instead of releasing and re-queueing between steps. Import after creating a worktree or switching/merging branches so Godot registers new `class_name` scripts. After #357 lands, run the affected test areas with `-- area=<name>` (smoke is included). The wrapper stops jobs after 30 minutes per step by default. Raise `-MaxMinutes` only for a longer render/sim. Menu capture uses `tests/menu_screenshot.tscn` with `scene=menu|settings|multi|characters`. Use the screenshot script's args for cases such as region, dusk, movement, or a demo base. Capture all requested zooms in one launch per scene to avoid repeating Godot startup in the shared queue.

## Pull request images

| Level | Evidence |
| --- | --- |
| `logic` | Paste the new passing `ok` lines from the test log. |
| `UI` | One labeled Before and After capture of the affected screen. |
| `visual` | Labeled Before and After at `seed=42`, `zooms=1.25,2.0 clean=both` in one affected region. Add regions or seeds when the ticket asks. |

If unspecified, use `logic` for invisible changes and `visual` for visible ones. Use the base revision for Before and the PR revision for After, with matching settings and reproduction steps. Use a rendered Godot window because headless mode produces no screenshots. Inspect the images you describe and verify they render in the PR. Embed the evidence in the PR and linked issue before review. If captures are blocked, record the blocker in the draft and finish the pair before marking it ready.

## Review and auto-merge

- The author opens the PR and stops. A separate Direct Claude Haiku 5.5 reviewer at medium checks the diff, acceptance, evidence, and mergeability. For images, start with UI After or visual After at 1.25× and inspect other shots if needed.
- Reuse the author's passing CI run (or local run) when it names the tested head and intervening `main` changes touch none of the PR files. Otherwise rerun via CI (`workflow_dispatch` or rebase) before holding the local Godot slot.
- Reviewer posts `APPROVED` or `CHANGES NEEDED` with reasons. **Standard merge policy:** enable **squash auto-merge** (`gh pr merge --squash --auto --delete-branch`) on every PR once review passes (or when tests/checks are the only remaining gate), so it merges automatically as soon as required checks (`conventional-pr`, `tests (core)`, `tests (features)`) turn green. Remove `status:review` and the ticket worktree after merge. If evidence or checks cannot be verified, keep the PR open. Coordinator fixes minor findings and requests a fresh review. Larger fixes go back to the author. Reviewer approval does not replace the owner's mockup gate.
- Run the full suite on `main` every five merges. If it fails, bisect those five merges.

## Model contract

Use the [art reference](docs/art-direction/reference.png), the [house style anchor and modeling direction rules](docs/art-direction/README.md#house-style-anchor), and existing Blender generators. One cell is 1.47 m (`scripts/world/space.gd`). Use Blender Z up, front -Y, exporting Y up, front +Z. Ground the origin at the footprint center unless the asset needs a different pivot. Keep `snake_case` names and `anim_`, `lamp_`, and `emit_` identifiers so Godot runtime hookups can use them. Match the 60/30/10 palette in `tools/blender/building_models.py` (`IVORY` hull, `CHARCOAL`/`BRUSHED` framing, `ORANGE`/`CYAN` accents), use a base/body/crown hierarchy with `>= 0.04 m` readable features, and separate adjacent `IVORY` parts with trim or recesses. Avoid ink outlines, cel-shading, grunge noise, text/decals, and coplanar faces. Check mesh/material/draw cost against an equivalent asset (`tests/perf_report.tscn`) and verify shadows and animation at gameplay zoom. Commit intended outputs and their import metadata.

## Per-ticket routing manifest

GitHub milestone and labels (`agent:*`, `model:*`, `effort:*`) control dispatch. [docs/routing-manifest.md](docs/routing-manifest.md) is an optional snapshot for review—regenerate it from GitHub issues rather than maintaining it by hand.
