# Faceted deposits · #100

![The twelve minerals and three unchanged plants with their resource IDs](https://github.com/qdderuiter/planet-colony-survivor/blob/3fdddca0/docs/art-direction/deposits/after-sheet.jpg)

[Previous models](https://github.com/qdderuiter/planet-colony-survivor/blob/3fdddca0/docs/art-direction/deposits/before-sheet.jpg) · [Normal mining with the HUD](https://github.com/qdderuiter/planet-colony-survivor/blob/3fdddca0/docs/art-direction/deposits/hud.jpg)

| Seed 42 demo | Previous GLBs | Faceted GLBs |
| --- | --- | --- |
| 1.25× | [Before](https://github.com/qdderuiter/planet-colony-survivor/blob/3fdddca0/docs/art-direction/deposits/before-1.25.jpg) | [After](https://github.com/qdderuiter/planet-colony-survivor/blob/3fdddca0/docs/art-direction/deposits/after-1.25.jpg) |
| 2.0× | [Before](https://github.com/qdderuiter/planet-colony-survivor/blob/3fdddca0/docs/art-direction/deposits/before-2.0.jpg) | [After](https://github.com/qdderuiter/planet-colony-survivor/blob/3fdddca0/docs/art-direction/deposits/after-2.0.jpg) |

## Scope and reproduction

The baseline is d188f230882caaa5a75aa3888f253e85a18c1669. This revision draws deposits as sprites.
The comparison uses the same test-only preview on both sides, hiding mineral sprites and placing
GLBs at terrain height with the original cell jitter. Plants, trees, HUD and terrain shading stay
in place. Repeated IDs have the same orientation. Runtime selection, rotation and grounding
on uneven terrain belong to #98. The separate mining capture uses the unmodified gameplay
renderer and shows the iron prompt and one item in the hotbar.

Windows, Godot 4.7.2 stable, Forward+ Vulkan, 1600×900. Run from the project root after import.
Repeat the first command with zoom=2.0 and a new output path. For the before images, use the
baseline deposit directory and reimport it while keeping the preview scene.

~~~sh
godot --resolution 1600x900 --fixed-fps 60 res://tests/deposit_preview.tscn -- seed=42 elapsed=0 demo=1 frames=90 zoom=1.25 out=demo.png
godot --resolution 1600x900 --fixed-fps 60 res://tests/model_sheet.tscn -- group=deposits labels=1 out=sheet.png
godot --resolution 1600x900 --fixed-fps 60 res://tests/screenshot.tscn -- seed=42 zoom=1.25 mine=right frames=90 out=hud.png
~~~

## Model contract for #98

Use Items.model_path(id) at unit scale. Each static model in `assets/models/deposits/<id>.glb`
has a ground pivot at Y = 0, one opaque mesh and one material. No shadow planes or texture
atlases are needed. Keep the matching .glb.import files for vertex colours. Footprints span
1.36–1.39 m across and 0.90–1.06 m deep. Heights range from 0.61 to 0.99 m.

Blender 5.3.0 produced identical hashes on repeat export. Across the 12 GLBs, indexed triangles
fell from 41,221 to 1,940 and file size from 9,726,332 to 177,580 bytes. Each model still uses
one surface per render pass. These are asset counts, not frame timing measurements.
The Godot headless suite passed 837 checks, including ground height, surface count and colour
import for every mineral.
