# 3D look spike (throwaway)

Question: does the game look better as a Godot 3D scene with a fixed orthographic camera at the current 42 degree pitch than as the current 2D sprites? Nothing in the game uses this folder.

## Run it
- Assets: `/tmp/venv/bin/python spike3d/tools/export_glb.py --asset all` (needs `pip install bpy pillow`; reads `tools/blender/*.py`, does not change them). Cycles bakes colour + normal into one atlas per material group, decimated.
- Scene: `godot --path . res://spike3d/spike.tscn -- out=/tmp/s.png region=shore|jungle|plains|highlands time=day|dusk cam=ortho|persp|low zoom=1.25 frames=90`. `stress=1` adds 5000 MultiMesh instances, `shadows=0` switches shadows off. Prints `PERF` lines.
- 2D baseline timing: `res://spike3d/perf2d.tscn`.

## What is here
- `terrain3d.gdshader`: spatial port of `scripts/world/terrain.gdshader` (palette and noise copied; ponds are lowered into the mesh so they get banks).
- `spike.gd`: terrain patch from `WorldGen` seed 42, real deposits as props, one sun with shadows, AgX, glow, SSAO (Forward+ only), dusk with a lamp, colonist walk cycle, habitat module.
- Assets: tree (9.9k tris), tree LOD (1.5k), copper deposit (5.7k), colonist (rigid parts + walk animation), habitat.
- Screenshot pairs: `/mnt/project-files/screenshots/spike3d/`.

## Findings
Better in 3D:
- One sun for everything. Tree, rock, colonist and building shadows all fall the same way and cross the pond and the other objects.
- Ponds sit lower than the ground with a bank. Buildings have real volume. Dusk gets long shadows and real light.
- The colonist is at true scale (about 20% smaller next to trees than in 2D, which was problem 5 in camera-decision.md).

Worse in 3D (art, not structure):
- Baked leaves read as flat dark green triangles up close; colour is greyer and lower contrast than the Cycles sprites. The 2D trees and palms are clearly nicer.
- Baked rocks look worse: the azurite specks bake as bright blue dots and the stone is flat pink.
- Terrain shader keeps its look, but the grass tufts and deposit soil rings were left out (no `deposit_ground`).
- Placeholder colonist colours and habitat.

Performance: the container only has software OpenGL (Compatibility renderer, no SSAO), so absolute numbers mean nothing. Render time per frame: 3D scene about 0.3 to 0.5 s, 5000-instance stress about 3.3 s without shadows and 4.9 s with them. The 2D game has no render-time measurement here. Real numbers need a Forward+ run on the Windows PC.

## Verdict
Provisional: the coherence problem is solved by 3D and can't be solved by sprites, but art quality needs work first. Still to check on the PC: `spike.tscn` and `stress=1` at 1080p with Forward+ (target 60 fps at p95 with 5k instances).
