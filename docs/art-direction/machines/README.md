# Machine finishes · #104

![Daylight palette sampled from the imported models](https://github.com/qdderuiter/planet-colony-survivor/blob/3fdddca0/docs/art-direction/machines/after-palette.jpg)

[Previous palette](https://github.com/qdderuiter/planet-colony-survivor/blob/3fdddca0/docs/art-direction/machines/before-palette.jpg) · [Dusk](https://github.com/qdderuiter/planet-colony-survivor/blob/3fdddca0/docs/art-direction/machines/dusk.jpg) · [Walking with HUD](https://github.com/qdderuiter/planet-colony-survivor/blob/3fdddca0/docs/art-direction/machines/hud.jpg)

| Seed 42 demo | Before | After |
| --- | --- | --- |
| 1.25× | [Original](https://github.com/qdderuiter/planet-colony-survivor/blob/3fdddca0/docs/art-direction/machines/before-1.25.jpg) | [New finishes](https://github.com/qdderuiter/planet-colony-survivor/blob/3fdddca0/docs/art-direction/machines/after-1.25.jpg) |
| 2.0× | [Original](https://github.com/qdderuiter/planet-colony-survivor/blob/3fdddca0/docs/art-direction/machines/before-2.0.jpg) | [New finishes](https://github.com/qdderuiter/planet-colony-survivor/blob/3fdddca0/docs/art-direction/machines/after-2.0.jpg) |

[Pod window before](https://github.com/qdderuiter/planet-colony-survivor/blob/3fdddca0/docs/art-direction/machines/pod-before.jpg) · [Pod window after](https://github.com/qdderuiter/planet-colony-survivor/blob/3fdddca0/docs/art-direction/machines/pod-after.jpg)

The hull used to cover the lower part of the window. The lens and rim now follow the same
ellipsoid as the hull, with 20 mm of clearance at the lens edge. The imported mesh test
checks every outward-facing lens vertex against the hull. Use the model sheet with
`names=crash_pod zoom=1.35` for the close-up.

## Finish guide

Use Kit.finish with the existing material name so the game can still find its hooks.
Colours below are sRGB as imported by Godot. The Blender presets use linear RGB.
R and M on the sheet denote roughness and metallic. Each pair of samples uses a sphere
and the actual bevelled drill motor mesh. The five machines are shown at unit scale.

| Preset | sRGB | R | M | Typical use |
| --- | --- | ---: | ---: | --- |
| IVORY | #D3C9B4 | 0.66 | 0.04 | Curved shells, box housings and lids |
| ORANGE | #F37429 | 0.48 | 0.08 | Enamel bands, caps and intakes |
| CHARCOAL | #48515B | 0.62 | 0.18 | Plinths, ribs and frames |
| BRUSHED | #A0A9AF | 0.62 | 0.46 | Moving parts, rails and pipes |
| CYAN | #35B4CA | 0.40 | 0.00 | Indicators with 0.55 emission strength |

The solar grid retains its brighter matte ivory and cobalt. Furnace openings, warning
beacons, crops and windows retain their functional colours. A bevel takes at most 32%
of the shortest side, leaving a flat centre. Edges under 25 mm use two segments.

## Verification

Godot 4.7.2 stable on Windows, Forward+ Vulkan, 1600×900. Baseline d188f230882caaa5a75aa3888f253e85a18c1669.
The before palette uses the same review scene with baseline models. No gameplay or lighting
changes are needed. The 806 headless checks passed, including the new colour, metal and
emission checks. Shader caching was unavailable during capture.

- Comparing the 17 GLBs found the same 427 node names, parent relationships,
  399 mesh nodes and emission bindings. The static window rim now uses hull coordinates.
  All animation and lighting anchors retain their transforms. Grid footprints remain unchanged. The largest
  change in an outer mesh bound was 3.91 mm on the shore pump.
- Total indexed triangles fell from 108,044 to 94,308. The drone hub gained one orange
  material on its existing tower band, bringing the material total from 124 to 125.
  The mesh count is unchanged. These counts do not measure frame time.
- In the 1600×900 daylight sheets, the machine strip (rows 90–474) went from 1,659
  pure-white pixels to zero. The swatch strip (610–741) went from 2,753 to zero.
  This check excludes text and only describes the sampled lighting.

## Reproduce

Export with Blender 5.3 or bpy. Repeat the demo with zoom=2.0 and a different output path.
For dusk add elapsed=320. For walking replace demo=1 with walk=right.

~~~sh
python tools/blender/export_glb.py --asset buildings
godot --headless --import
godot --headless --fixed-fps 60 res://tests/test_runner.tscn
godot --resolution 1600x900 --fixed-fps 60 res://tests/machine_palette.tscn -- out=palette.png
godot --resolution 1600x900 --fixed-fps 60 res://tests/screenshot.tscn -- seed=42 demo=1 zoom=1.25 frames=90 out=demo.png
~~~
