# Crystalback (#320)

`assets/models/fauna/crystalback.glb` is a gentle grazer of the golden haze
highlands. Herds of three to five take their time crossing paths. They startle
slowly and never attack.

The footprint is 1.6 × 0.8 cells at 1.47 m per cell. Use 2.40 m from nose
to rump, 1.18 m across the shoulders and 1.50 m from ground to the shaggy
hump. The tallest crystal reaches 1.80 m. Centre the pivot on the ground
under the footprint, with soles at Z = 0 and muzzle toward Blender `-Y`
(Godot `+Z`).

## Parts

The shoulder carries most of the weight. Let long, overlapping locks soften
its outline against the hard crystal faces. Use broad matte facets, soft satin
highlights and the wildlife colours below. Keep separate forms at least
0.04 m thick for zoom 1.25 and 2.0.

| Part | Tier | Colour | Size (m) | Views |
| --- | --- | --- | --- | --- |
| Barrel chest, high shoulder hump and lower rounded rump | primary | HONEY_GOLD | 1.82 long × 1.18 wide, 1.50 hump and 1.20 rump heights | all |
| Long mane over shoulders, cheeks and brisket | primary | HONEY_GOLD with WHEAT tips | 0.85 along neck and shoulders, 0.55–0.80 hanging length | all |
| Broad low head with sweeping forelock | primary | HONEY_GOLD, WHEAT forelock | 0.58 long × 0.65 wide × 0.58 high | game, front and side elevations, front three-quarter, top, scale |
| Cupped ears ×2 | secondary | HONEY_GOLD, CREAM lining, CHESTNUT rim | 0.18 long × 0.10 wide each | game, front and side elevations, front three-quarter, top, scale |
| Soft eyes ×2 and blunt nose pad | accent | DARK_UMBER eyes, CHESTNUT pad | 0.06 eyes, 0.32 wide × 0.17 high pad | game, front and side elevations, front three-quarter, scale |
| Stout legs ×4 | primary | DEEP_BROWN | 0.50 exposed × 0.19 wide | elevations, three-quarter, game, scale |
| Broad cloven hooves ×4 | secondary | DARK_UMBER | 0.24 long × 0.21 wide × 0.13 high | elevations, three-quarter, game, scale |
| Short hanging tail with one tuft | secondary | DEEP_BROWN | 0.38 drop, 0.13 wide tuft | game, side and back elevations, three-quarter, top, scale |
| Three crystal clusters along the spine, each with a central hexagonal point and two shorter outward points | primary | AMBER and PALE_GOLD (`emit_crystal`) | 1.05 between first and last centres, 0.30, 0.21 and 0.13 rise from front to rear | all, clusters overlap end-on |

## Glow and motion

Only the crystals use `emit_crystal`. Keep amber faces distinct around a
pale-gold core in daylight. Brighten the core as the day gets dark without
halos or neon. Keep the roots seated as the mane sways. Plant the hooves
during stance and blend the gait loops without sliding or crossing legs.

| Clip | Motion |
| --- | --- |
| `idle_stand` | Chew slowly as the long mane sways like drifting haze. |
| `idle_graze` | Lower the muzzle to crop grass, then ease back up. |
| `walk` | Roll the weight heavily from shoulder to shoulder. |
| `flee` | Break into a short lumbering run. Small flashes pass between crystals like chimes. |
| `special_shimmer` | At sunrise and sunset, refract a slow sweep of light along the spine. |

## Views

| File | Orthographic camera target and layout | Attempts | Kept |
| --- | --- | --- | --- |
| [game.png](game.png) | 48° down with the muzzle toward the viewer at lower left and the rump at upper right. | 1 | 1 |
| [elevations.png](elevations.png) | Level at 0° in four equal slots on one baseline. Front, right facing right, back, left facing left. | 3 | 3 |
| [three-quarter.png](three-quarter.png) | 48° down from front right and back left, 180° apart in equal slots on one baseline. | 1 | 1 |
| [top.png](top.png) | 90° down with the muzzle at the bottom and the ridge along the centreline. | 1 | 1 |
| [scale.png](scale.png) | 48° down. Left to right, colonist (1.65 m), silo (2.52 m diameter × 3.00 m high) and Crystalback (2.40 m long, 1.50 m hump). | 3 | 3 |

## Provenance

OpenAI’s built-in image generation tool produced the set in one session.
Each prompt used [the Glimmerstag](../316/game.png)
for wildlife facets and glow and [the colony](../../reference.png) for daylight
and finish. The brief specified flat light grey with soft contact shadows.
Later views used the game view for identity and [the shipped colonist and silo](../335/scale.png)
for the lineup. The part table takes precedence over the game view, then the
other sheets.

The first elevation placed both profiles across slot boundaries. The second
zoomed out and the third moved the left-facing muzzle clear of the cut.
The first two lineups made the grazer wider than the silo base. The third
brought its span just inside the base diameter.

## Known mockup differences

- The elevations look shorter from nose to rump than the plan. The far
  legs overlap in profile and the smaller clusters hide behind the largest
  end-on. Keep four hoof contacts and nine crystal points.
- The overhead tail fans out behind the rump. Let it hang close to the
  body as in the rear elevation. The forelock changes sweep between views.
  Follow the game view for its parting and the cheek locks.
- The elevated angles and slot centres are approximate. The rear three-quarter
  hooves sit slightly higher on the sheet than the front set. The lineup
  redraws the shipped references and puts the hump near the helmet crown.
  Use 1.50 m for the hump and reserve the extra 0.30 m for the tallest point.

## Accepted deviations (owner)
