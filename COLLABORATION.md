# Working together

Before planning, refining, or implementing any task, read this document and check the [open issues](https://github.com/qdderuiter/planet-colony-survivor/issues). Sort by priority (`P1` -> `P2` -> `P3`) and then numeric sequence. Within that order, take the first ready story, read its `## Routing` block (provider, model, and effort level), and execute or delegate via `delegate_task`. Keep existing claims and dependencies intact. Only the owner overrides priorities or routing.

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
   - **Automatic Visual Mockup Gate (`needs:mockup`):** If a `[Codex]` ticket carries the `needs:mockup` label (or an unchecked Nano Banana mockup box), **do not launch Codex yet**. First consult `antigravity` / `gemini-4-neon` (`thought_level: medium`) + `image-generator` (Nano Banana) to generate a cozy Factorio/RimWorld/Satisfactory-inspired concept mockup anchored to `docs/art-direction/reference.png`, present it to the owner in chat for approval, save the approved PNG to `docs/art-direction/mockups/<issue>.png`, swap `needs:mockup` -> `mockup:approved`, and then launch Codex with the approved mockup.
2. **If the current thread already matches** the ticket's provider, model, and effort, execute directly.
3. **Otherwise, delegate via `delegate_task`:**
   - Call `orchestrator_capabilities` once per thread before the first `delegate_task`.
   - Pass `isolation: "worktree"` so each ticket gets a clean git checkout, and set `target` to the ticket's exact `providerInstanceId`, `model`, and effort option (`thought_level` / `effort` / `reasoningEffort`).
   - Keep the `task` brief self-contained and compact: issue number/title, target file paths, acceptance checkboxes, and a reminder to use `tools/local-compute.ps1` and follow `COLLABORATION.md` + `CLAUDE.md`. Do **not** dump unrelated chat history.
   - Do **not** switch the parent thread with `t3_thread_configure` just to run one ticket—`t3_thread_configure` only takes effect on subsequent turns and replays full thread history at the new model's token cost.
4. **Escalation guardrail:** Start at the ticket's listed effort level. Escalate one effort step only if headless tests or visual checks fail twice due to reasoning complexity, and note why in the PR.

## Auto-drafting tickets & backlog re-prioritisation

- **Auto-drafting user stories from questions:** Whenever the owner asks a question or explores an idea whose scope goes beyond a trivial 1-line tweak (e.g., a new mechanic, UI panel, visual polish, or multi-file workflow change), proactively offer to auto-draft a complete, implementation-ready GitHub issue using `.github/ISSUE_TEMPLATE/{claude,codex,gemini}.md`.
  - Draft and refine the ticket **Haiku-first** (`claudeAgent` / `claude-haiku-5-5` @ `effort: medium`, `< 100k` tokens): include `## Routing` (`Agent`, `Provider / Model`, `Effort`, `Rationale`), `## Player outcome` / `## Scope`, exact `Files and dependencies` (`scripts/`, `scenes/`, `assets/`, `tests/`), and concrete, testable `## Acceptance` criteria (including headless `check()` assertions and Before/After PR images).
  - If confidence < 4/5 or deep code coupling is involved, consult `antigravity` / `claude-sonnet-5-5` (`thought_level: low`) or `gemini-4-hydrogen` (`thought_level: low`) before posting.
- **Always re-prioritise after new tickets are added:** Whenever new GitHub issues are created, re-prioritise the open backlog in two cheap steps and sync the manifest below plus tracker checklists (`#97`, `#183`):
  1. **Grab & summarize cheaply:** Use **`claudeAgent` / `claude-haiku-5-5` (`effort: medium`)** to fetch open issues (`gh issue list`) and extract the compact list (number, title, priority/sequence, labels, blockers).
  2. **Evaluate & order:** Have **`antigravity` / `claude-sonnet-5-5` (`thought_level: low`)** (or `claude-opus-5-5 @ medium` only when a major subsystem or dependency graph changes) judge where each new ticket belongs in `P1` -> `P2` -> `P3` and sequence order, verify its `Agent / Model / Effort` routing, and update any affected ticket titles, labels, and tracker checklists.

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

- **Dynamic resource scaling (healthy boundary, max 60%):** `tools/local-compute.ps1` probes live CPU busy % and free physical RAM before launch and every 2 s while running, dynamically scaling thread affinity up or down between **2 threads / 2.0 GB** and **60% max** (**7 of 12 threads / 9.6 GB RAM**), while reserving **>= 3.5 GB** free RAM so the PC never freezes.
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

## Pull request images

Every ticket PR, including an open draft, needs at least one labeled **Before** image and one labeled **After** image embedded in its description (and in a comment on the linked issue) before it is marked ready for review or merged. If a PR covers several tickets, label the images by ticket.

Capture Before from the base revision and After from the PR revision. Match the view, settings, and reproduction steps. Use the screenshot settings in [CLAUDE.md](CLAUDE.md) for visual changes. For changes without a visible gameplay difference, show the same relevant test output, tool view, or affected screen on both revisions and say what the images demonstrate.

Review both images and check that they render in the PR. If a capture is blocked, record the blocker in the draft and complete the pair before review or merge.

## Model contract

Use [the visual target](docs/art-direction/reference.png) and the existing generators. Create original geometry. One cell is 1.47 m (see `scripts/world/space.gd`). Use Blender Z up, front -Y, exporting Y up, front +Z. Ground the origin at the footprint center unless the existing asset requires a different pivot. Keep `snake_case` filenames and preserve `anim_` moving nodes, `lamp_` anchors, and `emit_` materials. Match the ivory hull, slate trim, and machine accents in `tools/blender/building_models.py`. Compare mesh counts, materials, and draw cost with a similar existing model (`tests/perf_report.tscn`). Test changes at gameplay zoom, including shadows and moving parts. Commit only intended outputs and their `.import` metadata.

## Complete per-ticket routing manifest

Every open ticket in `qdderuiter/planet-colony-survivor` has an explicit **Agent**, **Model**, and **Effort** level below (and mirrored in its GitHub `## Routing` section and labels). Active `status:in-progress` claims (`#114`, `#159`, `#176`, `#186`, `#187`, `#188`) keep their current owner.

### Trackers (Shared — try Haiku first, consult Sonnet if needed)

| Issue | Priority | Agent | Provider / Model | Effort | Notes |
| --- | --- | --- | --- | --- | --- |
| #97 | Tracker | Shared | `claudeAgent` / `claude-haiku-5-5` | `medium` | Visual target · meadow colony at 1600×900 *(keep `< 100k`; consult `sonnet @ low` if uncertain)* |
| #183 | Tracker | Shared | `claudeAgent` / `claude-haiku-5-5` | `medium` | Gameplay depth tracker: power, settlers, homes, logistics *(keep `< 100k`; consult `sonnet @ low` if uncertain)* |

### P1 — Do first (feel & everyday quality of life)

| Issue | Pri · Seq | Agent | Provider / Model | Effort | Ticket |
| --- | --- | --- | --- | --- | --- |
| #211 | P1 · 68 | Gemini | `antigravity` / `gemini-4-carbon` | `medium` | Mining and pickup juice: chunks, pops, floating numbers |
| #212 | P1 · 69 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Drills and machines deposit into an adjacent crate or silo |
| #213 | P1 · 70 | Gemini | `antigravity` / `gemini-4-carbon` | `medium` | Status lamps and progress rings above machines |
| #214 | P1 · 71 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Build from nearby storage |
| #215 | P1 · 72 | Gemini | `antigravity` / `gemini-4-carbon` | `medium` | Hook up machine animations: spinning, glowing, steaming |

### P2 — Core depth, art sets & polish

| Issue | Pri · Seq | Agent | Provider / Model | Effort | Ticket |
| --- | --- | --- | --- | --- | --- |
| #111 | P2 · 14 | Gemini | `antigravity` / `gemini-4-carbon` | `medium` | Frame clearings with palms without hiding play |
| #114 | P2 · 18 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Detail the drone pad and airborne drones *(in-progress)* |
| #116 | P2 · 19 | Codex | `codex` / `gpt-6.3-astra` | `high` | Renew the colonist model, rig and movement |
| #159 | P2 · 28 | Claude | `antigravity` / `claude-sonnet-5-5` | `low` | Quick-build hotbar: remember the last buildings and rebuild with one key *(in-progress)* |
| #147 | P2 · 32 | Gemini | `antigravity` / `gemini-4-neon` | `high` | Meadow reads pale and sparse next to the reference |
| #174 | P2 · 39 | Codex | `codex` / `gpt-6.1-terra` | `medium` | Model power poles, cable links and power-status indicators |
| #176 | P2 · 41 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Home upgrades: grow the habitat into a bigger, furnished home *(in-progress)* |
| #177 | P2 · 42 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Model home tiers, furniture and settler variety |
| #178 | P2 · 43 | Claude | `antigravity` / `claude-opus-5-5` | `medium` | Settler jobs and a simple work priority panel |
| #179 | P2 · 44 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Comfort, decor and mood thoughts |
| #186 | P2 · 50 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Deposit richness: purity tiers and drill upgrades *(in-progress)* |
| #187 | P2 · 51 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Player gear: better mining tool, backpack and boots *(in-progress)* |
| #188 | P2 · 52 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Garden plots: plant, tend and harvest crops *(in-progress)* |
| #189 | P2 · 53 | Gemini | `antigravity` / `gemini-4-neon` | `medium` | Minimap and world map with pins and fog of war |
| #190 | P2 · 54 | Gemini | `antigravity` / `gemini-4-carbon` | `medium` | New game options: map size, richness, event frequency and sandbox mode |
| #191 | P2 · 55 | Gemini | `antigravity` / `gemini-4-carbon` | `medium` | Controls: key rebinding, UI scale and gamepad support |
| #216 | P2 · 73 | Gemini | `antigravity` / `gemini-4-carbon` | `medium` | Adaptive ambience and music layers |
| #217 | P2 · 74 | Gemini | `antigravity` / `gemini-4-hydrogen` | `medium` | UI and machine sound set |
| #218 | P2 · 75 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Rain, fog and a water cycle |
| #219 | P2 · 76 | Gemini | `antigravity` / `gemini-4-hydrogen` | `low` | Weather forecast chip: the next three days |
| #220 | P2 · 77 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Bulletin board: three small tasks every day |
| #221 | P2 · 78 | Claude | `claudeAgent` / `claude-haiku-5-5` | `medium` | Forage wild plants, berries and herbs |
| #222 | P2 · 79 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Chop trees and plant saplings |
| #223 | P2 · 80 | Gemini | `antigravity` / `gemini-4-carbon` | `medium` | Scanner pulse: ping nearby deposits |
| #224 | P2 · 81 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Crafting queue at machines |
| #225 | P2 · 82 | Gemini | `antigravity` / `gemini-4-carbon` | `medium` | Recipe book: what makes this, what uses this, pin to HUD |
| #226 | P2 · 83 | Claude | `antigravity` / `claude-sonnet-5-5` | `low` | Inventory quality of life: sort, move stacks, quick-stack |
| #227 | P2 · 84 | Gemini | `antigravity` / `gemini-4-carbon` | `medium` | Camera: rotate in steps, smooth zoom and edge pan |
| #228 | P2 · 85 | Gemini | `antigravity` / `gemini-4-hydrogen` | `low` | Auto-pause on important moments and speed hotkeys |
| #229 | P2 · 86 | Gemini | `antigravity` / `gemini-4-carbon` | `medium` | Graphics presets and quality settings |
| #230 | P2 · 87 | Claude | `antigravity` / `claude-sonnet-5-5` | `low` | Waypoint beacons: fast travel between your outposts |
| #231 | P2 · 88 | Gemini | `antigravity` / `gemini-4-carbon` | `medium` | Colonist customization: suit, visor, name and a small hat set |
| #232 | P2 · 89 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Buddy bot: a small companion that follows and carries |
| #233 | P2 · 90 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Fishing at the shore |
| #234 | P2 · 91 | Claude | `claudeAgent` / `claude-haiku-5-5` | `medium` | Wind turbines: variable power from the weather |
| #235 | P2 · 92 | Gemini | `antigravity` / `gemini-4-hydrogen` | `medium` | Settler speech bubbles: small chatter and reactions |
| #236 | P2 · 93 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Colony festival every 10 days |
| #237 | P2 · 94 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Wind sway for grass, palms and flowers |
| #238 | P2 · 95 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Models set A: wind turbine, buddy bot, scanner, beacon, bulletin board, fishing gear |
| #239 | P2 · 96 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Models set B: festival bonfire and lanterns, observatory, geothermal tap, hot spring, signs |

### P3 — Extended world, late-game systems & atmosphere

| Issue | Pri · Seq | Agent | Provider / Model | Effort | Ticket |
| --- | --- | --- | --- | --- | --- |
| #121 | P3 · 22 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Optimize dense vegetation and machine LODs |
| #120 | P3 · 24 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Review the finished meadow against the reference |
| #123 | P3 · 25 | Codex | `codex` / `gpt-6.3-astra` | `high` | Create the crash-landing intro cinematic |
| #161 | P3 · 30 | Gemini | `antigravity` / `gemini-4-hydrogen` | `low` | Build ghost shows cost and what is missing at the cursor |
| #162 | P3 · 36 | Codex | `codex` / `gpt-6.3-astra` | `high` | Model the mystical wildlife: glimmerstag and six more fantasy animals |
| #163 | P3 · 37 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Wildlife runtime: spawning, wandering AI and reactions *(blocked on #162)* |
| #181 | P3 · 46 | Claude | `antigravity` / `claude-opus-5-5` | `medium` | Named story characters: arrivals, dialogue and small quest chains |
| #182 | P3 · 47 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Friendship and romance (future, optional) |
| #192 | P3 · 56 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Cooking: a kitchen and meals that make settlers happy |
| #194 | P3 · 57 | Gemini | `antigravity` / `gemini-4-carbon` | `medium` | Sleep in a bed to skip the night (and a gentle day-end summary) |
| #195 | P3 · 58 | Gemini | `antigravity` / `gemini-4-neon` | `high` | Copy a layout: select, copy, paste and pipette |
| #196 | P3 · 59 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Roads: path tiles that make walking and hauling faster |
| #197 | P3 · 60 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Rover: a drivable vehicle for crossing the map |
| #198 | P3 · 61 | Claude | `antigravity` / `claude-opus-5-5` | `medium` | Depots and haul trucks along roads |
| #199 | P3 · 62 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Trade pad: orbital trade ships |
| #200 | P3 · 63 | Claude | `antigravity` / `claude-opus-5-5` | `high` | Local co-op, step one: second player joins and shared camera |
| #201 | P3 · 64 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Points of interest: crashed wrecks, ruins and a small cave |
| #202 | P3 · 65 | Gemini | `antigravity` / `gemini-4-carbon` | `medium` | Field journal: species, minerals and befriending wildlife |
| #203 | P3 · 66 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Model roads, rover, haul truck, depot and trade pad with ship |
| #204 | P3 · 67 | Codex | `codex` / `gpt-6.3-astra` | `medium` | Model garden plots, crops, kitchen, gear and points of interest |
| #240 | P3 · 97 | Gemini | `antigravity` / `gemini-4-carbon` | `low` | Photo mode |
| #241 | P3 · 98 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Seasons: a gentle year on the planet |
| #242 | P3 · 99 | Claude | `antigravity` / `claude-sonnet-5-5` | `medium` | Geothermal vents and hot springs |
| #243 | P3 · 100 | Claude | `claudeAgent` / `claude-haiku-5-5` | `medium` | Tuning crystals: boost a machine |
| #244 | P3 · 101 | Gemini | `antigravity` / `gemini-4-hydrogen` | `medium` | Building paint: choose a colour for any building |
| #245 | P3 · 102 | Gemini | `antigravity` / `gemini-4-hydrogen` | `low` | Colony name, flag and banner |
| #246 | P3 · 103 | Gemini | `antigravity` / `gemini-4-hydrogen` | `medium` | Medals: small collectable achievements |
| #247 | P3 · 104 | Gemini | `antigravity` / `gemini-4-hydrogen` | `low` | Letters from orbit: a mailbox with daily postcards |
| #248 | P3 · 105 | Claude | `claudeAgent` / `claude-haiku-5-5` | `medium` | Hidden finds: glyph stones, message bottles and buried crystals |
| #249 | P3 · 106 | Gemini | `antigravity` / `gemini-4-hydrogen` | `medium` | Observatory: stargazing and sky lore |
| #250 | P3 · 107 | Claude | `claudeAgent` / `claude-haiku-5-5` | `medium` | Wish board: settlers ask for small things |
| #251 | P3 · 108 | Gemini | `antigravity` / `gemini-4-hydrogen` | `low` | Signs and labels for storage and places |
| #252 | P3 · 109 | Gemini | `antigravity` / `gemini-4-hydrogen` | `medium` | Creative tools: spawn items, jump time, clear weather |
| #253 | P3 · 110 | Gemini | `antigravity` / `gemini-4-hydrogen` | `low` | Tips panel and loading hints |
| #254 | P3 · 111 | Gemini | `antigravity` / `gemini-4-carbon` | `medium` | Rare sky events: comet, eclipse and star rain |
| #255 | P3 · 112 | Gemini | `antigravity` / `gemini-4-hydrogen` | `medium` | Sit on benches and watch the world |
| #256 | P3 · 113 | Gemini | `antigravity` / `gemini-4-carbon` | `medium` | Footprints, dust trails and flattened grass |
| #257 | P3 · 114 | Codex | `codex` / `gpt-6.1-terra` | `medium` | Night sky: two moons, stars and a soft nebula |
| #258 | P3 · 115 | Codex | `codex` / `gpt-6.1-terra` | `medium` | Shoreline life: reeds, lily pads, ripples and small fish shadows |
| #259 | P3 · 116 | Codex | `codex` / `gpt-6.3-astra` | `high` | Settler animations: sleep, eat, garden, haul, sit, wave |
| #260 | P3 · 117 | Codex | `codex` / `gpt-6.1-terra` | `medium` | Colour grading: warm sunrise, cool dusk, soft lamplight |
