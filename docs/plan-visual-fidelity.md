# Plan: push the map and colonist toward a UE5-like look

Written by Opus (2026-12-12) after Quinten asked "is this the best you can do? Try to resemble UE5." Implemented by Sonnet subagents (max effort), three tracks in parallel, merged into one PR.

## Honest target

UE5's look comes from Nanite (film-density meshes), Lumen (dynamic GI and reflections), Megascans (scanned PBR materials) and MetaHuman-grade characters. Godot 4.7 Forward+ has none of those, and our assets are procedural Blender scripts, not scans. What we *can* get close to, from our fixed 3/4 camera:
- physically based materials everywhere (albedo, normal, roughness, height) instead of flat painted colour;
- real 3D props with shadows instead of billboard sprites;
- dense ground cover that moves in the wind;
- soft sun shadows, screen-space AO and indirect light, sky-lit ambient, gentle height fog, filmic tone mapping, bloom, anti-aliasing;
- water with depth absorption, refraction, reflections and shore foam;
- a colonist that is one skinned, textured mesh with real animation.
The gap that stays: no true GI bounce at UE5 quality, no photogrammetry detail, no cinematic character faces. We say that to Quinten plainly.

## Where we are (before shots, seed 42, Forward+ via lavapipe)
- Ground: one procedural shader, flat painted colour with a repeating "clover" tuft pattern; reads as a 2D texture.
- Deposits and trees: still `StopgapViews` billboard Sprite3Ds (phase D of `plan-3d-port.md` never landed). Ragged cut-out edges, no real shadows, lit by hand. The baked glb models already exist in `assets/models/{deposits,trees}/`.
- Water: lovely colours, but flat, no depth, no refraction, lines look painted.
- Lighting: Linear tonemap, colour background (no sky), SSAO only, shadow blur 1.5, no fog, no AA.
- Colonist: rigid primitives on pivots, flat material colours, three keyed clips.

## Shared rules (all tracks)
- Forward+ is the target (Quinten's PC); Compatibility (`opengl3`) must still run and look acceptable, and tests stay headless and green.
- Keep the palette Quinten likes (warm calm green/blue, Venus gold highlands). Materials add detail, not new hues.
- Everything heavy goes behind a **graphics quality** setting (Low / Medium / High / Ultra, default High), saved in `GameSettings` and shown in the Settings menu.
- Screenshots in the container with Forward+:
  `VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.json xvfb-run -a -s "-screen 0 1600x900x24" godot --rendering-driver vulkan --rendering-method forward_plus --path . res://tests/screenshot.tscn -- out=... seed=42 zoom=1.25` (~50 s each, software Vulkan; `apt-get install -y mesa-vulkan-drivers` if missing). Also one Compatibility shot per track.
- Follow CLAUDE.md conventions (typed GDScript, consts with comments, `.uid`/`.import` files committed).
- Blender: `/tmp/venv/bin/python` has `bpy` 5.3.1. Bakes take minutes, so run with `nohup` and poll. Max 3 of the container's 4 threads per render.

## Track A: world look (lighting, post, terrain materials, ground cover, water)
1. **Environment** (`world_light.gd`): `Sky` with `ProceduralSkyMaterial` (colours from the current day/night consts) as ambient and reflection source; tonemap AgX (fallback ACES if AgX washes the palette), exposure/white tuned so mean luminance matches the before shot within 10%; SSAO tuned, SSIL on High+, SDFGI only if it works with the orthographic camera and improves the shot (try it, keep it Ultra-only if costly); height fog (light, warm, thicker at dusk) and a soft distant haze; glow with HDR threshold so only emissives and water glints bloom; `light_angular_distance` ~1.5 for soft PCSS-like shadows, shadow atlas 4096 on High; anti-aliasing: TAA + FXAA on High, MSAA 2x on Medium, none on Low; optional subtle tilt-shift DOF (far blur) on Ultra if it helps depth with the ortho camera.
2. **Terrain PBR**: generate 5 tileable material sets in Blender from procedural node trees (meadow grass/soil, jungle floor (moss, leaf litter), highland rock/gravel, sand, wet mud), baked to 1024² albedo + normal + ORM (roughness, height in a channel). Write `tools/blender/terrain_materials.py`; outputs in `assets/terrain/`. In `terrain3d.gdshader` blend them by the existing land weights with **height-based blending**, break tiling with a cheap stochastic/rotated-sample trick and macro variation from the existing fbm, then multiply by the existing palette colour so the biome hues hold. Real normal maps feed `NORMAL_MAP`. Remove the clover tuft pattern once real texture detail replaces it.
3. **Ground cover**: grass clumps, ferns (jungle), small flowers (meadow), pebbles and gravel (highlands, shore) modelled in Blender as low-poly cards/meshes with baked textures (`tools/blender/ground_cover.py`, glb in `assets/models/cover/`). Placed with one `MultiMeshInstance3D` per terrain chunk and type, density from land weights, none on water, deposits, buildings or zones being built on (refresh a chunk when a building is placed/removed). Wind sway in a small vertex shader, colour taken from the terrain palette at the root so it blends into the ground. `visibility_range` fade; density scaled by the quality setting (Low = off).
4. **Water**: own mesh/surface for water cells (or a water pass in the terrain shader if that is simpler), using `DEPTH_TEXTURE` for depth absorption and shore fade, `SCREEN_TEXTURE` refraction, two scrolling normal maps (baked in Blender or generated), Fresnel sky reflection, SSR on High+, animated foam from the existing shoreline band. Keep the current colours as the absorption colours (Quinten likes the water). Compatibility path keeps today's look.
5. **Perf tools**: an F3 overlay (FPS, frame ms, draw calls, primitives) and `bench=1` screenshot arg that flies the camera over plains, jungle, shore and highlands for 20 s per quality level and prints `BENCH quality=<q> avg_fps=.. p1_low=.. ms_p95=..`. Also a `quality=<low|medium|high|ultra>` arg for screenshots.

## Track B: real 3D props (phase D)
1. Replace the deposit and tree billboards in `StopgapViews` with the glb models: one `MultiMeshInstance3D` per mesh surface per chunk per type (or plain instances if count stays low; measure draw calls), position/jitter from the existing `sprite_info` data, rotation seeded per cell, scale matched so models are the same size on screen as today's sprites (compare shots side by side). Mining/depletion updates one instance. Trees use the `_lod` glb past a `visibility_range`.
2. Shadows: props cast real shadows; deposits sit in the existing `deposit_ground` soil rings.
3. Re-bake in Blender where the 3D models look worse than the sprites: known issues are black decimation specks on malachite/gold, copper azurite too blue, salt blown white, lithium flat. Raise bake resolution to 2048 for trees/deposits, add a proper normal + roughness map, and give tree leaf cards translucency (`backlight`) and wind sway (vertex shader on leaf surfaces, by vertex height).
4. Keep `world.sprite_info()` for 2D logic/tests; the view stops reading the sheets. Do not delete the sprite sheets yet (phase H).

## Track C: colonist HD (Blender)
1. New generator `tools/blender/colonist_hd.py`: one continuous suit body (subdivision-modelled from a clean quad base, ~20-30k tris at export), separate hard parts (helmet shell, chest plate, backpack life-support with hoses, gloves, boots with treads, knee/elbow pads, belt with pouches). High-poly detail (panel seams, stitching, fabric folds at joints, tread pattern, scuffs) baked to a 2048² normal map; albedo + ORM baked too (grime in creases from AO/curvature). Proportions heroic-realistic (about 7.5 heads), same height in metres as today's colonist so it matches trees and buildings.
2. Visor: separate glass material (dark tinted, high metallic-ish specular, low roughness) so it reflects the sky; slot `tint_visor`.
3. Recolour: keep the `tint_suit__*`, `tint_accent__*`, `tint_visor__*` material naming with grey/white base textures so `ModelLoader.tint_colonist` still works unchanged (multiply).
4. Rig: armature (~20 bones: pelvis, spine x2, neck, head, shoulders, upper/lower arms, hands, thighs, shins, feet), skinned with automatic weights then cleaned (hard parts weighted 100% to one bone). Pickaxe as an object parented to the right-hand bone named `pick_*`.
5. Animations (same names, the game already plays them): `idle` (breathing, small weight shift, 2-3 s loop), `walk` (proper gait: heel strike, hip sway, counter arm swing, head bob, matched to `Player` speed so feet don't slide), `mine` (anticipation, swing with torso twist, impact, recovery; length matched to the mine interval). glTF export with skinning and NLA tracks (Blender 5: ACTIVE_ACTIONS / NLA, see `export_glb.py` gotchas).
6. Export via `export_glb.py --asset colonist` (replace the old exporter entry), check in game at zoom 2.0 with `mine=` and `walk=`, and the character select screen.

## Acceptance
- Before/after pairs at seed 42, zoom 1.25 and 2.0: plains, jungle, shore, highlands, dusk (`elapsed=430`), `demo=1`, `mine=right`, `walk=down`; menu `scene=characters`. All in Forward+, plus one Compatibility shot.
- CLAUDE.md look checks: nothing pure black or blown out, no square edges, sprites/props sit on the ground, palette holds.
- Tests pass headless, with new `check()`s (quality setting saved/applied, props are 3D nodes, colonist has a Skeleton3D and the three clips).
- `bench=1` numbers from Quinten's PC on High: target p95 <= 16.7 ms at 1080p; if over, tune High down until it fits and leave the rest on Ultra.
