# POIs: Wrecked Pod & Old Survey Station (#332)

Approved by the owner on 2026-12-26. Both POIs stay strictly within the 3×3 cell (`4.41 × 4.41 m`) clearance enforced by `Poi._is_clear_around()` in `scripts/world/poi.gd` (`1 cell = 1.47 m`).

## File mapping

| Asset | GLB | Views |
| --- | --- | --- |
| Wrecked pod | `poi_wreck.glb` | `game.png`, `elevations.png`, `three-quarter.png`, `top.png`, `scale.png` |
| Old survey station | `poi_survey_station.glb` | `survey_game.png`, `survey_elevations.png`, `survey_three-quarter.png`, `survey_top.png`, `survey_scale.png` |

---

## Wrecked pod (`poi_wreck.glb`)

Footprint 2.6×2.2 cells (3.82 × 3.23 m), height 1.68 m (`1 cell = 1.47 m`, within the 3×3 cell / 4.41 × 4.41 m POI clearance). Front (`-Y` in Blender / `+Z` in Godot): the broken-open forward face of an older colony descent pod pitched ~42° toward front-left and half sunk in a sculpted brown soil impact mound, showing its wide-open orange hatch door on the left, empty pilot seat inside, torn-open upper-right 3×3 structural rib cage, two brushed-steel retro thruster bells on the lower-right, a detached curved ribbed hull panel in front-left, and a small brushed-steel plate in front-right. Unlit, abandoned for years, no bodies.

Same descent-capsule family as the player's `crash_pod.glb` (`tools/blender/pod_models.py`), aged purely through shape, tilt, missing/detached panels, slightly sun-faded warm ivory and muted orange paint, and clean faceted low-poly moss and grass overgrowth (no rust or grime textures).

| Part | Tier | Colour | Size (m) | Views |
| --- | --- | --- | --- | --- |
| sculpted soil impact mound (low faceted earth berm hugging the sunken hull base, flat at Z 0, with scattered small pebbles) | secondary | warm packed soil (`#7A5A42` / `#5C4332`) | 3.50 × 2.80 × 0.36 | all |
| tilted descent capsule hull (panelled spherical shell with bevelled seams, pitched ~42°, upper-right quadrant torn away along jagged panel edges) | primary | faded IVORY | 1.90 Ø × 1.52 exposed rise | all |
| exposed interior rib cage & cabin liner (3 arched ribs intersecting 3 longitudinal cross-ribs over a dark recessed interior) | secondary | CHARCOAL, BRUSHED | 1.15 × 0.95 × 0.85 inside breach | game, elevations (front/left), three-quarter (left), top, scale |
| empty crew seat & harness (tilted moulded pilot seat inside doorway, 2 faded-orange vertical straps, dark buckle; no bodies) | secondary | CHARCOAL, BRUSHED, faded ORANGE | 0.46 × 0.44 × 0.56 | game, elevations (front), three-quarter (left), top, scale |
| equatorial safety belt (bevelled mid-lower hull band wrapping the capsule down to the soil line) | accent | faded ORANGE | 1.94 Ø × 0.18 band | all |
| lower heat shield & thruster collar (bevelled dark-charcoal panelled lower hemisphere/collar tipped upward-right) | secondary | CHARCOAL | 1.76 Ø × 0.52 | all |
| retro thruster bells ×2 (exposed chunky bevelled thruster nozzles with dark recessed throats on lower-right/back-left flank) | secondary | BRUSHED, CHARCOAL | 0.28 Ø × 0.28 each | game, elevations (front/back/left), three-quarter, top, scale |
| hatch doorway frame & open hatch door (chamfered-rectangular bevelled orange frame and door swung open ~120° on 2 brushed hinge brackets, circular recessed unlit porthole, exterior grab handle) | secondary | faded ORANGE, CHARCOAL, BRUSHED, dark GLASS | 0.68 × 0.82 × 0.12 door; 0.30 Ø porthole | all |
| drogue-chute bay & dislodged circular cap (recessed circular top bay with brushed canister and circular ivory/orange cap popped askew beside it) | secondary | CHARCOAL, BRUSHED, faded IVORY, faded ORANGE | 0.62 Ø bay; 0.50 Ø cap | all |
| rear beacon masts ×2 (one bent tubular mast with unlit dark-teal rounded glass dome, one snapped short stub beside it; unlit) | accent | BRUSHED, CHARCOAL, dark GLASS | 0.08 Ø × 0.42 bent; 0.08 Ø × 0.18 snapped | all |
| flank cooling louver & recessed port plates (small 4-slat louver on right flank + small square recessed dark port plates on lower front and rear) | secondary | CHARCOAL, BRUSHED | louver 0.22 × 0.30 × 0.08; ports 0.16 × 0.16 | all |
| detached curved hull panel ×1 (face-up curved ivory shard with faded orange edge tabs and 3×2 charcoal inner stiffening ribs at front-left) | secondary | faded IVORY, CHARCOAL, faded ORANGE | 0.95 × 0.68 × 0.20 | game, elevations (front/right/left), three-quarter (left), top, scale |
| detached service cover plate ×1 (small bevelled rectangular brushed-steel plate resting on soil mound at front-right) | secondary | BRUSHED | 0.46 × 0.38 × 0.08 | game, elevations (front/left), three-quarter (left), top, scale |
| overgrowth: faceted moss cushions & leafy grass tufts (5–6 faceted moss pads along hull breach/seams and soil mound, plus 6–7 leafy low-poly grass clumps around perimeter) | accent | meadow green (`#58A638`), teal-green (`#1F5A45`) | moss 0.28–0.55 wide; grass 0.24–0.38 wide × 0.22–0.34 high | all |

---

## Old survey station (`poi_survey_station.glb`)

Footprint 2.6×2.3 cells (3.82 × 3.38 m), height 2.90 m (`1 cell = 1.47 m`, within the 3×3 cell / 4.41 × 4.41 m POI clearance; main shelter roof peaks at ~1.46 m so the station stays grounded and readable beside the 1.65 m colonist while the tall mast and parabolic dish reach ~2.90 m). Front (`-Y` in Blender / `+Z` in Godot): the recessed dark survey console bay of an older colony field-survey shelter seated on chunky dark charcoal field skids, with an overhanging dark charcoal roof canopy trimmed in faded orange, a single-panel solar wing along the rear roof edge, a tall stepped antenna mast topped with a 12-sided orange-rimmed parabolic survey dish on the shelter's own left (`+X`, viewer's right in `survey_game.png`), and a bolted survey gear crate with a leaning folded 3-legged tripod on the shelter's own right flank (`-X`, viewer's left in `survey_game.png`). Dormant and weathered for years (one faint/dim cyan console indicator LED only; screen unlit).

Built in the same colony hardware family (`IVORY` / `CHARCOAL` / `BRUSHED` / `ORANGE` / `CYAN`), aged purely through silhouette and wear cues — notched/cracked roof trim, sun-faded warm ivory and muted orange paint, dormant console, and clean faceted low-poly moss pads and grass tufts hugging the skid plinth (no rust or grime textures).

| Part | Tier | Colour | Size (m) | Views |
| --- | --- | --- | --- | --- |
| field-skid base plinth (stepped bevelled pad on 2 chunky sled runners with upturned tips and 3 cross-bearers, flat at Z 0) | secondary | CHARCOAL | 3.50 × 2.90 × 0.24 | all |
| equipment shelter hull (compact bevelled rectangular field module with 2 horizontal panel seams, offset slightly toward viewer's left `-X`) | primary | faded IVORY | 1.85 × 1.55 × 1.04 (Z 0.24–1.28) | game, elevations, three-quarter, scale |
| shelter corner pillars ×4 & lower waist stripe (4 vertical structural posts at corners + safety-orange lower waist band broken at the front console bay and rear maintenance hatch) | secondary, accent | CHARCOAL, faded ORANGE | posts 0.14 × 0.14 × 1.02; band 0.14 high at Z 0.42 | game, elevations, three-quarter, scale |
| overhanging roof canopy (chunky bevelled roof cap with recessed panel seams, notched/cracked front-right and front-left edge notches, and continuous faded-orange fascia lip) | secondary, accent | CHARCOAL, faded ORANGE | 2.10 × 1.80 × 0.18 (Z 1.28–1.46) | all |
| front recessed survey console bay (front `-Y` face; recessed dark instrument frame with overhanging weather visor hood, unlit dark-glass monitor, chunky brushed sloped keypad deck, and 1 dim cyan indicator LED below bottom-right of screen) | secondary | CHARCOAL, BRUSHED, dark GLASS, dim CYAN | 0.86 × 0.22 × 0.72 | game, elevations (front/right/left), three-quarter (left), top (keypad), scale |
| rear roof solar wing (compact single bevelled 2×6-grid solar collector in brushed/charcoal frame mounted on 2 charcoal brackets along the rear roof edge, angled forward ~28°) | secondary | CHARCOAL, BRUSHED, muted slate-blue cell face | 0.96 × 0.52 × 0.08 | all |
| rear maintenance hatch & cooling louver (rear `+Y` face; recessed brushed service door with 2 left hinges & handle on rear-left cutting the orange band + 5-slat dark-charcoal cooling louver on upper rear-right) | secondary | CHARCOAL, BRUSHED | hatch 0.62 × 0.10 × 0.76; louver 0.42 × 0.08 × 0.42 | elevations (back), three-quarter (right) |
| antenna mast & gusseted pedestal collar (stepped 3-tier tubular mast bolted to a flanged 4-gusset charcoal pedestal on the plinth's own left `+X` / viewer's right, with a lower curved conduit loop and an upper hanging cable curving into the shelter) | secondary | CHARCOAL, BRUSHED | 0.36 Ø pedestal tapering to 0.12 Ø mast × 2.20 high (Z 0.24–2.44) | all |
| parabolic survey dish & feed horn (12-sided faceted parabolic dish on a pivoted charcoal yoke atop the mast, angled ~45–50° skyward toward front, with faded-orange rim collar, faded-ivory faceted bowl, dark-charcoal backing hub, and chunky brushed 3-strut tripod feed horn) | primary, accent | faded ORANGE, faded IVORY, CHARCOAL, BRUSHED | 1.04 Ø × 0.46 deep (top reaches Z ~2.90) | all |
| bolted survey gear crate (bevelled field-instrument case secured on the plinth's own right flank `-X` / viewer's left, with dark-charcoal corner bumpers and faded-orange central latch clasp) | secondary | faded IVORY, CHARCOAL, faded ORANGE | 0.68 × 0.52 × 0.48 | game, elevations (front/right/back), three-quarter, top, scale |
| folded survey tripod prop (collapsed 3-legged surveyor's tripod with brushed-metal legs, charcoal head, and faded-orange upper clamp & lower leg collars leaning neatly against the shelter's right flank `-X` beside the gear crate) | accent | BRUSHED, CHARCOAL, faded ORANGE | 0.24 Ø × 0.96 long | game, elevations (front/right), three-quarter (left), top, scale |
| overgrowth: faceted moss cushions & leafy grass tufts (4–5 faceted low-poly meadow-green moss pads hugging the plinth edges/corners, plus 4–5 leafy low-poly grass tufts around perimeter) | accent | meadow green (`#58A638`), teal-green (`#1F5A45`) | moss 0.24–0.48 wide; grass 0.22–0.34 wide × 0.18–0.30 high | all |

---

## Provenance

### Wrecked pod
- `game.png`, `elevations.png`, `three-quarter.png`, and `top.png` were generated in one Nano Banana (`image-generator`) conversation anchored to `docs/art-direction/reference.png` (and `docs/art-direction/mockups/334/game.png` on Turn 1 as style reference), with `game.png` attached from Turn 2 onward: `game.png` (1 attempt), `elevations.png` (2 attempts, 1 HTTP 503 retry), `three-quarter.png` (1 attempt), `top.png` (Attempt 1 kept; Attempt 2 hit HTTP 429).
- `scale.png` was generated after the quota reset in a follow-up `image-generator` call anchored to `game.png` and `docs/art-direction/mockups/335/scale.png` (1 attempt, 0 retries).

### Old survey station
- `survey_game.png` (2 attempts, 1 HTTP 503 retry) and `survey_elevations.png` (2 attempts, 2 HTTP 503 retries) were generated in one Nano Banana (`image-generator`) conversation anchored to `docs/art-direction/reference.png` and `docs/art-direction/mockups/334/game.png` before hitting HTTP 429 on Turn 3.
- `survey_three-quarter.png` (1 attempt), `survey_top.png` (2 attempts), and `survey_scale.png` (1 attempt) were completed after the quota reset in one follow-up `image-generator` conversation anchored to `survey_game.png`, `survey_elevations.png`, and `docs/art-direction/mockups/335/scale.png`.

## Known mockup differences

### Wrecked pod
- **`scale.png` — vertical scale vs. silo:** Footprint width reads ~1.6× the silo's base (close to true 1.52×) and colonist-to-silo height matches (0.55), while the pod's upper capsule/beacon silhouette projects ~15% taller vertically than 1.68 m at 48° pitch relative to the 3.0 m silo. Follow table dimensions in Blender.
- **`top.png` — camera pitch:** Pitched ~70° steeply overhead rather than a strict 90° vertical plan view, leaving the open orange hatch door and front doorway partially visible.
- **`three-quarter.png` — camera headings:** Left slot sits close to `game.png`'s front-3/4 angle (~0–10°) and right slot shows its 180° opposite back-right 3/4 (~190–205°), covering every face cleanly at 48° pitch.
- **Micro-details for Blender simplification (`>= 0.04 m`):** Omit small recessed seam rivets, faint edge scuff variation, and sub-0.04 m broken wire stubs on the snapped mast in Blender.
- **Hatch shape vs. player pod:** Chamfered-rectangular orange door with round porthole (distinct from `crash_pod.glb`'s circular door while keeping the same capsule family).

### Old survey station
- **Sled runner orientation in `survey_elevations.png` Slots 2 & 4:** Side elevations show upturned tips at front/back too; follow `survey_game.png`, `survey_three-quarter.png`, `survey_top.png`, and `survey_scale.png` (2 sled runners running strictly along X with upturned tips at ±X only).
- **`survey_top.png` — slight overhead lean & feed-horn strut occlusion:** Sits near ~82–85° overhead (`h/w = 0.745`), leaving the keypad deck, a slim sliver of front orange band, and lower mast pedestal slightly visible; the 3rd upper-right dish feed-horn strut aligns behind the central feed cylinder. Build all 3 struts per `survey_game.png`/`survey_elevations.png` and render strict `pitch=90` in Blender.
- **`survey_scale.png` — horizontal width vs. silo:** Vertical heights match the table closely, while sled width projects ~1.34× the 2.52 m silo width rather than 1.52× (`3.82 m / 2.52 m`). Follow table dimensions in Blender.
- **Mast & roof tilt subtly understated:** Roof and mast sit nearly level/upright (~1–3°); optional subtle ~4–6° outward mast lean / ~2–3° roof cant in Blender within the 10% proportion bar.
- **Console keypad & cable micro-detail (`>= 0.04 m`):** Simplify individual keypad keys into 2–3 chunky bevelled blocks (`>= 0.04 m`) and thicken the upper hanging power cable to `>= 0.05 m Ø`.

## Accepted deviations (owner)

- **2026-12-26 (PR #1188, Loop A/B cap):** Accepted the remaining Loop A proportion/palette deltas, wreck overall height, and Loop B brightness margin for both models:
  - **Mockups vs `spec.md` (Loop A):** Both models follow `spec.md`'s table heights (`1.46 m` station roof, `2.90 m` dish top) while the AI mockups draw taller elevations (station elevations `0.64–0.70` vs `1.21–1.33`, game `0.77` vs `0.94`, ivory `13–15%` / charcoal `77–81%`; wreck elevations `0.57–0.63` vs `0.73–0.77`, three-quarter heading offset, and soil colour counted as orange `34%` vs `23%`).
  - **Wreck overall height:** `2.05 m` vs `1.68 m` in `spec.md` (the capsule hull tops out at `~1.69 m`; the beacon masts and dislodged bay cap rise above it).
  - **Loop B brightness:** 3 Godot cells measure `15–16%` brighter than Blender (at/just over the provisional `15%` bar; the unchanged silo also reads `+8–10%` brighter in Godot under flat ambient lighting).
