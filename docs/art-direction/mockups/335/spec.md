# Geothermal tap and hot spring (#335)

Approved by the owner on 2026-12-24 as Blender renders beside the real silo and colonist (`scale.png`, `tap_*.png`, `spring_*.png`).
Generators: `_geothermal_tap` and `_hot_spring` in `tools/blender/building_models.py`.

## Geothermal tap

Footprint 2×2 cells (2.94 × 2.94 m), height 1.83 m. Front: gauge panel and valve wheel.

| Part | Tier | Colour | Size (m) | Views |
| --- | --- | --- | --- | --- |
| basalt rocks in a ring, open at the front | secondary | dark basalt (`BASALT`) | ring 2.55 Ø, rocks about 0.4 | all |
| vent glow, nine-sided (`emit_vent`) | accent | orange-yellow, glowing | 2.04 Ø × 0.05 | all |
| plinth, eight-sided | secondary | CHARCOAL | 1.9 Ø × 0.16 | all |
| well drum and domed cap | primary | IVORY | 1.16 Ø, top at 1.33 | all |
| well band | accent | ORANGE | 1.26 Ø × 0.14 | game, side |
| cap collar | secondary | CHARCOAL | 1.26 Ø × 0.14 | all |
| stack with dark lip | secondary | BRUSHED, CHARCOAL | 0.34 Ø × 0.55 | all |
| turbine boxes ×2, orange band each | primary | IVORY, ORANGE | 0.46 × 0.62 × 0.55 | all |
| fans ×2 (`anim_fan`, `anim_fan_2`) on a dark ring | secondary | BRUSHED, CHARCOAL | 0.3 long, ring 0.38 Ø | all |
| pipes ×2, legs ×4 | secondary | BRUSHED, CHARCOAL | 0.18 Ø, 0.12 Ø | all |
| gauge panel with light (`lamp_status`, `emit_status`) | accent | CHARCOAL, CYAN | 0.42 × 0.3 | game, side |
| valve wheel | accent | ORANGE | 0.37 Ø | game, side |

## Hot spring

Footprint 3×3 cells (4.41 × 4.41 m), height 1.28 m. Front: deck with handrails.

| Part | Tier | Colour | Size (m) | Views |
| --- | --- | --- | --- | --- |
| sand bed, fourteen-sided | secondary | sand | 3.9 Ø × 0.08 | all |
| water (`emit_water`) | primary | turquoise, faint glow | 3.1 Ø, surface at 0.155 | all |
| grey and tan rim rocks, open at the front | primary | grey stone, tan stone | about 0.5 and 0.35 | all |
| deck: planks ×5 and a step | secondary | WOOD | 1.25 × 1.07 | all |
| handrails ×2 | secondary | BRUSHED | 0.09 Ø, top at 0.72 | all |
| lantern post (`lamp_lantern`, `emit_lantern`) | accent | CHARCOAL, IVORY, warm yellow | 1.28 high | all |

`emit_steam` is an empty node on both models: above the stack and at the middle of the water.

## Known mockup differences

- The steam puffs and water ripples stand in for in-game effects and are not part of the models.
- `game.png`, `three-quarter.png` and `top.png` pair the approved `*_game`, `*_side` and `*_top` renders under the standard names. The side view is 22° down, and the top view has the front at the top.
- `elevations.png` was not in the approved set. It was rendered later from the same concept shapes: front, right, back, left. With no visible ground line it also shows the buried halves of the rocks.

## Small additions in the models

- Rocks are cut flat at the ground, and the tap's ring is 5 mm tighter so it stays inside 2×2 cells.
- Two bearers under the deck, so its front edge does not float.
- The fan bars are 0.04 m thick instead of 0.02 m, the minimum readable size.

## Accepted deviations (owner)

None yet.
