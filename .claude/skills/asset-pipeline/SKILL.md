---
name: asset-pipeline
description: Render game sprites in Blender via the Blender MCP, pack them into sheets, import into Godot and check screenshots. Use when adding or re-rendering colonist, resource, tree or building art, or changing sheet layout.
---

# Asset pipeline

Flow: Blender script (in repo) -> frames on the owner's PC -> pack into sheets -> `assets/**.png` + `.import` -> update constants -> tests -> screenshots -> review.

Always read the current numbers (cell sizes, scales, anchors, column order) from the scripts and constants below. They change when art is reworked (see `docs/plan-realistic-minerals.md`), so never trust numbers copied into docs.

## Where the truth lives
- Render scripts (usage in each docstring): `tools/blender/colonist_sprites.py`, `tools/blender/resource_sprites.py`. All sprites share one camera (pitch, pixels-per-metre) and light rig defined there; new art reuses them so scale matches.
- Packers: `tools/blender/pack_resources.py` (Pillow + numpy, runs in the container) and `tools/blender/pack_sheets.py` (runs inside Blender, colonist sheets + recolor masks).
- Game side that must agree with the packers: `Items` sheet order and `VARIANTS`; `World` cell/anchor/scale constants; `ColonistSprite` constants; `resource_sprite.gdshader` cell values; icon regions in `hud.gd`; size checks in `tests/test_runner.gd`. A layout change touches all of them in one PR; grep for the old numbers.

## 1. Render in Blender via MCP
- Blender runs on the owner's PC with the Blender Lab MCP extension. Blender is not on PATH, so the `_for_cli` tools fail; use `execute_blender_code`. The owner starts the add-on himself (the UI can't be clicked remotely); ask him if the MCP is unreachable.
- Put the script in the art folder on the PC (`Desktop\Projects\planet-colony-survivor-art`) with `device_commit_files`. Wait ~10 s after writing to `/mnt/project-files` first (the mount lags). Then `g = {}; exec(open(r"...").read(), g)`, and stash `g` in `builtins` so later calls reuse it.
- An MCP call times out around 140 s: one heavy render per call (a deposit takes seconds, a tree or colonist direction about a minute). Never loop all variants in one call.
- Keep render threads at about half the CPU (scripts already do this).
- Write colours in sRGB and convert with `_lin()`; never paste sRGB straight into Blender inputs.
- Iterate with the script's preview render at low samples, look at it (`get_screenshot_of_area_as_image` or the PNG), and only then render finals.
- Everything is made by a committed script, not by hand-editing in Blender.

## 2. Pack
- Stage frames from the PC with `device_stage_files` (max 50 per call) and run the packer, e.g. `python tools/blender/pack_resources.py <frames> assets/resources` (`pip install pillow numpy` if needed). Colonist sheets are packed in Blender, then staged.
- Check: sheet size = columns x cell width by rows x cell height, straight alpha, no grey shadow veil box (see `clean_shadow`), same ground anchor in every cell.

## 3. Import into Godot
- Replace the PNG and keep its `.png.import` so the uid and settings (mipmaps, lossless) stay. For a new sheet run `godot --headless --path . --import` and commit the new `.import` file.
- Update the constants listed above and the test checks, then run the headless tests (command in CLAUDE.md).

## 4. Screenshot check
- Take a "before" shot from main first. Then use the xvfb command in CLAUDE.md at `seed=42`, `zoom=1.25` and `2.0`, with `region=` for each region the art appears in, `elapsed=` for dusk, `mine=`/`walk=` for colonist art, `demo=1` for buildings.
- Read every image yourself. Put before/after in the PR.

## 3D models (phase B of the 3D port)
- `tools/blender/export_glb.py` exports glTF to `assets/models/` headless in the container (`pip install bpy pillow numpy` in a venv; no Blender install, no MCP, no PC). One asset takes about 3 minutes (Cycles bake), so run long batches with `nohup` in the background.
- Fix the look in the generator (`resource_sprites.py`, `colonist_sprites.py`, `building_models.py`) or in `DEPOSIT_TUNE` (post-bake colour: saturation cap, gain, highlight cap), never by hand in Blender.
- Follow the house style anchor and Codex `bpy` modeling direction rules in `docs/art-direction/README.md` (60/30/10 `Kit.finish()` palette, base/body/crown hierarchy, `>= 0.04 m` minimum feature thickness, value separation between adjacent `IVORY` parts, crisp bevels, no z-fighting).
- Check with `tests/model_sheet.tscn` (see README, 3D models), Read the image, run `godot --headless --path . --import` first so new glb files get `.import` files, and commit those.
- Sprite-only things are not exported (`res_*` objects: ground, soil mound, grass). Front of a model is +Z; colonist slots are `tint_*` materials.

## Acceptance checklist
- [ ] Rendered by a committed script with the shared camera and lights; scale matches colonist and trees.
- [ ] Matches the house style anchor in `docs/art-direction/README.md` (60/30/10 palette, base/body/crown silhouette, `>= 0.04 m` readable features, value separation, no ink outlines/grunge/z-fighting).
- [ ] Colours via `_lin()`, fitting the warm sun and green/teal terrain.
- [ ] Packer checks pass; sheet size matches the constants; every consumer updated.
- [ ] `.png` + `.import` committed, uid unchanged for replaced sheets; no raw frames in git.
- [ ] Tests pass.
- [ ] Screenshots reviewed: no square shadow boxes or cut-out edges, no pure black/blown-out areas, bases sit on the ground, each sprite readable at 1x, crisp at 2x.
- [ ] For big art changes, show the owner a midpoint shot before the full batch.

## Troubleshooting
- Timeout: split into one item per call; globals in `builtins` survive.
- Dark box around a sprite: shadow veil; check `clean_shadow` thresholds.
- Washed-out or oversaturated colour: missing `_lin()` or exposure.
- Sprite floats or sinks: script anchor, `World` anchor/ground-drop constants and the shader's ground value disagree.
- `device_commit_files` stale or refused: wait ~10 s and use `expectedMtimeMs`.
