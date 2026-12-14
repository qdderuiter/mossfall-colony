# Working together

Before planning, refining, or implementing any task, read this document and check the [open issues](https://github.com/qdderuiter/planet-colony-survivor/issues). Sort by priority (`P1` -> `P2` -> `P3`) and then numeric sequence. Within that order, take the first ready story, read its `## Routing` block (provider, model, and effort level), and execute or delegate via `delegate_task`. Keep existing claims and dependencies intact. Only the owner overrides priorities or routing.

**Delegated to one ticket?** Skip the backlog scan. Read only your issue (`gh issue view <N>`), [Responsibilities](#responsibilities), [Start a session](#start-a-session), [Local compute](#local-compute-coordination-godot--blender-run-locally-only) and [Pull request images](#pull-request-images) (plus [Model contract](#model-contract) for Codex). The backlog scan, quota tables and the [routing manifest](docs/routing-manifest.md) are for the coordinator only.

**Read narrowly (biggest token cost per ticket):** start from the issue's `Files and dependencies` list. Search (`rg -n "<symbol>" scripts tests`) before opening a file, then read only the matching line ranges. Don't open files outside the ticket's scope (menus, audio, pause menu, `project.godot`) unless a search points there. Never read `tests/test_runner.gd` whole (about 4,400 lines): run `rg -n "^func _test_" tests/test_runner.gd`, then read one nearby `_test_*` function as a pattern for your `check()`. Don't debug `tools/local-compute.ps1` or the Godot path. If it fails, report the error once and stop.

## Quota strategy & model selection

To maximize quota across providers while keeping quality high:

- **Trivial work, summaries, initial doc drafts, and routine ticket refinement ("try cheapest first"):** Start with **Direct Claude Haiku** (`claudeAgent` / `claude-haiku-5-5` at `effort: medium`), keeping Haiku sessions **under 100k tokens**. Haiku is fast and token-cheap for summaries, checklists, initial drafts, and straightforward ticket edits.
  - **Confidence check & second-opinion escalation:** At the end of a draft or ticket refinement, Haiku scores its confidence from **1 to 5** and checks three objective triggers:
    1. **Self-scored confidence < 4/5** (unclear requirements or competing interpretations),
    2. **Deep code-dive required** (> 3 files touched, save-schema/shared-contract changes, or undocumented coupling in `scripts/`), or
    3. **Context nearing 100k tokens** (write a short handoff or escalate cleanly).
  - **How to escalate cheaply:** When any trigger fires, keep Haiku as the drafter and request a targeted **second opinion** via `delegate_task` using a compact question + relevant snippets:
    - Gameplay, simulation, or code-architecture second opinion -> `antigravity` / `claude-sonnet-5-5` (`thought_level: low`).
    - UI, visual, or Godot scene second opinion -> `antigravity` / `gemini-4-hydrogen` (`thought_level: low`).
    - Only escalate to `antigravity` / `claude-opus-5-5` (`thought_level: medium`) if Sonnet identifies a cross-cutting architectural or multi-ticket design gap.
  - Do **not** spend higher-tier Gemini (`carbon`/`neon`) quota on routine docs, triage, or ticket editing.
- **Keep Gemini for where it excels:** Reserve the separate **Antigravity Gemini** quota bucket (`gemini-4-hydrogen`, `gemini-4-carbon`, `gemini-4-neon`) strictly for UI, HUD, menus, settings/accessibility, VFX juice, camera feel, audio runtime, data-driven catalogs, Godot 3D model/animation/scatter runtime wiring, and visual reference tuning.
- **Keep Codex for 3D art & shaders:** Use **OpenAI Codex** (`gpt-6.3-astra` and `gpt-6.1-terra`) for Blender procedural generators (`tools/blender/`), character rigging, skeletal animations, LODs, asset shaders, cinematics, and final art-direction audits.
- **No dedicated orchestrator model needed:** Do not use `gemini-pro-orchestrator-*`. Keep the coordinator thread on Antigravity Sonnet/Opus and dispatch each ticket directly with `delegate_task` using the ticket's `## Routing` fields.

### Quota pools & T3 Code option keys

| Quota pool | `providerInstanceId` | Models | Option key | Supported values | When to use |
| --- | --- | --- | --- | --- | --- |
| **Antigravity Claude (5-hour rolling + weekly cap)** | `antigravity` | `claude-sonnet-5-5`, `claude-opus-5-5` | `thought_level` | `low`, `medium`, `high` | **Primary** for core gameplay/simulation (`[Claude]` tickets), second-opinion consults (`sonnet @ low`), and architectural planning (`opus @ medium`). Keep briefs compact so long chat history never drains the 5-hour/weekly cap. |
| **Direct Claude (Haiku + fallback)** | `claudeAgent` | `claude-haiku-5-5`, `claude-sonnet-5-5`, `claude-opus-5-5` | `effort` | `low`, `medium`, `high`, `xhigh`, `max` | **Primary** for `"try cheapest first"` summaries, doc drafts, routine ticket refinement (`claude-haiku-5-5 @ medium`, kept `< 100k` context), small Tier 1 gameplay loops, and spillover whenever Antigravity's 5-hour Claude window is exhausted. |
| **Antigravity Gemini (separate bucket)** | `antigravity` | `gemini-4-hydrogen`, `gemini-4-carbon`, `gemini-4-neon` | `thought_level` | `low`, `medium`, `high` (`xhigh` on neon/hydrogen) | Dedicated to `[Gemini]` tickets: UI/HUD/menus, VFX juice, audio, camera, customization, catalogs, and Godot visual/shader/scatter runtime. |
| **OpenAI Codex (separate bucket)** | `codex` | `gpt-6.1-terra`, `gpt-6.3-astra` | `reasoningEffort` | `low`, `medium`, `high`, `xhigh`, `max`, `ultra` | Dedicated to `[Codex]` tickets: Blender `.glb` generators, rigs, animations, LODs, asset shaders, and art-direction audits. |

### Google Gemini model guide (when to pick which tier)

| Model (`antigravity`) | Label | Best fit | Effort guidance |
| --- | --- | --- | --- |
| `gemini-4-hydrogen` | `model:gemini-hydrogen` | Fast, ultra-cheap UI widgets, floating tags, simple HUD chips, settings toggles, sound sets, data-driven catalogs (tips, medals, postcards, signs, paint, flags, creative tools) | `low` for 1–2 file chips/tags/catalogs; `medium` for multi-widget panels or save-backed customization |
| `gemini-4-carbon` | `model:gemini-carbon` | Balanced visual + Godot runtime workhorse: VFX juice, status lamps, `anim_`/`emit_` machine hookups, camera rig, audio ambience, recipe book, graphics presets, colonist customization, photo mode, sky events, footprints/grass-bend, palm scatter wiring | `low` for isolated overlays (photo mode); `medium` for standard multi-file UI/VFX/audio/3D wiring |
| `gemini-4-neon` | `model:gemini-neon` | Highest-reasoning multimodal & spatial Gemini: reference-matched meadow terrain/scatter tuning (`#147`), minimap + fog-of-war rendering (`#189`), multi-building blueprint copy/paste/pipette (`#195`) | `medium` for minimap/fog-of-war; `high` for shader/reference tuning and multi-building blueprint transforms |

## Responsibilities

| Responsibility | Codex | Claude | Gemini |
| --- | :---: | :---: | :---: |
| 3D modelling & Blender generators (`tools/blender/`) | ✅ | | |
| Materials, textures & asset shaders | ✅ | | |
| Character modelling, rigging & 3D animations | ✅ | | |
| Model optimization & mesh LOD generation | ✅ | | |
| Art direction & final reference review | ✅ | | |
| Core gameplay mechanics & simulation rules | | ✅ | |
| Building logic, power grid & production chains | | ✅ | |
| Logistics, hauling, vehicles & roads | | ✅ | |
| Settler AI, jobs, traits, moods & story quests | | ✅ | |
| Save/load schema & local co-op session state | | ✅ | |
| Docs, summaries, ticket refinement & triage | | ✅ *(Haiku first)* | |
| UI, HUD, menus, overlays & accessibility/settings | | | ✅ |
| Camera feel, VFX juice & audio runtime | | | ✅ |
| Data-driven catalogs (tips, medals, lore, customization) | | | ✅ |
| World visual runtime (sky events, footprints, palm/scatter hookup) | | | ✅ |
| Godot model & animation integration | Asset | Sim hooks | Scene/VFX hookup (Shared) |

Codex owns visual decisions and asset review against `docs/art-direction/reference.png`. For shared integration, Codex prepares the model, materials, animation clips, and import settings; Gemini wires visual scene nodes, `anim_`/`emit_` playback, UI icons, and scatter/VFX; Claude wires gameplay simulation, inventory, AI, and save-format logic. Agree on overlapping files in the issue before editing.

## Automatic routing & delegation protocol (T3 Code)

1. **Read the issue's `## Routing` block first** (and verify `agent:*`, `model:*`, `effort:*` labels). Always honor explicit ticket routing unless blocked.
   - **Automatic Visual Mockup Gate (`needs:mockup`):** If a `[Codex]` ticket carries the `needs:mockup` label (or an unchecked Nano Banana mockup box), **do not launch Codex yet**. When asked to implement/start a Codex ticket, **immediately kick off this gate** on the highest-priority ready `needs:mockup` ticket (do not skip to a later non-mockup ticket or wait to ask first): have the coordinator write a short art brief itself (or consult `antigravity` / `gemini-4-hydrogen` at `thought_level: low`; never `neon` just to write a prompt) and pass it to `image-generator` (Nano Banana) to generate a cozy Factorio/RimWorld/Satisfactory-inspired concept mockup anchored to `docs/art-direction/reference.png`, present it to the owner in chat for approval, save the approved PNG to `docs/art-direction/mockups/<issue>.png`, swap `needs:mockup` -> `mockup:approved`, and then launch Codex with the approved mockup.
2. **If the current thread already matches** the ticket's provider, model, and effort, execute directly.
3. **Otherwise, delegate via `delegate_task`:**
   - Call `orchestrator_capabilities` once per thread before the first `delegate_task`.
   - **Coordinator:** the coordinator thread runs on `claudeAgent` / `claude-sonnet-5-5` (`effort: medium`). Switch to Opus only for planning or workflow changes.
   - **Concurrency & quota cap:** Run **up to 2 active delegates per provider** (`antigravity`, `claudeAgent`, `codex`), picked by backlog priority. A fix round sent to a finished author counts as one. The owner may raise the cap to 3. Watch the daily and weekly limits, not only the 5-hour window: when a limit is close, finish open PRs before starting new tickets. Each model keeps its own tickets; when its quota runs out, wait for the reset.
   - **Shared files run one at a time:** never run two tickets at once that both edit `scripts/ui/hud.gd`, `scripts/main.gd`, `tests/test_runner.gd`, `tests/screenshot.gd` or `README.md`. Start the second after the first merges.
   - **Resume, don't restart:** Before dispatching, run `git worktree list` and `git branch -a --list "*<issue>*"`. If a worktree or branch for the ticket already exists (e.g. after a server restart or provider fallback), resume it in that worktree instead of starting a fresh run, and cancel any duplicate run. Remove a ticket's worktree once its PR merges.
   - Pass `isolation: "worktree"` so each ticket gets a clean git checkout, and set `target` to the ticket's exact `providerInstanceId`, `model`, and effort option (`thought_level` / `effort` / `reasoningEffort`).
   - Keep the `task` brief self-contained and compact: issue number/title, target file paths, acceptance checkboxes, and a reminder to use `tools/local-compute.ps1` and follow the "Delegated to one ticket?" reading list above + `CLAUDE.md`. Do **not** dump unrelated chat history or ask the delegate to scan the backlog.
   - Do **not** switch the parent thread with `t3_thread_configure` just to run one ticket—`t3_thread_configure` only takes effect on subsequent turns and replays full thread history at the new model's token cost.
4. **Escalation guardrail:** Start at the ticket's listed effort level. Escalate one effort step only if headless tests or visual checks fail twice due to reasoning complexity, and note why in the PR.

## Auto-drafting tickets & backlog re-prioritisation

- **Auto-drafting user stories from questions:** Whenever the owner asks a question or explores an idea whose scope goes beyond a trivial 1-line tweak (e.g., a new mechanic, UI panel, visual polish, or multi-file workflow change), proactively offer to auto-draft a complete, implementation-ready GitHub issue using `.github/ISSUE_TEMPLATE/{claude,codex,gemini}.md`.
  - Draft and refine the ticket **Haiku-first** (`claudeAgent` / `claude-haiku-5-5` @ `effort: medium`, `< 100k` tokens): include `## Routing` (`Agent`, `Provider / Model`, `Effort`, `Rationale`), `## Player outcome` / `## Scope`, exact `## Files` (`scripts/`, `scenes/`, `assets/`, `tests/`), at most 3 concrete, testable `## Acceptance` criteria with headless `check()` assertions, and an `## Evidence` level (see [Story shape](#story-shape)).
  - If confidence < 4/5 or deep code coupling is involved, consult `antigravity` / `claude-sonnet-5-5` (`thought_level: low`) or `gemini-4-hydrogen` (`thought_level: low`) before posting.
- **Always re-prioritise after new tickets are added:** Whenever new GitHub issues are created, re-prioritise the open backlog in two cheap steps and sync [docs/routing-manifest.md](docs/routing-manifest.md) plus tracker checklists (`#97`, `#183`):
  1. **Grab & summarize cheaply:** Use **`claudeAgent` / `claude-haiku-5-5` (`effort: medium`)** to fetch open issues (`gh issue list`) and extract the compact list (number, title, priority/sequence, labels, blockers).
  2. **Evaluate & order:** Have **`antigravity` / `claude-sonnet-5-5` (`thought_level: low`)** (or `claude-opus-5-5 @ medium` only when a major subsystem or dependency graph changes) judge where each new ticket belongs in `P1` -> `P2` -> `P3` and sequence order, verify its `Agent / Model / Effort` routing (this consult goes through `antigravity`; the coordinator thread itself runs on `claudeAgent`), and update any affected ticket titles, labels, and tracker checklists.

## Story shape

Every ticket is a small, valuable step that can be tested on its own and built on later. Owner's rule (2026-12-14).

- **One player-visible result** that works on its own, such as "berries grow and can be picked". Follow-ups such as regrowth or a rain bonus become their own later stories, never open "design notes".
- **At most 3 acceptance bullets**, each with exact names and numbers, and each with a `check()`.
- **The files listed** (about 3). A delegate reads only those plus what a search points to.
- **One test function** in the matching test area.
- **An evidence level**, with the exact command when images are needed: `logic`, `UI` or `visual` (see [Pull request images](#pull-request-images)).
- **Assets and runtime are separate stories**: a Codex model story, then the Gemini or Claude hookup story.

**Splitting a large story:** Haiku (`claude-haiku-5-5 @ medium`) drafts the split from the issue text only, without reading code, in batches of about 10 issues. The coordinator checks each draft for a standalone player result and the limits above, posts the children with `Split from #N`, and closes the parent with a comment listing them. Stories that already fit are left alone.

## Context cap & session handoffs (max ~250k tokens)

Keep every active session at or below **~250k tokens** to prevent context drift and avoid burning quota re-sending large tool histories (especially on Antigravity's 5-hour/weekly Claude cap). **Do not rely on automatic session compaction** for ongoing implementation.

- **When to hand off:** Pause at the next clean checkpoint (after planning, after a passing test milestone, or once context reaches ~180k–250k) rather than mid-edit with broken code.
- **Where to write the handoff:** Save a concise (60–120 line) handoff document at `docs/handoffs/<issue>-<slug>.md` (or `docs/handoffs/<topic>.md` for cross-cutting work). Remove temporary handoff files when the PR merges unless the owner asks to keep them.
- **Required handoff sections:**
  1. **Target & Routing:** Issue `#`, branch/worktree path, current commit SHA, and assigned `Agent / Model / Effort`.
  2. **Completed:** Exact files changed, tests/captures already passing (with exact command + result).
  3. **Remaining:** Unchecked acceptance criteria and exact next concrete step.
  4. **Decisions & Gotchas:** Key invariants, failed approaches not to repeat, and any active blockers.
- **Resuming:** Start a **fresh session** on the ticket's target model/effort and point it only at `COLLABORATION.md` + `docs/handoffs/<issue>-<slug>.md`.

## Local compute coordination (Godot & Blender run locally only)

**All Godot imports, headless tests, screenshot captures, and Blender renders/exports run ONLY on the owner's local Windows PC** (never in a cloud Linux container or `xvfb`). This avoids downloading/configuring Godot in containers, cuts token overhead, and uses native hardware.

- **Dynamic resource scaling (healthy boundary, max 80%):** `tools/local-compute.ps1` probes live CPU busy % and free physical RAM before launch and every 2 s while running, dynamically scaling thread affinity up or down between **2 threads / 2.0 GB** and **80% max** (**9 of 12 threads / 12.7 GB RAM**), while reserving **>= 3.5 GB** free RAM so the PC never freezes.
- **One heavy job at a time across ALL agents, worktrees, and threads:** Always invoke Blender and Godot through `tools/local-compute.ps1` (enforces machine-wide mutex `Global\PlanetColonySurvivorLocalCompute`):
  ```powershell
  # Check if a compute job is currently running
  powershell -NoProfile -File tools/local-compute.ps1 -Status

  # Run headless tests
  powershell -NoProfile -File tools/local-compute.ps1 -Label "#214 tests" -Exe godot -ArgList "--headless --path . res://tests/test_runner.tscn --fixed-fps 60"

  # Run Blender asset export
  powershell -NoProfile -File tools/local-compute.ps1 -Label "#238 export" -Exe blender -ArgList "-b -P tools/blender/export_glb.py -- --asset wind_turbine"
  ```
- Never bypass `tools/local-compute.ps1` to launch parallel Blender or Godot renders. If `-Status` reports `BUSY`, let `local-compute.ps1` wait in queue rather than starting a second heavy process.

## Start a session

Run `powershell -NoProfile -File tools/setup-agents.ps1` from the main checkout once with Git and authenticated GitHub CLI. Open the sibling folder ending in `-codex`, `-claude`, or `-gemini` (or use T3 Code `delegate_task` with `isolation: "worktree"`). Keep the original checkout for playtesting. Existing sessions must re-read these instructions. No background polling is implied.

1. Check the owner in the title (`[Claude]`, `[Codex]`, `[Gemini]`) or `agent:*` label, plus the ticket's `## Routing` block (`model:*`, `effort:*`). Skip trackers, blocked work, and existing `status:in-progress` claims.
2. Re-read the issue, claim with a signed comment such as `"Gemini working on #211 in gemini/211-mining-juice (gemini-4-carbon @ medium)"` and add `status:in-progress`. Recheck for competing claims; earliest claim wins.
3. In your own clean worktree, fetch `origin` and create one branch per issue from `origin/main` (`<agent>/<issue>-<slug>`). Never reset, switch, or clean another checkout. Keep `.godot/` caches local.
4. For a dependency, link the blocking issue and specify the missing file, node, or behavior. Set `status:blocked`. On handoff give the asset path, dimensions, pivots, animation names, and a screenshot.
5. Run tests and captures through `tools/local-compute.ps1`. Follow the `CLAUDE.md` review checklist. Link the PR with `Closes #<N>`, embed required [Before and After images](#pull-request-images), replace `status:in-progress` with `status:review`, and use **merge commits** (never squash). Keep `agent:*`, `model:*`, and `effort:*` labels intact. Close shared trackers only after all linked work passes in game.

## Review and auto-merge

Owner's standing rule (2026-12-13). It applies to every PR that is ready to review, and replaces asking the owner before each merge.

1. The author opens the PR and stops. Authors never merge their own PR.
2. The coordinator starts a separate reviewer with `delegate_task`: `claudeAgent` / `claude-haiku-5-5`, `effort: medium`.
3. The reviewer glances over the diff against the ticket's acceptance list, the `CLAUDE.md` checklist and the required evidence, and checks that the branch merges cleanly with `main` and its tests pass there. The reviewer reruns the suite only when `main` gained commits that touch the PR's files since the head the author tested (`git diff --name-only <tested head>...origin/main` overlaps the PR's files) or when the author's log does not name the head SHA it ran on. Otherwise it relies on the author's run and says so. One Godot job runs at a time on the owner's PC, and a full suite holds that slot for about 8 minutes for every agent.
   The reviewer opens images only for `UI` and `visual` evidence, and then only the After at zoom 1.25 unless it shows a problem.
4. It comments `APPROVED` or `CHANGES NEEDED` with reasons on the PR. On approval it merges with a merge commit, removes `status:review` and the ticket's worktree.
5. On `CHANGES NEEDED`, or when it cannot verify a point, nothing is merged.
   - **Small findings** (a comment, a message string, an unnamed number, a README typo: a few lines, no behaviour change): the coordinator fixes them on the PR branch, pushes, and starts a fresh reviewer on the new head. No fix round for the author.
   - **Anything larger** goes back to the author.
6. **Full suite on `main`:** after every 5 merges, the coordinator runs the full suite on `main`. On a failure, bisect only those 5 merges.

Approval does not replace the owner's mockup gate (`needs:mockup`).

## Pull request images

Each ticket names one evidence level. Owner's rule (2026-12-14), replacing the 2026-12-13 rule that every PR needs screenshots.

| Level | When | Evidence |
|---|---|---|
| `logic` | No visible change (simulation, save, data, tests, tools) | The new `ok` lines from the log, pasted in the PR. No images. |
| `UI` | HUD, panel or menu change | One labeled Before and one labeled After shot of that screen. |
| `visual` | World, lighting, art or model change | Labeled Before and After at `seed=42`, `zooms=1.25,2.0 clean=both` in one launch, in one region the change affects. A second region only when the ticket names it. |

Images go in the PR description and in a comment on the linked issue, before the PR is marked ready. Capture Before from the base revision and After from the PR revision, with the same view, settings and reproduction steps. If a ticket has no level, use `logic` for changes with nothing on screen and `visual` otherwise.

Review both images and check that they render in the PR. To save tokens, open with the Read tool only the images you need to judge the change: the After at `zoom=1.25`, and the matching Before only when the difference is not obvious. Capture the full set for the PR body, but don't re-read the 2.0 or extra-region shots unless the 1.25 one shows a problem. If a capture is blocked, record the blocker in the draft and complete the pair before review or merge.

## Model and effort for assets: cost first, MVP first

Owner's rule (2026-12-14). Goal: look as close as possible to the approved reference in `docs/art-direction/reference.png`, at the best price and quality. Do not pay about 30% more for a marginal visual gain.

- **Pick the cheapest model and effort that meets the reference.** Start every Codex asset ticket at the ticket's listed effort, and go up only if the Before/After check against the approved reference fails. Record the model and effort used in the PR. Use `gpt-6.1-terra` for single meshes and shaders, and `gpt-6.3-astra` only for rigs, multi-clip animation and cinematics.
- **Escalation, once, with a reason in the PR:** a failed visual check or a failed `check()` twice in a row, as the escalation guardrail in step 4 says. Never escalate for polish alone.
- **MVP first:** the first version of an asset is playable and matches the reference's silhouette, palette and scale. Detail passes (extra props, wear, extra variants, finer LODs) are separate later stories, so a rework is a small ticket, not a rewrite.
- **Compare cost, not just quality:** a higher effort or model that costs noticeably more quota for a small visual gain is rejected, and the coordinator picks the lower tier.

## Model contract

Use [the visual target](docs/art-direction/reference.png) and the existing generators. Create original geometry. One cell is 1.47 m (see `scripts/world/space.gd`). Use Blender Z up, front -Y, exporting Y up, front +Z. Ground the origin at the footprint center unless the existing asset requires a different pivot. Keep `snake_case` filenames and preserve `anim_` moving nodes, `lamp_` anchors, and `emit_` materials. Match the ivory hull, slate trim, and machine accents in `tools/blender/building_models.py`. Compare mesh counts, materials, and draw cost with a similar existing model (`tests/perf_report.tscn`). Test changes at gameplay zoom, including shadows and moving parts. Commit only intended outputs and their `.import` metadata.

## Per-ticket routing manifest

The full per-ticket table lives in [docs/routing-manifest.md](docs/routing-manifest.md). Only the coordinator and backlog re-prioritisation need it; a delegate reads just its own issue.
