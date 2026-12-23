# Meadow kit · #101

![Unit-scale boulder, planting and colonist above the five individual models](https://github.com/qdderuiter/planet-colony-survivor/blob/3fdddca0/docs/art-direction/meadow/sheet.jpg)

## Instancing handoff for #105

All five files are static Y-up scenes with a single MeshInstance3D, identity transform,
one opaque surface and a root at ground level. Sizes below are the imported Godot AABBs in
metres at unit scale. Allow extra room for yaw and scale when computing cluster bounds.

| Path | Width X | Height Y | Depth Z | Triangles |
| --- | ---: | ---: | ---: | ---: |
| res://assets/models/meadow/grass.glb | 0.352 | 0.107 | 0.322 | 21 |
| res://assets/models/meadow/tuft.glb | 0.564 | 0.265 | 0.522 | 33 |
| res://assets/models/meadow/rosette.glb | 0.763 | 0.242 | 0.670 | 60 |
| res://assets/models/meadow/lime.glb | 0.609 | 0.229 | 0.470 | 45 |
| res://assets/models/meadow/blossom.glb | 0.452 | 0.479 | 0.371 | 67 |

Use the imported mesh directly in one MultiMesh per model per batch. Its .glb.import maps
the Blender material to res://assets/models/meadow/meadow.tres. This single double-sided
material reads linear vertex colours, including the darker leaf roots. Use white as the
neutral instance tint. There are no collision shapes, animations, alpha cards or textures.

One of each totals 226 triangles. The #96 clump has 7–9 folded leaves at six triangles
per leaf (42–54 triangles) and one surface. The short blade and tuft are cheaper per
instance. Reserve the broader petrol rosette and paired pink and ivory flowers for accents.
Shared material alone does not batch different meshes.

## Seed 42 comparison

| Zoom | Original demo | Fixed preview beds |
| --- | --- | --- |
| 1.25× | [Before](https://github.com/qdderuiter/planet-colony-survivor/blob/3fdddca0/docs/art-direction/meadow/before-1.25.jpg) | [After](https://github.com/qdderuiter/planet-colony-survivor/blob/3fdddca0/docs/art-direction/meadow/after-1.25.jpg) |
| 2.0× | [Before](https://github.com/qdderuiter/planet-colony-survivor/blob/3fdddca0/docs/art-direction/meadow/before-2.0.jpg) | [After](https://github.com/qdderuiter/planet-colony-survivor/blob/3fdddca0/docs/art-direction/meadow/after-2.0.jpg) |

[Normal play with the HUD while walking left](https://github.com/qdderuiter/planet-colony-survivor/blob/3fdddca0/docs/art-direction/meadow/hud.jpg)

Base d188f230882caaa5a75aa3888f253e85a18c1669, Windows, Godot 4.7.2 stable,
Forward+ Vulkan, 1600×900. The preview adds 12 fixed beds to the same demo to judge
silhouette and scale. The original sprite deposits remain visible. Production placement,
batching and removal belong to #105. The walking capture uses the ordinary game scene.

Rebuild with Blender 5.3 or its bpy module. Repeating the export produced identical hashes.
Keep the import files and shared material. Run both demo commands again at zoom=2.0 with
new output names. Use absolute output paths when launching outside the project root.

~~~sh
python tools/blender/export_glb.py --asset meadow
godot --headless --import
godot --headless --fixed-fps 60 res://tests/test_runner.tscn
godot --resolution 1600x900 --fixed-fps 60 res://tests/meadow_sheet.tscn -- out=sheet.png
godot --resolution 1600x900 --fixed-fps 60 res://tests/screenshot.tscn -- seed=42 zoom=1.25 demo=1 frames=90 out=before.png
godot --resolution 1600x900 --fixed-fps 60 res://tests/meadow_preview.tscn -- seed=42 zoom=1.25 demo=1 frames=90 out=after.png
godot --resolution 1600x900 --fixed-fps 60 res://tests/screenshot.tscn -- seed=42 zoom=1.25 walk=left frames=90 out=hud.png
~~~
