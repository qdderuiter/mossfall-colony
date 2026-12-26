# Mirrorwader (#321)

`assets/models/fauna/mirrorwader.glb` is a calm lake heron. It fishes alone
or in pairs along the shore and in shallow water. When the player gets
close, it flies to another shore tile.

The body occupies 0.5 × 0.3 cells (0.735 m long × 0.441 m wide at 1.47 m
per cell). The crown reaches 1.20 m standing and 1.50 m with the neck
extended. The bill and trailing ribbons project beyond the body. Centre
the pivot beneath the body at Z = 0. Point the bill toward Blender `-Y`
(Godot `+Z`).

## Parts

Use broad matte facets with soft satin highlights. Keep separate forms
at least 0.04 m thick for zoom 1.25 and 2.0. The table gives modelling
targets for the two-footed standing pose in the wildlife palette.

| Part | Tier | Colour | Size (m) | Views |
| --- | --- | --- | --- | --- |
| Tapered torso with folded wings | primary | SLATE_BLUE | 0.735 long × 0.441 wide × 0.32 deep | all |
| Two folded wings ending in overlapping points | secondary | SLATE_BLUE to DEEP_SLATE | 0.56 long × 0.24 deep each | all |
| Long legs ×2 with backward hocks | primary | DEEP_SLATE | 0.50 exposed × 0.04 thick | game, elevations, three-quarter, scale |
| Splayed feet ×2 with three forward toes and one short rear toe each | secondary | DEEP_SLATE | 0.18 long × 0.14 wide each | game, elevations, three-quarter, scale |
| S-curved neck | primary | IVORY up to the cap | 0.68 along curve × 0.11 wide | game, elevations, three-quarter, scale |
| Chest bib continuing into throat and belly | secondary | IVORY | 0.23 wide × 0.30 high | game, front and side elevations, front three-quarter, top, scale |
| Narrow head | primary | SLATE_BLUE crown, IVORY cheeks | 0.19 long × 0.14 wide × 0.14 high | all |
| Single swept crest with an upturned tip | secondary | DEEP_SLATE | 0.16 long × 0.07 wide | game, front and side elevations, three-quarter, top, scale |
| Eyes ×2 | accent | AMBER | 0.04 diameter | game, front and side elevations, front three-quarter, top, scale |
| Slightly too-long spear bill | primary | DEEP_SLATE with TEAL sheen | 0.32 long × 0.06 at base | all except back elevation |
| Five translucent ribbons fanning from back over tail | primary | PALE_TEAL | 0.78 centre, 0.68 inner pair, 0.58 outer pair, 0.10 wide each | all |
| White ribbon edges | accent | WHITE with dim TEAL (`emit_ribbon`) | 0.04 bevel along each rim | all |

## Glow and motion

Only the white ribbon edges use `emit_ribbon`. Let the day cycle lift the
dim teal reflection on the water at dusk. Keep the bill and ribbon faces
non-emissive. Avoid halos and neon. Let the ribbons float and ripple like
still water. Plant the toes during stance and keep the legs and feathers
clear of one another through transitions.

| Clip | Motion |
| --- | --- |
| `idle_stand` | Balance on one leg while the ribbons sway slowly. |
| `idle_fish` | Strike at the water and lift the bill with a few droplets. |
| `walk` | Wade with slow high steps. |
| `flee` | Take off with ribbons streaming behind and transition to low flight. |
| `fly` | Loop low over the water for the short flight to another shore tile. |
| `special_preen` | Fan the ribbons into a wide mirror-like display. |

## Views

| File | Orthographic camera target and layout | Attempts | Kept |
| --- | --- | --- | --- |
| [game.png](game.png) | 48° down from the front left with the bill toward the lower left. | 2 | 2 |
| [elevations.png](elevations.png) | 0° level, four equal slots on one baseline. Front, right facing right, back, left facing left. | 3 | 3 |
| [three-quarter.png](three-quarter.png) | 48° down from front right and back left, 180° apart in equal slots on one baseline. | 3 | 3 |
| [top.png](top.png) | 90° down with the bill at the bottom and fan at the top. | 1 | 1 |
| [scale.png](scale.png) | 48° down. Colonist (1.65 m), silo (2.52 m diameter × 3.00 m high) and standing Mirrorwader (1.20 m), left to right. | 2 | 2 |

## Provenance

OpenAI’s built-in image generation tool produced the views in one session.
Each prompt used [the Glimmerstag](../316/game.png) for wildlife facets and
glow and [the colony](../../reference.png) for daylight and finish. The brief
called for flat light grey with only soft contact shadows. Each later sheet
used [game.png](game.png) for identity. The lineup also used
[the shipped colonist and silo](../335/scale.png).

The second game view raised the camera to reveal the back. The rear
elevations showed seven, three and seven ribbons respectively. The third
sheet keeps the body scale consistent and the profiles closest to their
slots. The second three-quarter sheet restored the fifth rear ribbon and
the third corrected the toes. The first overhead view shows all five tips.
The second lineup narrowed the torso and brought the feet closer to the
colonist’s baseline.

## Known mockup differences

- Follow the part table and game view for the five ribbons. The front
  elevation shows six side tips and the back shows seven tips in total.
  Use the overhead view for the order and spacing. The outer pair looks
  shorter there than in the game view.
- The far leg overlaps the near leg in profile. The profiles add a small
  point under the crest. Keep one swept crest. The left-facing bill extends
  slightly across the last slot boundary.
- The rear three-quarter feet sit higher in the frame and one toe overlaps
  the leg. Use the game view for toe length and the standing pose.
- The elevated pitches and lineup scale are approximate. The lineup redraws
  the colonist and silo and simplifies the wing layers. Use the dimensions
  above for the body and crown even when a ribbon projects above the head.

## Accepted deviations (owner)
