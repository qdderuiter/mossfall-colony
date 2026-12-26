# Lanternmoth swarm (#322)

`assets/models/fauna/lanternmoth.glb` represents one hand-sized moth. Instance
it 5 to 12 times in a loose swarm, flying 0.5 to 2 m above ground. These
ambient insects appear everywhere at dusk and night, especially in the jungle
and near lamps. Glowing plants attract them too. By day they rest on foliage.

The open wings span 0.15 cells (0.22 m at 1.47 m per cell). Point the head
toward Blender `-Y` (Godot `+Z`). Centre the flight pivot between the wing
roots so the moth can bank around a light. Keep each moth under 300 triangles
and disable shadow casting. The soft shadow in the studio views shows lift.

## Parts

Use broad matte facets with soft satin highlights. At zoom 1.25 and 2.0
the silhouette and two circles carry the design. Keep the smaller features
simple. Give each wing a single rounded outline with a shallow trailing lobe.
Colour the veins and lanterns directly on the wing surface.

| Part | Tier | Colour | Size (m) | Views |
| --- | --- | --- | --- | --- |
| Open wings ×2 in a shallow V | primary | DUSTY_CREAM | 0.094 from root to tip × 0.085 chord each | all |
| Three thin veins fanning from each root | secondary | LAKE_TEAL | 0.002 wide | game, three-quarter, top |
| Lantern circles ×2, one in the outer half of each wing | accent | WARM_AMBER, PALE_GOLD or SOFT_LILAC (`emit_lantern`) | 0.023 diameter, centres 0.075 either side of the spine | game, three-quarter, top, scale |
| Rounded thorax and tapered, banded abdomen | primary | CREAM thorax, HONEY_TAN and LIGHT_HONEY bands | 0.065 long × 0.024 wide | game, elevations, three-quarter, top |
| Small rounded head | secondary | HONEY_TAN | 0.020 across | game, front and side elevations, front three-quarter, top |
| Eyes ×2 | accent | DARK_UMBER | 0.006 across | game, front and side elevations, front three-quarter |
| Feathery antennae ×2, splayed forward | secondary | LAKE_TEAL | 0.030 long × 0.008 wide | game, front and side elevations, three-quarter, top |
| Six short legs tucked under the thorax | secondary | DARK_UMBER | 0.014 long | front and side elevations |

## Glow and motion

Only the two circles use `emit_lantern`. Both share one colour per moth.
Keep the coloured edges visible in daylight and brighten gently at dusk
without halos, neon or white clipping. Offset wing beats between instances.

| Clip | Motion |
| --- | --- |
| `fly` | Loop a gentle flap at two playback speeds. |
| `hover_around_light` | Circle a light in a loose loop, rising and dipping slightly. |
| `rest` | Fold the wings over the back and dim the glow on foliage. |
| `special_burst` | When startled, scatter upward like sparks before returning to flight. |

## Views

| File | Orthographic camera target and layout | Attempts | Kept |
| --- | --- | --- | --- |
| [game.png](game.png) | 48° down, one amber moth facing the viewer with open wings. | 1 | 1 |
| [elevations.png](elevations.png) | Level at 0° in four equal slots on one baseline. Front, right facing right, back, left facing left. | 2 | 2 |
| [three-quarter.png](three-quarter.png) | 48° down from front right and back left, 180° apart in equal slots. | 1 | 1 |
| [top.png](top.png) | 90° down, head and antennae toward the bottom edge. | 1 | 1 |
| [scale.png](scale.png) | 48° down. Colonist (1.65 m), silo (2.52 m diameter × 3.00 m high), then three moths at shoulder height, one per colour. | 3 | 3 |

## Provenance

Generated in one session with OpenAI’s built-in image generation tool with [the Glimmerstag](../316/game.png)
for wildlife facets and glow and [the colony](../../reference.png) for daylight
and finish. Keep the background flat light grey. Later prompts used the game view for identity
and [the shipped colonist and silo](../335/scale.png) for scale. Follow the
part table first, then the game view, then the remaining sheets.

The first elevations showed upright wings in profile. The second lowered
them and kept each view inside its slot. The first lineup gave the moths
contact shadows. The second lifted them above the helmet. The third placed
them between visor and chest height without shadows.

## Known mockup differences

- The lineup redraws the shipped models. Each moth spans about a tenth of
  the silo base (roughly 0.25 m). Use 0.22 m for the model. Amber and pale
  gold look similar at this size. The trio shows the three colour variants
  together. Use 5 to 12 instances in play.
- The elevated camera angles are approximate. The side elevations stretch
  the abdomen and hide the far antenna and legs. Use the overhead outline
  for length and keep three legs on each side.
- The antenna barbs and abdominal bands vary slightly between views.
  Keep the game view's feather shape and two pale bands. Simplify the
  notches and use surface colour for fine details to stay under budget.

## Accepted deviations (owner)
