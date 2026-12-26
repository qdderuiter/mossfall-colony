# POIs: Ruin Ring & Glowing Grotto (#333)

Approved by the owner on 2026-12-26. Both POIs stay strictly within the 3×3 cell (`4.41 × 4.41 m`) clearance enforced by `Poi._is_clear_around()` in `scripts/world/poi.gd` (`1 cell = 1.47 m`). Both predate the human colony and use natural carved stone, faceted boulders, moss/foliage, and luminous cyan-azure crystals (no colony white/orange hardware).

## File mapping

| Asset | GLB | Views |
| --- | --- | --- |
| Ruin ring | `poi_ruin_ring.glb` | `game.png`, `elevations.png`, `three-quarter.png`, `top.png`, `scale.png` |
| Glowing grotto | `poi_grotto.glb` | `grotto_game.png`, `grotto_elevations.png`, `grotto_three-quarter.png`, `grotto_top.png`, `grotto_scale.png` |

---

## Ruin ring (`poi_ruin_ring.glb`)

Footprint 2.6×2.6 cells (3.82 × 3.82 m, strictly within the 3×3 cell / 4.41 × 4.41 m POI clearance), height 1.95 m (`1 cell = 1.47 m`). Front (`-Y` in Blender / `+Z` in Godot): clear open front entry gap with a 2-step stone threshold between the front-left and front-right standing stones, opening directly onto the radial flagstone floor and central glowing azure sundial altar, with graduated monoliths rising cleanly toward the tallest zenith monolith at the rear (`+Y`) so the central crystal core stays unobstructed from the 48° game camera.

Runtime hookups: `emit_crystal` emissive material on the central azure crystal core cluster and recessed dial ring inlay.

| Part | Tier | Colour | Size (m) | Views |
| --- | --- | --- | --- | --- |
| circular stone curb & 2-step front threshold (8 bevelled arc segments forming a low flat-bottomed ring at Z = 0, with the front `-Y` segment stepped down into 2 flat entry steps) | secondary | weathered dark slate / basalt (`#525764`) | 3.76 Ø outer, 2.56 Ø inner × 0.16 | all |
| recessed inner flagstone apron (2 concentric rings of bevelled radial octagonal paving slabs bridging the curb to the central plinth) | secondary | cool slate grey (`#6C7280`) | 2.56 Ø × 0.06 | game, three-quarter, top, scale |
| zenith monolith ×1 (tallest rear standing stone at `180°` / `+Y`; wide faceted tapered obelisk slab with stepped upper shoulders and a chunky carved vertical keyhole/disc sighting notch on the inner front face; plain faceted back) | primary | weathered lavender-slate stone (`#838896`, recessed bevel `#5B606E`) | 0.64 × 0.40 × 1.95 | all |
| upper-flank monoliths ×2 (back-left `+135°` and back-right `-135°`; tall faceted standing stones with stepped shoulders; back-right has a horizontal carved groove, back-left has a stepped zigzag horizontal groove) | primary | weathered lavender-slate stone (`#838896`) | 0.54 × 0.36 × 1.70–1.75 each | all |
| left-flank monolith ×1 (asset's left `+90°` / viewer's right in `game.png`; medium faceted standing stone with bold carved stepped L-shaped groove on its inner/front face) | primary | weathered cool slate stone (`#7C8290`) | 0.48 × 0.34 × 1.40 | all |
| broken right-flank monolith stump & fallen upper piece (asset's right `-90°` / viewer's left in `game.png`; short snapped faceted stump in socket plus its matching toppled stone block resting flat on the curb immediately in front of the stump, strictly within the circular footprint) | primary | weathered cool slate stone (`#7C8290`) | stump 0.46 × 0.34 × 0.80; fallen block 0.78 × 0.44 × 0.30 | all |
| front-flank portal monoliths ×2 (front-left `+45°` and front-right `-45°` framing the open entry steps; shorter upright bevelled standing stones with chunky horizontal carved grooves) | primary | weathered lavender-slate stone (`#838896`) | 0.44 × 0.32 × 1.05–1.10 each | all |
| central sundial plinth (2-tier stepped bevelled octagonal stone dais at `(0, 0)` with 12 chunky carved radial dial tick grooves around the upper rim) | secondary | carved cool slate (`#727886`, dark groove `#4D525E`) | 1.32 Ø × 0.28 | all |
| inlaid dial ring (`emit_crystal`, recessed glowing azure-cyan circular ring seated inside the plinth top around the crystal socket) | accent | luminous azure-cyan (`#35E6F5`, `emit_crystal`) | 0.68 Ø × 0.06 wide | game, three-quarter, top, scale |
| central azure crystal core (`emit_crystal`, chunky faceted upright hexagonal main crystal prism flanked by 2 smaller angled shards seated in a carved circular central socket) | accent | luminous azure-cyan (`#35E6F5` / `#1EC2E6`, `emit_crystal`) | main prism 0.30 Ø × 0.54; shards 0.14 Ø × 0.22–0.28 | all |
| faceted moss cushions ×9–10 (chunky low-poly moss pads nestled into the monolith bases, inner curb joints, and front threshold corners) | accent | meadow green (`#58A638`) | 0.26–0.56 wide × 0.08–0.14 high | all |
| leafy grass tufts ×7 (small chunky faceted low-poly foliage clumps tucked cleanly around the outer stone curb perimeter) | accent | jungle teal-green (`#256B4E`) | 0.22–0.32 wide × 0.18–0.28 high | all |

---

## Glowing grotto (`poi_grotto.glb`)

Footprint 2.7×2.5 cells (3.97 × 3.68 m, strictly within the 3×3 cell / 4.41 × 4.41 m POI clearance), height 2.10 m (`1 cell = 1.47 m`). Front (`-Y` in Blender / `+Z` in Godot): segmented hooded low-poly stone arch framing a deep shadowed rocky cave entrance facing directly toward the viewer, with a prominent cluster of chunky faceted glowing cyan-teal crystal prisms (`emit_crystal`) rising from inside the cave mouth and spilling cool turquoise light across a 3-course stepped slate stone threshold, flanked by two smaller glowing crystal clusters on the lower left and right rock cheeks.

Runtime hookups: `emit_crystal` emissive material on the interior and flanking crystal clusters; optional `lamp_grotto` empty inside the cave mouth for cool interior bounce light.

| Part | Tier | Colour | Size (m) | Views |
| --- | --- | --- | --- | --- |
| main rock mound & rear crag dome (completely solid, enclosed layered asymmetric faceted boulders grounded flat at Z = 0, peaking slightly left of center at 2.10 m with a lower broad moss-capped shoulder on the right at ~1.75 m) | primary | weathered cool slate-grey (`#7B808A`) & warm slate-brown (`#665B56`) | 3.70 × 3.25 × 2.10 | all |
| segmented hooded stone arch (~9 interlocking chunky faceted arch boulders framing the cave entrance and overhanging slightly forward; subtle blue-teal shadow tint along inner arch facets) | primary | cool slate-grey (`#7B808A`) with subtle blue-teal inner facets (`#467D80`) | 2.45 × 1.10 × 0.85 (Z 1.10–1.95) | all |
| left & right cave-cheek crystal pedestal boulders (two sturdy faceted grey lower rock piers flanking the cave mouth and supporting the flanking crystal clusters) | primary | cool slate-grey (`#7B808A`) | 0.95 × 1.15 × 0.85 each | all |
| shadowed cave throat interior (recessed dark faceted rock cavity behind the entrance arch providing crisp contrast behind the glowing crystals) | secondary | deep charcoal-indigo rock (`#1C232E`) | 1.50 × 1.30 × 1.15 cavity | game, elevations (front), three-quarter (left), scale |
| stepped stone threshold apron (3 stepped courses of bevelled irregular slate flagstones stepping forward out of the cave mouth down to Z = 0 and catching cool cyan spill light) | secondary | cool slate-grey (`#6D737E`) | 1.75 × 0.88 × 0.16 | game, elevations (front/left/right), three-quarter (left), top, scale |
| interior glowing crystal cluster (`emit_crystal`, prominent cluster of ~7 chunky faceted hexagonal prisms — 1 tall central spire, 2 medium flanking spires, and 4 smaller lower shards — seated on a low rock plinth inside the cave mouth) | accent | luminous cyan-teal (`#35EFF0` / `#1AC5D4`, `emit_crystal`) | cluster 1.05 × 0.78 × 0.92 (tallest spire 0.32 Ø × 0.92) | game, elevations (front), three-quarter (left), scale |
| flanking entrance crystal clusters ×2 (`emit_crystal`, smaller glowing cyan-teal crystal clusters seated on the lower front rock cheeks: 3 spires on asset's right / viewer's left, 4 spires on asset's left / viewer's right) | accent | luminous cyan-teal (`#35EFF0` / `#1AC5D4`, `emit_crystal`) | right-cheek (viewer left) 0.44 × 0.36 × 0.56; left-cheek (viewer right) 0.44 × 0.36 × 0.50 | game, elevations (front/left/right), three-quarter, top, scale |
| perimeter rock skirt ledges & pebbles (10–12 low faceted warm slate-brown and cool grey stepping boulders and small pebble chips ringing the mound base cleanly at Z = 0 with no floating geometry) | secondary | warm slate-brown (`#665B56`), cool slate-grey (`#7B808A`) | 0.22–0.78 wide × 0.14–0.44 high | all |
| faceted moss caps ×10–11 (6 visible on the front/upper arch brow, upper-left slope, broad upper-right shoulder, and right flank, plus 4–5 additional rear-slope faceted moss pads visible on the solid back dome) | accent | meadow green (`#58A638`) | 0.35–0.88 wide × 0.10–0.18 high | all |
| leafy grass tufts ×10 (chunky faceted low-poly jungle-teal foliage clumps tucked cleanly along the threshold corners, lower rock cheek seams, and outer rear skirt perimeter) | accent | jungle teal-green (`#256B4E`) | 0.22–0.36 wide × 0.18–0.30 high | all |

---

## Provenance

### Ruin ring
- All five views (`game.png`, `elevations.png`, `three-quarter.png`, `top.png`, `scale.png`) were generated in **one** Nano Banana (`image-generator`) conversation anchored to `docs/art-direction/reference.png`, with `game.png` attached from Turn 2 onward and `docs/art-direction/mockups/335/scale.png` for `scale.png`: `game.png` (1 attempt), `elevations.png` (1 attempt), `three-quarter.png` (2 attempts, 1 HTTP 503 retry), `top.png` (1 attempt), `scale.png` (1 attempt).

### Glowing grotto
- `grotto_game.png` (1 attempt), `grotto_elevations.png` (1 attempt), and `grotto_three-quarter.png` (1 attempt) were generated in one initial Nano Banana (`image-generator`) conversation anchored to `docs/art-direction/reference.png` before hitting HTTP 429 on Turn 4.
- `grotto_top.png` (1 attempt) and `grotto_scale.png` (1 attempt) were completed after the quota reset in one follow-up `image-generator` conversation anchored to `grotto_game.png`, `grotto_elevations.png`, and `docs/art-direction/mockups/335/scale.png`.

## Known mockup differences

### Ruin ring
- **`three-quarter.png` — right slot (back-left 3/4) stone count & carving:** Left slot matches `game.png` across all 7 stone stations and carvings; right slot omits/merges 1 far-side stone and echoes a keyhole motif on the upper-left monolith. `spec.md` and `game.png` are authoritative (7 stone stations + 1 fallen block; keyhole notch on zenith monolith only).
- **`elevations.png` — Slot 4 left-flank notch:** Simplifies the left-flank monolith's stepped L-shaped carving into a single angled notch; follow `game.png` and `three-quarter.png` left slot.
- **`top.png` — residual pitch & outer tuft count:** Camera sits ~82–85° overhead (leaving a sliver of the zenith monolith's inner face visible) and shows 8 outer grass tufts vs 7 in `game.png`.
- **`scale.png` — silo/colonist relative sizing:** Ring sits shorter than the silo and taller than the colonist, while reading ~1.85–1.95× silo width vs ~1.52× true because the silo and colonist are rendered slightly compact. Follow table dimensions in Blender (`3.82 × 3.82 m`, `1.95 m` max height).

### Glowing grotto
- **Rear moss cap coverage (`grotto_elevations.png` slot 3 vs `grotto_three-quarter.png` right slot):** `grotto_three-quarter.png` right slot shows slightly broader moss caps on the back-left slope than `grotto_elevations.png` slot 3.
- **Side profile cheek crystal visibility (`grotto_elevations.png` slots 2 & 4):** Cheek crystal clusters peek visibly at the front edge of side profiles; keep them seated on the front-facing pedestal boulders per `grotto_game.png` and `grotto_three-quarter.png` left slot.
- **Top-down plan aspect ratio & extra rear grass tufts (`grotto_top.png`):** Camera sits ~85–88° overhead, plan silhouette reads ~1.21 width/depth vs 1.08 nominal (`3.97 × 3.68 m`), and adds 2–3 small extra grass tufts in the upper rear boulder creases (12–13 total vs 10 in `spec.md`). Follow `spec.md` (`3.97 × 3.68 m` footprint, 10 perimeter grass tufts).

## Accepted deviations (owner)

- **2026-12-26 (PR #1184, Loop A cap):** Accepted the remaining Loop A numeric gaps and intentional game-camera readability adjustments for both models:
  - **Ruin ring:** Loop A proportion deltas (14–26% in game, three-quarter, and top from mockup cast shadows widening the outline); carved grooves built as 8 mm proud dark strips rather than recessed cuts; portal stones carved on both faces; left-flank monolith rotated 48° so its stepped L-notch reads toward the game camera.
  - **Glowing grotto:** Loop A elevation/game proportion deltas (13–26% because the model follows the spec's 2.10 m height while the mockup draws the mound closer to ~2.86 m tall) and top-view lit-rock ivory/slate palette delta; entrance arch leans slightly back with height instead of overhanging forward so the interior crystal cluster stays visible at the 48° game camera; cave cavity ~0.8 m deep (vs 1.30 m); warm brown `#70645E` (vs `#665B56`).
