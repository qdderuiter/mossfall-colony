# Planet Colony Survivor: notes for Claude

Read [COLLABORATION.md](COLLABORATION.md) and check open issues before planning (a delegate on one ticket reads only its issue and the "Delegated to one ticket?" sections). Own core gameplay, simulation, AI, logistics, save/load, docs, and ticket refinement. Leave UI/HUD/menus/VFX/audio/catalogs and Godot visual hookups to Gemini, and leave 3D assets, rigging, LODs, and art direction to Codex unless the owner directs otherwise. Always honor each ticket's `## Routing` provider, model, and effort level.

## Project
- Original 2D semi-cozy colony sim/sandbox. You crash-land on a lush alien planet, mine, build and survive (power, day/night; there is no oxygen). Real time with pause and speed controls.
- Godot 4.7 (owner runs 4.7.2 on Windows), GDScript only. Windows is the only target for now. Later: local co-op, then online.
- Look: smooth painted sprites rendered from Blender models (`tools/blender/`), angled 3/4 top-down camera, square 64 px grid. **Not pixel art.** Art must be original, never copied from another game.
- Quality bar: water and trees are good; rocks/minerals are being reworked (`docs/plan-realistic-minerals.md`). Terrain is drawn by a shader; buildings are still placeholder art painted in code.
- Design doc (scope source of truth): link in `README.md`.

## Code layout
- `scenes/main.tscn` is the game, a Node3D scene: the 2D game logic (World, players, buildings) lives in a hidden `Logic` Node2D, everything drawn is 3D (terrain chunks, sun, orthographic camera, `StopgapViews`). Only `scripts/world/space.gd` converts between px and metres. Plan: `docs/plan-3d-port.md`; `scenes/menu/` has the main menu and character select.
- `scripts/core/` data and autoloads (items, buildings, characters, clock, input, inventory). `scripts/world/` map generation, terrain shader, world, pickups, power grid. `scripts/player/` player and colonist sprite. `scripts/buildings/` one file per building on a `building.gd` base. `scripts/ui/` HUD and `menu/`.
- `assets/` packed sprite sheets (PNG + `.import`). `tools/blender/` render and pack scripts. `tests/` test runner and screenshot tools. `docs/` plans.
- Sheet layout constants live in several places (`Items`, `World`, `ColonistSprite`, `resource_sprite.gdshader`, `hud.gd`, `tests/test_runner.gd`). Change them together, in the same PR.

## Conventions
- Static typing: `var x := ...`, typed parameters, `-> void`/return types, typed signals.
- `class_name PascalCase`; files, functions, variables `snake_case`; private helpers start with `_`; constants `UPPER_SNAKE` with a short `#` comment for magic numbers. Data lives in const Dictionaries so new content is added in one place.
- Start each script with `class_name`/`extends` and a `##` doc comment saying what it does (for art, which tool made the sheet).
- Tabs for indentation. Commit `.gd.uid`, `.gdshader.uid` and `.png.import` files with their sources. Never commit `.godot/` or `export/`.
- GDScript gotcha: `:=` cannot infer from an untyped Dictionary value (`var t := d[k].type` fails). Write the type: `var t: String = d[k].type`.
- The owner's Godot rewrites `project.godot`; merge changes into it, never overwrite it blindly.

## Run Godot & Blender locally (owner's Windows PC only)
- **Do not** download Linux Godot or use `xvfb-run` in a cloud container. Run ALL Godot and Blender commands locally through `tools/local-compute.ps1` (dynamic CPU/RAM scaling up to 80% + single-job machine-wide mutex).
- First time in a new worktree, run import once:
  `powershell -NoProfile -File tools/local-compute.ps1 -Label "import" -Exe godot -ArgList "--headless --path . --import"`
- Run that import again after switching or merging branches: a new `class_name` is unknown until then and scripts fail to parse.
- A job running longer than 30 min is killed (exit 124). Pass `-MaxMinutes <n>` to the wrapper for a longer render; do not raise it for tests.
- Tests (exit code 0 = pass): `powershell -NoProfile -File tools/local-compute.ps1 -Label "#N tests" -Exe godot -ArgList "--headless --path . res://tests/test_runner.tscn --fixed-fps 60"`. Add a `check(cond, "what")` for every new feature. Once #357 lands, a PR runs only its own areas (`-- area=<name>`, smoke always included); the coordinator runs the full suite on `main` after every 5 merges.
- Screenshots: `powershell -NoProfile -File tools/local-compute.ps1 -Label "#N shot" -Exe godot -ArgList "--path . --resolution 1600x900 --fixed-fps 60 res://tests/screenshot.tscn -- out=tmp.png seed=42 zoom=1.25"`
  Batch the evidence set into one launch: `zooms=1.25,2.0 clean=both` writes `<out>_z1.25.png`, `<out>_z1.25_clean.png`, `<out>_z2.0.png` and `<out>_z2.0_clean.png`. Each launch costs a Godot boot and world setup in the shared queue, so use one launch per scene (region, time, demo), not one per zoom.
  Args (`key=value` after `--`, see `tests/screenshot.gd` for the full list): `out`, `seed`, `zoom`, `zooms`, `clean`, `frames`, `elapsed` (game seconds, a day is 600; use for dusk/night), `region=plains|jungle|highlands|shore`, `char=<preset>`, `walk=<dir>`, `mine=<dir>`, `demo=1` (small base).
- Menus: same wrapper with `res://tests/menu_screenshot.tscn -- scene=menu|settings|multi|characters out=tmp_menu.png`.
- Open every screenshot you describe with the Read tool first. Don't open shots you won't describe; see [Pull request images](COLLABORATION.md#pull-request-images) for which ones to check.

## Workflow
- Follow [COLLABORATION.md](COLLABORATION.md) for model and effort selection: try `claudeAgent` / `claude-haiku-5-5` (`effort: medium`, `< 100k` context) first for trivial work, summaries, doc drafts, and routine ticket refinement (consulting `claude-sonnet-5-5 @ low` or `gemini-4-hydrogen @ low` on uncertainty); use Antigravity Sonnet/Opus for core gameplay/architecture, Gemini for UI/VFX/audio/visual hookups, and Codex for 3D Blender assets/shaders. Larger plans go in `docs/plan-*.md`.
- **Auto-draft & re-prioritise:** When the owner's question implies a non-trivial feature or change, suggest auto-drafting a complete GitHub issue (Haiku-first, concrete files + `check()` acceptance). Whenever new tickets are added, grab the open list with `claude-haiku-5-5 @ medium` and evaluate priority/routing order with `claude-sonnet-5-5 @ low` (or `opus` for major dependency shifts).
- The coordinator thread runs on `claudeAgent` / `claude-sonnet-5-5`. Use Opus only for planning and workflow changes. Workflow rationale: [docs/plan-workflow.md](docs/plan-workflow.md).
- Tickets follow the [story shape](COLLABORATION.md#story-shape): one player-visible result, at most 3 acceptance bullets, the files listed, one test function, and an evidence level.
- One branch per step, then a PR. Use **merge commits, not squash**. Every PR gets a Haiku review and is merged automatically once approved: see [Review and auto-merge](COLLABORATION.md#review-and-auto-merge).
- Run ALL local Blender renders, Godot headless imports, tests, and screenshot captures on the owner's PC via `powershell -NoProfile -File tools/local-compute.ps1` (80% resource cap: 9/12 threads, 12.7 GB RAM, one job at a time across all agents).
- For model changes, open a linked Codex story with the required interface.
- Owner plays from a local copy on Windows; after a merge it must be synced (needs a linked device).

## Before merge: screenshot + self-review
- [ ] Headless tests pass (and sheet-size checks updated if a sheet changed).
- [ ] Evidence matches the ticket's [evidence level](COLLABORATION.md#pull-request-images) (owner, 2026-12-14, replacing the 2026-12-13 every-PR-screenshots rule): **logic** = the new `ok` lines from the log, no images; **UI** = one Before and one After HUD or menu shot; **visual** = Before and After at `seed=42`, `zooms=1.25,2.0 clean=both` in one region the change affects (`elapsed=` for lighting, `mine=`/`walk=` for player art, `demo=1` for buildings). Embed them in the PR body and a comment on the linked issue, from the pr-evidence branch (`https://github.com/<owner>/<repo>/blob/<sha>/<path>.png?raw=true`).
- [ ] For images you captured, looked at each and checked: no cut-out or square edges or shadow boxes, nothing pure black or blown out, sprites sit on the ground, scale matches colonist and trees, HUD readable, no magenta/missing textures, warm calm green/blue palette holds.
- [ ] Self-diff: typed code, no debug prints, no magic numbers, `.uid`/`.import` files included, `project.godot` changes intended.
- [ ] README updated if controls, layout or the art pipeline changed.

## Don'ts
- No pixel art or nearest-neighbour filtering. No copied art or designs.
- No `--headless` for screenshots (renders nothing). No squash merges.
- No raw Blender frames, `.godot/` or `export/` in git.
- Don't hard-code sheet sizes in more places; read the existing constants.
- Keep renders and local Godot jobs capped at 80% of the owner's PC (9 of 12 threads, 12.7 GB RAM) by always running them through `tools/local-compute.ps1`.
