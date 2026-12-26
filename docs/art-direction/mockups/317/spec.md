# Petalhare (#317)

`assets/models/fauna/petalhare.glb` lives in meadows, flower patches and jungle
clearings. Keep the hare low on its haunches, with both forepaws planted and
its head raised. From above, leave a gap between the two fans so each ear
reads as a separate bloom.

The footprint is about 0.35 × 0.20 cells (0.50 m long × 0.29 m wide at
1.47 m per cell). The ear roots sit at 0.30 m. The ears add 0.25 m for a
total height of 0.55 m. Centre the pivot under the body at Z = 0. Point the
nose toward Blender `-Y` (Godot `+Z`).

## Parts

Use broad matte facets with soft satin highlights. The colour names below
describe the wildlife palette. Keep separate forms at least 0.04 m thick.
Use colour on the existing faces for finer details.

| Part | Tier | Colour | Size (m) | Views |
| --- | --- | --- | --- | --- |
| Compact torso with rounded haunches | primary | CREAM_GREY | 0.35 long × 0.29 wide × 0.24 high | all |
| Head with short tapered muzzle | primary | CREAM_GREY with CREAM chin | 0.17 long × 0.16 wide × 0.15 high | all except back elevation |
| Chest bib | secondary | CREAM | 0.10 wide × 0.13 high | front and side elevations, front three-quarter, game, scale |
| Folded hind legs and long planted paws ×2 | secondary | CREAM_GREY with CREAM toes | 0.15 long × 0.06 wide per paw | elevations, three-quarter, game, scale |
| Short forelegs and close-set forepaws ×2 | secondary | CREAM_GREY with CREAM toes | 0.12 high, paws 0.07 long × 0.04 wide | front and side elevations, front three-quarter, game, scale |
| Faceted eyes ×2 | accent | DARK_UMBER | 0.04 across | front and side elevations, front three-quarter, game, scale |
| Small triangular nose | accent | SOFT_PINK | 0.04 muzzle patch | front and side elevations, front three-quarter, game, scale |
| Cupped ears ×2, four petal lobes per ear | primary | ROSE_PINK inside fading to WARM_YELLOW tips | 0.25 rise, 0.04–0.06 wide per lobe | all |
| Veins on inner petal faces | accent | WARM_AMBER (`emit_petal`) | about 0.15 long | front elevation, front three-quarter, game, top, scale |
| Round dandelion tail with clustered seed tufts | secondary | SEED_WHITE | 0.10 diameter | side and back elevations, three-quarter, game, top, scale |

## Glow and motion

Assign `emit_petal` only to the veins. Keep the rose and yellow visible in
daylight. At dusk let the veins glow faintly without a halo. Each ear folds
at a shared root and opens into four overlapping lobes. Keep the paws fixed
during ground contact.

| Clip | Motion |
| --- | --- |
| `idle_sit` | Loop a slow breath with a small nose twitch over planted paws. |
| `idle_ears` | Turn one ear toward a sound, fold its lobes slightly and reopen them. Follow with the other ear. |
| `walk` | Reach forward with the forepaws, draw the hind feet under the hips and repeat in short hops. |
| `flee` | Tuck the ears back, extend the hind legs into a long bound and land forepaws first. |
| `special_bloom` | Open both fans fully, lift the amber glow gently, then settle back to the resting spread and current daylight level. |

## Views

| File | Orthographic camera target and layout | Attempts this pass |
| --- | --- | --- |
| [game.png](game.png) | Approved hero and design anchor | 0, unchanged |
| [elevations.png](elevations.png) | Level (0°), four equal slots on one baseline. Front, right facing right, back, left facing left. | 1 |
| [three-quarter.png](three-quarter.png) | 48° down, front-right and back-left 180° apart in two equal slots. | 1 |
| [top.png](top.png) | 90° down, nose at the bottom, spine visible between the fans. | 1 |
| [scale.png](scale.png) | 48° down. From left to right, colonist (1.65 m), silo (2.52 m diameter × 3.00 m high) and Petalhare (0.55 m to ear tips). | 3, kept attempt 3 |

## Provenance

OpenAI built-in image generation (`image_gen`, model version undisclosed)
produced the four companion views. The approved hero predates this pass.
Each prompt used [the hero](game.png) for anatomy and colour,
[#316](../316/game.png) for the wildlife palette and broad facets, and
[the colony reference](../../reference.png) for the house style. Each
requested the same seated hare on flat light grey with soft contact shadows.

The lineup also used [#335](../335/scale.png) for the shipped colonist
and silo. Both revisions asked to shrink only the hare with its paws fixed.
The third attempt came closest to knee height.

## Known mockup differences

- The hero shows the flank and tail at an angle. Use the front elevation
  for the head-on alignment. In profile the far fan hides behind the near
  one. The back elevation places the tail lower than the profiles do.
- The rear three-quarter view shows less of the back from above than the
  front view suggests. The angles are visual estimates. Use the camera
  targets above when rendering the model.
- The overhead view spreads the petals wide and shows more of their inner
  faces than upright ears would expose. Keep the 0.25 m rise and the gap.
- In the lineup the ear tips still sit slightly above the knee pads. The
  fine veins are hard to see at that size. The colonist and silo are
  redrawings. Use the stated dimensions for scale.

## Accepted deviations (owner)
