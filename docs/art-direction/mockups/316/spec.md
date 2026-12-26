# Glimmerstag and fawn (#316)

The Glimmerstag sets the glow treatment for wildlife #316–#322. In daylight the
mint glass reads first. At dusk the small cyan-white tips catch the eye. Keep
the silhouette of a shy, alert roe deer, with its weight on four hooves.

The muzzle faces Blender `-Y` (Godot `+Z`). Centre the pivot under the body at
ground level, with the soles at Z = 0. Footprints use length × width, at
1.47 m per cell. Keep features at least 0.04 m thick on both animals so the
forms hold up at zoom 1.25 and 2.0. Use broad matte facets and soft satin
highlights. The colour names below describe the wildlife palette.

## Adult Glimmerstag

`assets/models/fauna/glimmerstag.glb` • 0.90 × 0.40 cells (about 1.30 × 0.58 m).
The shoulder reaches 1.00 m, just above the colonist's hip. The tallest bud
reaches 1.50 m. Leave an open gap between the two halves of the crown.

| Part | Tier | Colour | Size (m) | Views |
| --- | --- | --- | --- | --- |
| Slender rib cage and rounded haunches | primary | SAND_FAWN fading to PALE_LILAC at the rump | 0.94 long × 0.58 wide × 0.44 deep | all |
| Belly and throat bib | secondary | CREAM | 0.70 belly length, 0.14 bib width | front and side elevations, front three-quarter, game, scale |
| White speckles in broken rows along the back | accent | WHITE fading to PALE_LILAC | 0.04–0.08 across | side and back elevations, game, three-quarter, top, scale |
| Long tapered neck | primary | SAND_FAWN | 0.40 long × 0.20 wide | all |
| Wedge-shaped head with tapered muzzle | primary | SAND_FAWN, CREAM chin | 0.28 long × 0.17 wide | all |
| Eyes ×2 and nose | accent | DARK_UMBER | 0.05 eyes, 0.08 nose | front and side elevations, front three-quarter, game, scale |
| Leaf-shaped ears ×2, cupped outwards | secondary | SAND_FAWN, CREAM inside | 0.19 long × 0.09 wide | all |
| Four long legs with angled rear hocks | primary | SAND_FAWN shading to DARK_UMBER | 0.62 exposed length, 0.07 minimum width | game, elevations, three-quarter, scale |
| Faceted hooves ×4 | secondary | DARK_UMBER | 0.10 long × 0.08 wide × 0.08 high | game, elevations, three-quarter, scale |
| Short tufted tail | secondary | SAND_FAWN, CREAM tip | 0.13 long × 0.09 wide | side and back elevations, game, three-quarter, top, scale |
| Two branching frosted-glass antlers, three tips per side | primary | MILKY_MINT | 0.58 span, 0.25 rise, 0.04–0.07 tines | all |
| Rounded buds ×6, one on each tip | accent | CYAN_WHITE (`emit_antler`) | 0.06 diameter | all |

## Fawn

At 60% scale the body occupies about 0.54 × 0.24 cells (0.78 × 0.35 m).
The shoulder reaches 0.60 m. Keep the ears prominent and leave clear space
between the two brow nubs. The fawn has no branches.

| Part | Tier | Colour | Size (m) | Views |
| --- | --- | --- | --- | --- |
| Slender rib cage and rounded haunches | primary | SAND_FAWN fading to PALE_LILAC at the rump | 0.56 long × 0.35 wide × 0.26 deep | all |
| Belly and throat bib | secondary | CREAM | 0.42 belly length, 0.09 bib width | front and side elevations, front three-quarter, game, scale |
| Broken rows of back speckles | accent | WHITE fading to PALE_LILAC | 0.04–0.05 across | side and back elevations, game, three-quarter, top, scale |
| Tapered neck | primary | SAND_FAWN | 0.24 long × 0.12 wide | all |
| Wedge-shaped head with short muzzle | primary | SAND_FAWN, CREAM chin | 0.17 long × 0.11 wide | all |
| Eyes ×2 and nose | accent | DARK_UMBER | 0.04 eyes, 0.05 nose | front and side elevations, front three-quarter, game, scale |
| Cupped leaf-shaped ears ×2 | secondary | SAND_FAWN, CREAM inside | 0.12 long × 0.06 wide | all |
| Four slim legs with angled rear hocks | primary | SAND_FAWN shading to DARK_UMBER | 0.37 exposed length, 0.04 minimum width | game, elevations, three-quarter, scale |
| Faceted hooves ×4 | secondary | DARK_UMBER | 0.06 long × 0.05 wide × 0.05 high | game, elevations, three-quarter, scale |
| Short tufted tail | secondary | SAND_FAWN, CREAM tip | 0.08 long × 0.06 wide | side and back elevations, game, three-quarter, top, scale |
| Brow nubs ×2 | accent | CYAN_WHITE (`emit_antler`) | 0.05 diameter × 0.05 high | all |

## Glow and motion

Assign `emit_antler` only to the six adult buds and the two fawn nubs. Keep
the translucent shafts non-emissive. Scale emission with the day cycle so the
tips stay distinct even at peak brightness. Reserve drifting motes and trails
for motion. Keep hoof contacts planted through stance and blend the gait
changes without sliding or crossing legs.

| Clip | Motion and light |
| --- | --- |
| `idle_stand` | Loop quiet breathing with an occasional ear flick. Keep the head alert and the feet still. |
| `idle_graze` | Lower the muzzle to graze, dim the tips and lift the head smoothly back into the loop. |
| `walk` | Loop a four-beat walk with a small head bob and alternating weight shifts. |
| `flee` | Loop a bounding gallop. Brighten short trails from the tips as the hind legs push off. |
| `special_glow` | Pulse slowly and let motes drift up at dusk or when the animal notices a lantern or a stationary player. Ease back to the current daylight level. |

## Views

Use the part tables for measurements and [game.png](game.png) for the design.
The following prompts describe the target cameras. Each pair has the adult
on the left and the fawn on the right, in soft daylight on flat light grey.

| File | Orthographic view request | Attempts | Kept |
| --- | --- | --- | --- |
| [game.png](game.png) | Look down 48° at the pair from a front three-quarter angle. Turn both faces toward the viewer and keep the open crown clear of the ears. | 1 | 1 |
| [elevations.png](elevations.png) | Show four pairs at 0° in equal slots on one baseline. Order them front, right side facing right, back, left side facing left. | 3 | 2 |
| [three-quarter.png](three-quarter.png) | Look down 48° from the front right, then the back left. Give each pair half the frame. | 2 | 2 |
| [top.png](top.png) | Look straight down 90° with both spines parallel and both muzzles pointing to the bottom edge. | 3 | 3 |
| [scale.png](scale.png) | Use the 48° game camera. Line up the silo (2.52 m diameter × 3.00 m high), colonist (1.65 m), adult and fawn in that order. | 3 | 3 |

## Provenance

Generated in one session with OpenAI's built-in image generation tool, using
the owner-approved fallback during the Gemini quota cooldown. Every view used
[the colony reference](../../reference.png) for art direction. The first also
used [the observatory](../334/game.png) for studio light and finish. All later
views used the Glimmerstag game image for identity. The scale view also used
[the shipped colonist and silo reference](../335/scale.png).

The second elevation shortened the crown. The third shortened the visible neck
and pushed the left-facing muzzle into the adjacent slot, so the second stays.
The second three-quarter turn corrected the front pair's heading. The top
revisions reduced the fawn and softened the rows of speckles. The scale
revisions lowered the crown from above the helmet to just below its top.

## Known mockup differences

- The elevation crown still sits a little high relative to the shoulder.
  Keep the shoulder at 1.00 m and the highest bud at 1.50 m. The far legs
  and buds overlap their near counterparts in profile.
- The overhead fawn measures about 64% of the adult from nose to tail.
  Use 60% for the model. The overhead bodies also look narrower than the
  table widths, and the speckles form more regular diamonds than in the game view.
- The rear three-quarter pair appears slightly larger than the front pair.
  The elevated views approximate the 48° pitch. The scale image redraws the
  shipped references and casts longer shadows than the other sheets.
- The spacing of the speckles and the tint of the haunches vary by view.
  Keep the broken rows and soft lilac fade from the game view. Merge tiny
  marks below 0.04 m into adjacent facets.

## Accepted deviations (owner)
