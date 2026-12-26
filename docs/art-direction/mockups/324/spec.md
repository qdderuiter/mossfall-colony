# Road Tile Set (#324)

Five modular 1×1 cell road tiles (`1.47 × 1.47 m` each, max curb height `0.07 m`, flat underside at `Z = 0.00 m`; `1 cell = 1.47 m`). Front faces `-Y` in Blender (`+Z` in Godot, bottom of `top.png`, toward camera in `game.png`). Viewer's left in `game.png` is `-X` (West); viewer's right is `+X` (East); back is `+Y` (North).

All five tiles share one identical open-edge cross-section at every open cell boundary (`X = ±0.735 m` or `Y = ±0.735 m`) so adjacent tiles snap seamlessly at `1.47 m` spacing with zero gaps, height steps, or coplanar z-fighting:

- **Cell span:** `1.47 m` (`-0.735 m` to `+0.735 m`).
- **Deck surface (`IVORY`):** `0.84 m` wide (`±0.42 m` from arm centreline), top surface at `Z = 0.045 m`, seated over a `CHARCOAL`/`BRUSHED` recessed seam bed (`Z = 0.00–0.030 m`). Chunky bevelled tread plates separated by `0.04 m` wide × `0.015 m` deep `BRUSHED` expansion grooves (`0.02 m` half-groove at every open edge so mated tiles form a uniform `0.04 m` seam).
- **Curb borders (`CHARCOAL`):** `0.11 m` wide on each side (`±0.42 m` to `±0.53 m`; `1.06 m` outer curb-to-curb width, matching `Roads.HALF_WIDTH = 0.36` cells), height `0.07 m` (`0.025 m` proud of the deck) with `0.02 m` top chamfers.
- **Reflector strips (`ORANGE`):** Chunky safety marker blocks (`0.05 m` wide, `0.24 m` long on straight runs / `0.14 m` on corner returns) recessed into the top bevel of the `CHARCOAL` curb at `Z = 0.070–0.072 m`.
- **Shoulder bevel skirts (`DIRT`, matte warm packed soil `#8B6B4F` slope to `#6F523B` outer base):** `0.11 m` wide sloping bevel outside every curb (`±0.53 m` to `±0.64 m`; `1.28 m` total cross-section width), tapering cleanly from `Z = 0.045 m` against the outer curb face down to `Z = 0.00 m` at `±0.64 m` so the road grounds into the meadow's packed-dirt trails. Flush end profile at open cell boundaries (`±0.735 m`).

## Modular tile variants (left to right in `game.png`, `elevations.png`, `top.png`)

| Tile | Open arms | Closed edges & unique geometry |
| --- | --- | --- |
| `road_straight` | Front (`-Y`), Back (`+Y`) | Straight curbs + dirt shoulder skirts along `-X` and `+X`; 2 chunky rectangular `IVORY` tread plates separated by a transverse `BRUSHED` expansion seam (`Y = 0`) and a recessed longitudinal centre guide groove. |
| `road_corner` | Front (`-Y`), East / viewer's right (`+X`) | 45° chamfered outer elbow curb + dirt skirt wrapping `-X` to `+Y`; tight chamfered inner corner curb return + small dirt wedge at `-Y/+X`; bevelled elbow tread plate bridging the two open arms. |
| `road_tee` | Front (`-Y`), West / viewer's left (`-X`), East / viewer's right (`+X`) | Continuous straight curb + dirt skirt along the Back (`+Y`) edge with centred `ORANGE` reflector bar; two tight chamfered inner corner curb returns at `-Y/-X` and `-Y/+X`; bevelled T-junction centre pad. |
| `road_cross` | All 4 sides (`-Y`, `+Y`, `-X`, `+X`) | Four identical tight chamfered corner curb blocks + corner `ORANGE` reflectors + outer corner dirt wedges; central octagonal/chamfered `IVORY` crossing pad framed by a recessed `BRUSHED` perimeter groove. |
| `road_end` | Front (`-Y`) only | Continuous chamfered U-shaped turnaround curb + dirt skirt wrapping `-X`, `+Y`, and `+X`, with an `ORANGE` end-stop reflector bar centred on the `+Y` back curb and a rounded/chamfered `IVORY` turnaround pad. |

## Shared part & material table

| Part | Tier | Colour | Size (m) | Views |
| --- | --- | --- | --- | --- |
| sub-base & recessed expansion groove bed (`road_subbase`) | secondary | CHARCOAL | 0.84 wide × 0.030 high (under deck) | all |
| modular road tread plates (`road_deck`) | primary | IVORY | 0.84 wide × 0.045 high (top at Z 0.045; 0.02 bevel) | all |
| expansion seams, centre guide groove & junction pad trim (`road_seams`) | secondary | BRUSHED | 0.04–0.06 wide × 0.015 deep grooves (Z 0.030–0.042) | game, three-quarter, top, scale |
| bevelled curb rails & corner curb blocks (`road_curb`) | secondary | CHARCOAL | 0.11 wide × 0.070 high (outer span 1.06; 0.02 top bevel) | all |
| recessed curb safety reflector strips (`road_reflectors`) | accent | ORANGE | 0.05 wide × 0.24 long (straight/end) or 0.14 long (corners), top at Z 0.072 | all |
| packed-dirt shoulder bevel skirts (`road_shoulder`) | secondary | DIRT (`#8B6B4F` / `#6F523B`, matte rough ~0.88) | 0.11 wide × 0.045→0.00 slope (outer span 1.28) | all |

## Views

The prompts requested orthographic views on flat light grey with soft contact shadows and no labels.
Each separate lineup runs from straight through corner, tee and cross to end.

| View | Requested framing | Selected attempt |
| --- | --- | --- |
| [Game](game.png) | One row, front toward the viewer, 48° down | 3 of 3 |
| [Elevations](elevations.png) | Four equal slots at 0° on one baseline, front, right, back and left | 2 of 3 |
| [Three-quarter](three-quarter.png) | Two equal slots at 48° down, front-right and back-left | 3 of 3 |
| [Top](top.png) | 90° down, front at the bottom, openings aligned | 2 of 3 |
| [Scale](scale.png) | Game camera, 1.65 m colonist and 2.52 m wide silo on the left. On the right the cross joins the end to the north, tee to the east, straight to the south and corner to the west. | 3 of 3 |

## Provenance

Gemini Nano Banana returned HTTP 429 (`RESOURCE_EXHAUSTED`) before producing the first view on
`2026-12-25T22:44:41Z`. The owner requested the OpenAI fallback used for [#337](../337/spec.md).
Built-in OpenAI image generation produced all five draft views, with three renders per view.
The game view used [the colony reference](../../reference.png) and [#334](../334/game.png) for style.
Each subsequent view used the colony reference and the selected game view. The scale view also used
[#335](../335/scale.png) for the silo and colonist. Owner review is pending.

## Known mockup differences

Use the dimensions and open arms above when building the models. The images show the intended materials and layout.

- In the game and top views the cross has narrower arms and the end has a wider mouth than the straight. The game camera looks steeper than 48°. The images cannot verify a flush fit or the half-groove at each joint.
- The elevations exaggerate curb height and show the orange inserts on the side faces. The straight shows one bar per side in profile and two from above. Recess both bars into the top bevel.
- The three-quarter views vary the tee orientation and the corner seams and reflectors. The rear tee has an extra orange block. Follow the open arms in the variant table.
- The scale view spans about 1.75 silo diameters across the junction. The curb returns step slightly where the cross meets its neighbours. The generated colonist and silo are visual references, so exact height and pitch remain unverified.

## Accepted deviations (owner)

None yet.
