# Power cable junction (#609)

Junction footprint 1 x 1 cells (1.47 x 1.47 m); post height 1.0 m. Front: the orange band faces every side. A route is assembled from this junction and cable runs, not a single rigid building. One cell is 1.47 m.

## Economy

Handcraft one wood into four cable segments, immediately, with no machine or smelter wait. Each segment covers one cell of a player-drawn ground route; endpoints and junction posts are included in that cost. Wood is abundant across the generated world and drops one per 1.5 s chop, three per tree. Counts for world seeds 1–5 respectively: rock deposits 408, 364, 448, 382, 331; biomass plants 419, 622, 402, 452, 516; all wood trees (jungle, golden, palm) 748, 1088, 766, 787, 920. These are whole-map counts, not a guarantee of nearby trees. Rocks provide four regolith each and two rocks are guaranteed within 10 cells of spawn; wood trees are more numerous in these samples, but are not guaranteed there. The proposed wood cable prioritizes total abundance, with this early access tradeoff explicit.

A six-cell ground connection costs two wood (eight segments crafted, two left over), or 3 s of chopping; one pole costs one iron plate plus two copper wire, equivalent to one iron ore and one copper ore and two 3 s smelter recipes. A pole links other poles within six cells and reaches buildings within three; cable segments are a different per-cell purchase, so these costs are not a like-for-like coverage comparison. Automatic wires visualize existing pole links and do not consume cable items.

## Placement and network

Select cable and drag from a building, pole, pod, or existing cable to another; alternatively click start then end. Snap the ghost to a contiguous grid route, preview segment cost and remaining inventory, and show a readable reason for an invalid endpoint, blocked route or insufficient cable. Commit only a valid complete route. Existing pole links within six cells automatically display overhead wires. A ground cable may branch at a junction post, visibly connecting its endpoints to the shared network. Solar and wind placement still must satisfy #608's network-reach rule at placement; the cable provides a connection path from an existing network, rather than permitting an isolated producer. Details of the shared placement helper are implementation work after approval.

## Visual direction and runtime

Use a clean faceted low-poly look matching reference.png. A single ivory junction post has a broad charcoal foot and collar, orange safety band and small cyan indicator. Ground runs are charcoal insulated cable, held by chunky brushed-grey couplers; pole-to-pole links use a gently sagging catenary-like wire with at least 0.04 m thickness. Powered indicators glow cyan and pulse slowly; unpowered indicators are dark cyan without pulsing. Use a shared shader time uniform for pulse, batch repeated post/coupler meshes with MultiMesh and build or update procedural cable meshes only when topology changes; no per-wire per-frame allocation. Keep all routes legible at game zoom.

| Part | Tier | Colour | Size (m) | Views |
| --- | --- | --- | --- | --- |
| junction body x1 | primary | IVORY | 0.30 x 0.30 x 0.75 | all |
| foot x1 | secondary | CHARCOAL | 0.48 x 0.48 x 0.12 | game, elevations, three-quarter, scale |
| top collar x1 | secondary | CHARCOAL | 0.40 x 0.40 x 0.12 | all |
| safety band x1 | accent | ORANGE | 0.32 x 0.32 x 0.10 | game, elevations, three-quarter, scale |
| status lens x1 | accent | CYAN | 0.18 diameter x 0.08 | all |
| cable ports x2, opposite sides | secondary | BRUSHED | 0.12 diameter x 0.12 | all |

## Image provenance

All five views were generated in one OpenAI image-generation conversation. `game.png` used the house reference; `elevations.png`, `three-quarter.png`, `top.png`, and `scale.png` each used both the house reference and `game.png`. `context.png` was generated in the same conversation with both references to illustrate the cable states and routes. The scale colonist and silo are generated interpretations of the reference, not renders of the shipped assets.

## Known mockup differences

The game and three-quarter views show all six parts with the intended colours; the lens has a dark raised bezel and the ports are larger than the table dimensions. Elevations show the same parts and colours, but the views are slightly elevated instead of level. Top shows the same arrangement but is slightly tilted, revealing the front band rather than a strict overhead projection. Scale retains the junction parts and colours; the generated colonist and silo are approximate and their true proportions are not verified. All views have a plain light-grey background and no visible text. The separate context view shows sagging pole wires, a cable route and both indicator states; it uses simplified poles and oversized, elevated ground cables. The two differently lit junctions appear on the same continuous route even though they represent alternative states. It does not illustrate a multi-way branch. These differences need owner review before modeling.

## Accepted deviations (owner)

None.


