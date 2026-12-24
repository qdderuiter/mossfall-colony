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

## Item icons

The mineral item icons are rendered from these models into `assets/resources/deposit_icons.png`. After changing a
deposit model, run `godot --path . res://tests/deposit_icons.tscn` (needs a display), import, and commit the sheet.

## Model contract

Use `Items.model_path(id)` at unit scale. Each static model in `assets/models/deposits/<id>.glb` has a ground
pivot at Y = 0 and one opaque mesh with one material. `tools/blender/deposit_models.py` sculpts a detailed
cluster and bakes it onto 2,600 triangles with 512 px albedo, normal and ORM (occlusion, roughness, metal) maps.
The footprint comes from the faceted model in `minerals.py`; height is 15% taller. Keep the `.glb.import`
files and the extracted `.jpg` files with theirs.

The sheet and comparison above show the earlier faceted models (#100). The meadow's edge pebbles still use
that faceted boulder (`assets/models/meadow/edge_stone.glb`), because thousands are on screen.
