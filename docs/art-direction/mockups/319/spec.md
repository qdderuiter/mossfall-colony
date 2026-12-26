# Cinderfox (#319)

`assets/models/fauna/cinderfox.glb` is a lean, curious fox of the red dust
plains and desert edges. It follows travellers alone or in pairs at dusk.
The body occupies 0.6 × 0.3 cells at 1.47 m per cell. Use 0.90 m from nose
to rump, 0.44 m across the footprint and 0.45 m at the shoulder. Both tails
extend another 0.50 m behind the rump for a total length of 1.40 m.
Centre the pivot under the body with paws at Z = 0 and nose toward Blender
`-Y` (Godot `+Z`).

## Parts

Use broad matte facets and soft satin highlights. Keep each separate form
at least 0.04 m thick so the silhouette reads at zoom 1.25 and 2.0.
The part sizes below guide the standing pose. Colours use the wildlife palette.

| Part | Tier | Colour | Size (m) | Views |
| --- | --- | --- | --- | --- |
| Deep ribs, tucked waist and narrow haunches | primary | BRICK_RED spine fading to SAND flanks | 0.58 long × 0.24 wide × 0.22 deep | all except front elevation |
| Wedge head and pointed muzzle | primary | BRICK_RED crown, SAND cheeks, CREAM jaw | 0.24 long × 0.20 wide | all except back elevation |
| Wide cupped fennec ears ×2 | primary | BRICK_RED backs, CREAM lining | 0.20 tall × 0.12 wide each, 0.44 span | all |
| Eyes ×2 and nose | accent | DARK_UMBER | 0.04 eyes, 0.05 nose | game, front and side elevations, front three-quarter, top, scale |
| Bib from chin to forelegs | secondary | CREAM | 0.15 wide × 0.22 high | game, front and side elevations, front three-quarter, scale |
| Slim legs ×4 with angled rear hocks | primary | SAND fading to PALE_ASH | 0.23 exposed × 0.06 wide | game, elevations, three-quarter, scale |
| Socks and planted paws ×4 | secondary | ASH_GREY | 0.12 sock height, 0.09 long × 0.06 wide paws | game, elevations, three-quarter, scale |
| Two separate tapered brushes spreading from the rump | primary | BRICK_RED to SAND | 0.50 rear reach including tips, 0.13 thick each | all |
| Ember tips ×2, one per brush | accent | ORANGE to GOLD (`emit_ember`) | final 0.11 of each brush | all |

## Glow and motion

Only the two tips use `emit_ember`. Keep the orange-to-gold facets visible
in daylight and lift their warmth at dusk. Avoid halos, neon, flames and
falling sparks. Keep paws planted during stance and blend gaits without
crossing the legs or letting the two tails intersect.

| Clip | Motion |
| --- | --- |
| `idle_sit` | Curl one tail around each side of the paws. |
| `idle_sniff` | Lift the nose to sample the air and ease back to rest. |
| `walk` | Trot on alternating diagonal pairs. |
| `flee` | Run low and fast with light trails streaming from both tips. |
| `special_pounce` | Leap after small prey and kick up a small dust puff on landing. |

## Views

| File | Orthographic camera target and layout | Attempts | Kept |
| --- | --- | --- | --- |
| [game.png](game.png) | 48° down from the front left with the face toward the viewer and both tips visible. | 1 | 1 |
| [elevations.png](elevations.png) | Level at 0° in four equal slots on one baseline. Front, right facing right, back, left facing left. | 3 | 3 |
| [three-quarter.png](three-quarter.png) | 48° down from front right and back left, 180° apart in equal slots on one baseline. | 1 | 1 |
| [top.png](top.png) | 90° down, nose at the bottom and splayed tails at the top. | 3 | 3 |
| [scale.png](scale.png) | 48° down. From left to right, colonist (1.65 m), silo (2.52 m diameter × 3.00 m high) and Cinderfox (0.45 m shoulder, 1.40 m including tails). | 3 | 1 |

## Provenance

OpenAI’s built-in image generation tool produced the five views in one
session. Each prompt used [the Glimmerstag](../316/game.png) for wildlife
facets and glow and [the colony](../../reference.png) for daylight and finish.
The brief specified flat light grey with only a soft contact shadow. Each
later view used [game.png](game.png) for identity. The lineup also used
[the shipped colonist and silo](../335/scale.png).

The second elevation lowered the tails to clear the ears. The third kept
each silhouette inside its quarter. The second plan shortened the tails too
much. The third kept the original rump position and brought the tips closer.
The side-on lineups made the fox too large and then too small. The first
lineup comes closest to the intended length.

## Known mockup differences

- The elevations spread the tails farther sideways than the plan and hide
  the far legs in profile. Use the plan for the fork and the game view for
  the ash socks and four separate paw contacts.
- The game and three-quarter views exaggerate brush length and the gold
  area. Keep the 0.50 m reach and limit emission to the last 0.11 m.
- The elevated camera angles are approximate. The lineup redraws the
  colonist and silo. The fox spans about 57% of the silo base against a
  target of 56%, and its shoulders look slightly high. Use the dimensions
  above for the model.

## Accepted deviations (owner)
