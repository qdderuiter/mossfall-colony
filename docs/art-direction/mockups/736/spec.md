# Adult human player colonist (#736)

**Approved by the owner, 2026-12-22.** One shared player for Nova, Kael, Mira and Juno. The three views show the default body with Mira's green wrap. Settlers retain their species models.

The neutral silhouette occupies about 0.58 × 0.31 cells (0.85 × 0.46 m), including arms and hair. Height to the crown is about 1.94 m. Centre the origin between the soles at ground level. The face and toes point forward (Blender −Y, Godot +Z). Right and left belong to the character.

Use the owner's three anime references for the layered scarlet hair, bright blue-green eyes and clean light shapes. Give this original adult explorer a long jaw, level gaze, relaxed shoulders and an even stance. Keep the hair narrow behind the arms so the waist reads from above. Keep the sarong opaque and closed from high on the chest to mid-calf. The entire outfit consists of this one wrap and plain low work shoes.

## Parts at rest

Sizes are approximate. The garment rows describe regions of one cloth. The colour names for skin, hair and eyes describe fixed swatches.

| Part | Tier | Colour | Size (m) | Views |
| --- | --- | --- | --- | --- |
| Head and neck | primary | warm light skin | head 0.25 wide × 0.31 high | game, elevations, three-quarter, scale |
| Layered hair with swept fringe and tapered back to mid-back | primary | scarlet with deep red shaded planes | 0.36 wide × 0.77 long | all |
| Eyes ×2 | accent | blue-green, dark lashes | 0.05 wide each | game, front and profiles, front-right, scale |
| Shoulders and arms ×2 | secondary | warm light skin | shoulder centres 0.606 apart, 0.69 shoulder to palm | all |
| Hands ×2 | secondary | warm light skin | 0.10 wide × 0.18 long | game, elevations, three-quarter, scale |
| Sarong, upper wrap | primary | preset suit tint | 0.48 across chest, 0.37 at waist, top at 1.36 | game, elevations, three-quarter, scale |
| Sarong, hip to hem | primary | preset suit tint | 0.51 across hips, 0.55 at hem, hem at 0.335 | game, elevations, three-quarter, scale |
| Folded upper edge | secondary | same cloth | 0.06 high | game, elevations, three-quarter, scale |
| Front overlap tucked toward wearer's left | accent | same cloth | 0.05 visible fold, 0.18 or more concealed return | game, front, front-right, scale |
| Lower legs ×2 | secondary | warm light skin | 0.20 visible below hem | game, elevations, three-quarter, scale |
| Low work shoes ×2 | secondary | CHARCOAL | 0.15 wide × 0.30 deep × 0.14 high each | game, elevations, three-quarter, scale |

## Colour and silhouette

Use the existing `tint_` suit material for the entire wrap, including the folded edge and underlap. Take the suit RGB directly from [the presets](../../../../scripts/core/characters.gd). Nova wears ivory (0.95, 0.92, 0.85), Kael orange (0.93, 0.55, 0.22), Mira leaf green (0.42, 0.68, 0.40) and Juno wine red (0.62, 0.20, 0.26). Fold depth supplies the shadows. Leave off patterns, contrasting trim, belts and hardware. Keep a gap between arms and waist at 48° down. Leave the shoulders clear between hair and cloth so the red and orange variants stay legible.

At zero, keep a smooth transition between the rib cage, waist, hip and thigh. Give each region its own contour at 1.25× and 2.0×. For [#735](https://github.com/qdderuiter/planet-colony-survivor/issues/735), each slider runs from −100 to +100 in steps of 5. Zero is the baseline. At the two ends, use 85% and 115% for each local measure.

| Shape | What changes on body and cloth |
| --- | --- |
| `body_bust` | Chest width and depth including the upper fold. Keep the shoulders fixed. |
| `body_waist` | Girth at the narrowest part of the torso. Fade to zero before the chest and hip. |
| `body_hips` | Width and seat depth around the pelvis. Keep the upper thigh contour independent. |
| `body_thighs` | Upper-leg girth below the hip. Carry it into the outer drape and taper out above the knees. |

Keep the inner and outer folds together through every change. Set hip height through the skeleton at 92–108% of its 0.965 m rest value, with feet planted and the hem halfway from knee to ankle. Keep the horizontal envelope inside one 1.47 m cell at both extremes.

## Motion and attachments

Follow [the existing rig](../../../../tools/blender/colonist_motion.py). Preserve the head, chest, pelvis and limb chains, `socket_boot_r`, `socket_boot_l`, `socket_hand_tool`, `socket_pick_tip`, `socket_backpack`, `lamp_chest` and `anim_pick`. The back socket stays empty. No suit, helmet, visor or pack. Keep the upper hair on the head and blend the trailing locks toward the chest behind the shoulders, clear of the arms.

- **Idle.** Weight the upper edge to `anim_chest`, blending into `anim_pelvis` at the waist. Give the front tuck a broad hidden return and the back a folded-in reserve below the seat. Both lie closed at rest.
- **Walk.** Below the hip, let each outer half follow its own `anim_thigh_*` and progressively its `anim_shin_*` below the knee. The front layers slide across one another as the leading knee advances. The rear fold unfolds between the legs. Blend the fold roots across the pelvis and taper the shared weights toward the hem. Keep enough hidden cloth for both leads and the 0.19 m foot lift. Avoid a rigid tube or a single taut face spanning opposite shins.
- **Mine.** Allow the rear fold to open for the staggered stance and the front panel to move out over bent knees during the 0.145 m hip drop. Keep the upper edge with the leaning chest and the hands clear for the two-handed grip.

These are design targets. During implementation check coverage and intersections through the full clips at neutral and both extremes, then check the existing triangle, material and surface budgets at zero.

## Known mockup differences

Hair volume and fabric folds vary slightly between angles; `game.png` wins.

## Accepted deviations (owner)

- `top.png` and `scale.png` are waived: the image generator hit its limit.
- The model uses the game's soft matte look: no ink outlines or cel-shading.
