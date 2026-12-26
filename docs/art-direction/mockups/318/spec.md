# Mossback (#318)

`assets/models/fauna/mossback.glb` is a slow garden tortoise found on jungle
floors and in damp meadow. Its footprint is 1.1 × 0.8 cells (1.60 m long ×
1.18 m wide at 1.47 m per cell). The tallest mushroom reaches 0.80 m above
the ground. Centre the pivot under the body at Z = 0. The nose points toward
Blender `-Y` (Godot `+Z`).

## Parts

Use broad matte facets with soft satin highlights. Keep separate forms at
least 0.04 m thick. The colour names describe the wildlife palette.

| Part | Tier | Colour | Size (m) | Views |
| --- | --- | --- | --- | --- |
| Oval dome with 12 exposed scutes, one at each end and five per flank | primary | OLIVE_BROWN with DARK_UMBER seams | 1.24 long × 1.18 wide, crown at 0.55 | all |
| Continuous flared shell rim above the legs | secondary | GOLDEN_TAN | 0.07 deep | all |
| Head with two heavy brows, a hooked beak and a folded neck between forelegs | primary | SAND_TAN with CREAM brows, beak and chin | 0.30 exposed length × 0.25 wide | all except back elevation |
| Eyes ×2 under the brows | accent | DARK_UMBER | 0.05 across | all except back elevation |
| Pillar legs ×4 in two pairs under the rim | primary | SAND_TAN | 0.22 across × 0.25 high | all |
| Blunt claws ×12, three across each foot | secondary | PALE_HORN | 0.05 across | all |
| Stub tail between the hind legs | secondary | SAND_TAN | 0.06 beyond rim × 0.09 wide | all except front elevation |
| Moss cap ×1 with a scalloped edge over the crown | primary | MEADOW_GREEN | 0.90 long × 0.80 wide, top at 0.60 | all |
| Fern fronds ×2, one arching out from each side of the cluster | secondary | LEAF_GREEN with darker folds | 0.24 spread × 0.15 rise each | all |
| Mushrooms ×3, tallest at rear centre, medium at front right and smallest at front left (animal’s own sides) | secondary | CREAM stems, WARM_ORANGE caps | 0.20, 0.15 and 0.11 high, caps 0.18, 0.14 and 0.10 across | all |
| Recessed underside discs ×3, one beneath each cap | accent | PALE_CYAN (`emit_cap`) | 0.04 deep | game, elevations, three-quarter, scale |

## Glow and motion

Only the undersides use `emit_cap`. Keep the pale cyan readable in daylight
without a halo. Anchor the garden to the shell through every clip.

| Clip | Motion |
| --- | --- |
| `idle_stand` | Breathe slowly through the neck and blink under heavy lids. Keep all four feet planted. |
| `idle_munch` | Stretch the neck down, take a bite, chew and ease back to standing. |
| `walk` | Shift weight across four slow steps. Keep each planted foot still until it lifts. |
| `flee` | In `retract`, fold the neck, draw in all four legs and tuck the tail as the shell settles. Loop `idle_shell` under cover. In `emerge`, peek out, brace the feet and lift the shell. |
| `special_bloom` | Unfurl both ferns and brighten the three undersides together, then ease back to resting spread and daylight glow. |

## Views

| File | Orthographic camera target and layout | Attempts | Kept |
| --- | --- | --- | --- |
| [game.png](game.png) | 48° down from the front left. Show the face and the garden together. | 1 | 1 |
| [elevations.png](elevations.png) | Level at 0° in four equal slots on one baseline. Front, right facing right, back, left facing left. | 3 | 3 |
| [three-quarter.png](three-quarter.png) | 48° down from front right and back left, 180° apart in equal slots on one baseline. | 3 | 3 |
| [top.png](top.png) | 90° down with the nose at the bottom edge. | 2 | 2 |
| [scale.png](scale.png) | 48° down. From left to right, colonist (1.65 m), silo (2.52 m diameter × 3.00 m high) and Mossback (1.60 m long × 0.80 m high). | 3 | 2 |

## Provenance

OpenAI’s built-in image generation tool produced all five views in one
session. Each prompt used [the Glimmerstag](../316/game.png) for wildlife
facets and glow and [the colony reference](../../reference.png) for house
style. The brief called for soft daylight on flat light grey with only a
contact shadow. Each companion view used [game.png](game.png) for identity.
The lineup also used [the shipped colonist and silo](../335/scale.png).

The elevation revisions lowered the silhouette and separated the four slots.
The rear three-quarter revisions moved the tall mushroom toward the tail
and restored the two smaller stems. The second plan widened the shell.
The second lineup reduced the tortoise. The third turned it sideways but
made it as long as the silo is wide, so the second stays.

## Known mockup differences

- The elevation profiles shorten the neck and make the garden look tall.
  Keep the 1.60 m length and 0.80 m total height. Far feet overlap near
  feet, and the back view exposes more claw tips than the rear turn.
- The fern pair faces the viewer even in profile. Use the overhead layout
  for the roots and rotate the whole garden with the shell. The rear turn
  enlarges the tallest cap. Keep the three diameters in the table.
- Scute seams, moss lobes and leaflet counts vary. Use the exposed ring in
  the plan and the broad bevels in the game view. The plan also enlarges
  the largest cap and hides all three glowing undersides.
- The elevated angles are approximate. The lineup redraws the shipped
  objects and places the highest cap near visor level in the image.
  Use the stated dimensions for a waist-high garden in the model.

## Accepted deviations (owner)
