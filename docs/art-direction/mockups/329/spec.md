# Player gear: backpack, tools and boots (#329)

Five wearable colonist gear models (`gear_backpack.glb`, `gear_tool_mk1.glb`, `gear_tool_mk2.glb`, `gear_tool_mk3.glb`, `gear_boots.glb`) sized to the shipped 1.65 m explorer colonist (`tools/blender/colonist_model.py`, `scripts/core/gear.gd`). All parts follow the 60 / 30 / 10 house palette (`IVORY`, `CHARCOAL` / `BRUSHED`, `ORANGE` + `CYAN`) with chunky readable geometry (`>= 0.04 m` minimum feature thickness) so every tier upgrade reads clearly at gameplay zoom `1.25`.

**Lineup display order (left to right on one shared ground line):** `gear_backpack`, `gear_tool_mk1`, `gear_tool_mk2`, `gear_tool_mk3`, `gear_boots` (left + right pair). Front faces `-Y` in Blender (`+Z` in Godot): the backpack shows its outer modular shell to the front (harness frame on its back), each pick stands upright on its pommel with its pick blade and counter-head spanning left–right across width for maximum silhouette clarity, and the pair of boots faces forward toes-first.

**Runtime hookups & sockets:**
- `socket_back`: attachment empty for `gear_backpack.glb` (corresponds to `socket_backpack` on `anim_chest` in `tools/blender/colonist_motion.py`).
- `socket_hand`: attachment empty for `gear_tool_mk1.glb`, `gear_tool_mk2.glb`, and `gear_tool_mk3.glb` (corresponds to `socket_hand_tool` on `anim_glove_r`; haft grip radius matches `HAFT = 0.033 m`).
- `socket_foot_l` / `socket_foot_r`: attachment empties for the left and right meshes of `gear_boots.glb` (corresponds to `socket_boot_l` / `socket_boot_r` on `anim_boot_l` / `anim_boot_r`).
- `emit_blade`: glowing emissive mesh/material node on `gear_tool_mk3.glb` for the faceted crystal-resonance pick blade.

## `gear_backpack.glb` (`socket_back`)

Dimensions: `0.44 W × 0.26 D × 0.52 H` m (matches the colonist torso width and existing pack envelope `0.456 × 0.253 × 0.565` m).

| Part | Tier | Colour | Size (m) | Views |
| --- | --- | --- | --- | --- |
| main utility pack casing (bevelled modular hull) | primary | IVORY | 0.40 × 0.22 × 0.44 | all |
| top hinged lid cap (bevelled overhanging hood) | primary | IVORY | 0.42 × 0.23 × 0.12 | all |
| harness frame, perimeter base bumper, twin front vertical compression straps with brushed buckles, shoulder straps & top carry handle | secondary | CHARCOAL, BRUSHED | 0.44 × 0.26 × 0.52 overall | all |
| top lid clasp latch & horizontal lower-body safety stripe | accent | ORANGE | latch 0.10 × 0.05 × 0.08; stripe 0.06 H | game, elevations, three-quarter, scale |
| cylindrical side utility canister with dual clamp rings (right flank, viewer's right) | secondary | BRUSHED, CHARCOAL | 0.10 Ø × 0.28 H | all |
| compact side utility pouch (left flank, viewer's left) | secondary | IVORY, CHARCOAL | 0.06 × 0.12 × 0.16 | all |
| recessed status charge bar (upper outer panel) | accent | CYAN | 0.14 × 0.04 × 0.04 | game, elevations (front), three-quarter (front-right), scale |
| lower recessed intake grille with 4 horizontal louver slats | secondary | CHARCOAL, BRUSHED | 0.20 × 0.05 × 0.11 | game, elevations (front), three-quarter (front-right), scale |

## `gear_tool_mk1.glb` (`socket_hand`)

Dimensions: `0.34 W × 0.12 D × 0.68 H` m. Starter colony mining pick (`tool_mk1`, 1.0× speed).

| Part | Tier | Colour | Size (m) | Views |
| --- | --- | --- | --- | --- |
| chunky cylindrical haft (brushed upper shaft, dark charcoal lower grip) | primary | CHARCOAL, BRUSHED | 0.066 Ø × 0.62 H | all |
| flanged pommel end-cap | secondary | CHARCOAL | 0.085 Ø × 0.05 H | all |
| grip collar band (mid-haft above grip) | accent | ORANGE | 0.082 Ø × 0.07 H | all |
| chunky head socket block with lower neck collar | secondary | CHARCOAL | 0.11 × 0.11 × 0.11 | all |
| bevelled steel pick-and-adze head (curved pick spike left + shorter tapered adze counter-blade right) | primary | BRUSHED | 0.34 W × 0.09 D × 0.09 H | all |

## `gear_tool_mk2.glb` (`socket_hand`)

Dimensions: `0.40 W × 0.15 D × 0.74 H` m. Reinforced pneumatic mining pick (`tool_mk2`, 1.4× speed).

| Part | Tier | Colour | Size (m) | Views |
| --- | --- | --- | --- | --- |
| reinforced haft (brushed upper shaft + ribbed dark charcoal grip sleeve) | secondary | CHARCOAL, BRUSHED | 0.072 Ø × 0.64 H | all |
| weighted flanged pommel cap | secondary | CHARCOAL | 0.095 Ø × 0.06 H | all |
| grip collar & pneumatic shroud front bumper trim | accent | ORANGE | collar 0.092 Ø × 0.08 H; bumper 0.05 thick | all |
| bevelled pneumatic head shroud (armored ivory casing over charcoal structural cradle) | primary | IVORY, CHARCOAL | 0.20 × 0.15 × 0.16 | all |
| heavy curved pick blade (left) + octagonal flat pneumatic hammer counter-head (right) | primary | BRUSHED | 0.40 W × 0.11 D × 0.12 H | all |
| recessed pneumatic power cell (centered on head shroud face) | accent | CYAN | 0.09 × 0.04 × 0.05 | game, elevations, three-quarter, scale |

## `gear_tool_mk3.glb` (`socket_hand`)

Dimensions: `0.46 W × 0.18 D × 0.80 H` m. High-tier crystal-resonance mining pick (`tool_mk3`, 2.0× speed) — unmistakable tier jump at zoom 1.25.

| Part | Tier | Colour | Size (m) | Views |
| --- | --- | --- | --- | --- |
| heavy armored haft (ivory lower sleeve with charcoal grip channel, brushed upper shaft) | secondary | IVORY, CHARCOAL, BRUSHED | 0.078 Ø × 0.66 H | all |
| weighted emitter pommel cap | secondary | CHARCOAL, BRUSHED | 0.105 Ø × 0.07 H | all |
| twin power rings (mid-shaft & upper emitter neck, with thin cyan trim) | accent | ORANGE, CYAN | 0.11 Ø × 0.05 H each | all |
| bold crystal-emitter head housing (bevelled ivory shell over dark charcoal frame) | primary | IVORY, CHARCOAL | 0.24 × 0.18 × 0.19 | all |
| twin angled side resonance coils (brushed flank cylinders with cyan core rings below head) | secondary | BRUSHED, CYAN | 0.07 Ø × 0.14 L each | all |
| glowing faceted crystal-resonance pick blade (`emit_blade`) + brushed mounting collars & compact counter-fin | primary | CYAN (`emit_blade`), BRUSHED | 0.46 W × 0.12 D × 0.14 H | all |

## `gear_boots.glb` (`socket_foot_l` / `socket_foot_r`)

Dimensions: `0.23 W × 0.35 D × 0.28 H` m per boot (shown as a matched pair, ~0.52 W total side-by-side; fits over the colonist boot envelope `0.222 × 0.351 × 0.24` m).

| Part | Tier | Colour | Size (m) | Views |
| --- | --- | --- | --- | --- |
| thick treaded outsole & lugged heel base (×2) | secondary | CHARCOAL | 0.23 × 0.35 × 0.07 each | all |
| bevelled ankle & shin armor cuffs with dark interior collar liner (×2) | primary | IVORY, CHARCOAL | 0.21 × 0.24 × 0.19 each | all |
| armored toe cap & horizontal dark instep flex strap (×2) | secondary | CHARCOAL, BRUSHED | 0.21 × 0.16 × 0.12 each | all |
| heel stabilizer yoke & toe bumper trim (×2) | accent | ORANGE | heel 0.22 × 0.10 × 0.12; toe trim 0.16 × 0.05 × 0.05 | all |
| recessed outer-ankle stride-booster strip (×2, outer flank of each boot) | accent | CYAN | 0.04 × 0.11 × 0.05 each | game, elevations (front/left/right), three-quarter, scale |

## Views

| File | Requested camera and layout |
| --- | --- |
| [game.png](game.png) | Approved front-facing hero, game camera (48° down) |
| [elevations.png](elevations.png) | Level (0°), front, right, back and left in four equal slots on one baseline |
| [three-quarter.png](three-quarter.png) | 48° down, front-right and back-left in two equal slots |
| [top.png](top.png) | 90° down, front at the bottom, picks upright with shafts hidden |
| [scale.png](scale.png) | 48° down, 1.65 m explorer on the left beside the gear |

## Provenance

- Nano Banana generated the hero using the art direction reference, #334 game view and #335 scale view. The second of two completed attempts is the approved PNG. A third request to steepen the pitch and separate the picks hit HTTP 429 `RESOURCE_EXHAUSTED`.
- At the owner's request, built-in OpenAI image generation produced the other four views using `game.png` throughout and [#335's scale view](../335/scale.png) for the explorer. Each took three attempts. The third PNG was kept for each.
- The elevation revisions turned the rear blades. The three-quarter revisions adjusted the rear orientation and steepened the view. The plan revisions aligned the heads horizontally and shortened the visible coils. The scale revisions raised the camera and enlarged the explorer relative to the gear.

## Known mockup differences

Use the part tables for dimensions and placement, then the approved hero for appearance.

- **Elevations:** The front pick heads crowd each other. The rear Mk3 fin overlaps the crystal instead of sitting opposite it. Both pack profiles show the pouch where the left elevation should show the canister. The end-on picks repeat the same face and the boots are spread apart for visibility.
- **Three-quarter:** The rear Mk1 repeats the front orientation, the Mk2 hammer is shortened and the Mk3 counter-fin is elongated. The rear boots show toe-like straps across the orange heels. Keep the heel yokes distinct from the instep straps and mirror the outer ankle lights.
- **Top:** The pack grille and Mk2 cyan cell remain visible from above. Keep both on the front face. The Mk2 head looks nearly as narrow as the Mk1 and the boot pair looks undersized relative to the crystal pick.
- **Scale:** The explorer is a generated likeness with a rounder suit and larger helmet. The spare boots look narrower than the worn pair. Camera pitch and relative sizes are approximate. Fit the models to the shipped sockets and dimensions above.
- **Camera pitch (`game.png`):** Rendered at a gentler ~20–25° downward pitch rather than the canonical 48° orthographic game pitch.
- **Mk2–Mk3 tip proximity (`game.png`):** The glowing cyan tip of `gear_tool_mk3`'s `emit_blade` lightly grazes the lower-right edge of `gear_tool_mk2`'s octagonal hammer counter-head due to tight horizontal spacing in the lineup; in Blender each tool is modeled as a separate `.glb` with full clearance.
- **Foreshortened rear/flank features (`game.png`):** Because `game.png` is straight front-facing, the backpack's rear shoulder straps, the boots' rear orange heel stabilizers, and the left boot's outer-left cyan stride-booster strip are partially hidden by silhouette angle; model `gear_boots.glb` as a symmetric mirrored pair (`socket_foot_l` / `socket_foot_r`) and include full rear harness straps on `gear_backpack.glb` per the part tables.

## Accepted deviations (owner)

None yet.
