# Observatory (#334)

Footprint 3×3 cells (4.41 × 4.41 m), height 4.10 m (`1 cell = 1.47 m`). Front (`-Y` in Blender / `+Z` in Godot): recessed airlock entry vestibule with double sliding door, 3-step entry stair, cyan lintel bar, and open rotating dome slit with telescope barrel angled forward-upward at ~42°.

Runtime hookups: `anim_dome` pivots at `(0, 0, 2.18)` m and owns the rotating circular orange base trim ring, segmented dome shell, arched slit rails, rear shutter hood, dark cavity liner, and telescope assembly so the slit and telescope rotate 360° cleanly above the stationary azimuth bearing track.

| Part | Tier | Colour | Size (m) | Views |
| --- | --- | --- | --- | --- |
| base plinth (12-sided stepped pad with bevelled chamfers & 3-step front entry stair) | secondary | CHARCOAL | 4.10 × 4.10 × 0.24 | all |
| rotunda drum (12-sided bevelled lower hull with mid-height horizontal panel seam) | primary | IVORY | 3.36 Ø × 1.70 (Z 0.24–1.94) | all |
| drum structural pilasters ×10 (vertical panel-seam ribs at 30° vertices `±30°, ±60°, ±90°, ±120°, ±150°`; omitted at `0°` door bay and `180°` rear hatch bay) | secondary | CHARCOAL | 0.14 × 0.14 × 1.66 each | all |
| lower safety band (wraps lower drum between pilasters, broken at front vestibule and rear hatch) | accent | ORANGE | 3.42 Ø × 0.16 (at Z 0.44) | game, elevations, three-quarter, scale |
| front entry vestibule housing & recessed door frame (spans front `0°` bay) | secondary | CHARCOAL | 1.36 × 0.64 × 1.56 | game, elevations (front/left/right), three-quarter (front-right), scale |
| front vestibule eyebrow canopy with orange fascia lip | secondary | IVORY, ORANGE | 1.46 × 0.72 × 0.14 | game, elevations (front/left/right), three-quarter (front-right), top, scale |
| front double sliding airlock door (centre vertical seam) | secondary | BRUSHED | 0.90 × 0.08 × 1.22 | game, elevations (front), three-quarter (front-right), scale |
| door lintel status light bar | accent | CYAN | 0.36 × 0.06 × 0.08 | game, elevations (front), three-quarter (front-right), scale |
| right-front flank cooling louver unit (asset's own right, `-X/-Y`, viewer's left in `game.png`; 5 horizontal slats + orange top accent strip) | secondary | CHARCOAL, BRUSHED, ORANGE | 0.52 × 0.84 × 0.90 | game, elevations (front/right), three-quarter (front-right), top, scale |
| left-front flank telemetry cabinet (asset's own left, `+X/-Y`, viewer's right in `game.png`; recessed cyan screen & 2 brushed vertical conduits) | secondary | IVORY, CHARCOAL, CYAN, BRUSHED | 0.56 × 0.90 × 1.05 | game, elevations (front/left), three-quarter, top, scale |
| rear maintenance hatch (`+Y` face, low on rear bay cutting across orange band, flanked by 2 vertical brushed conduits) | secondary | CHARCOAL, BRUSHED | 0.86 × 0.12 × 0.96 | elevations (back), three-quarter (back-left) |
| rear vertical access ladder (5 rungs, `+Y` face; starts directly above the maintenance hatch at Z ≈ 1.10 m and does not reach the ground, climbing to the stationary azimuth collar at Z = 2.12 m) | secondary | CHARCOAL | 0.46 × 0.10 × 1.02 (Z 1.10–2.12) | elevations (back), three-quarter (back-left) |
| stationary azimuth collar overhang (12-sided cantilevered ring ledge with 12 corner lugs every 30°) | secondary | CHARCOAL | 3.60 Ø × 0.18 (Z 1.94–2.12) | all |
| azimuth bearing track & roller bogies ×12 (circular rail with 12 bogies at 30° intervals, including 0° over the front canopy and 180° at the rear) | secondary | BRUSHED, CHARCOAL | 3.44 Ø × 0.12 (Z 2.12–2.24) | all |
| rotating dome base trim ring (`anim_dome`, circular in 3D) | accent | ORANGE | 3.46 Ø × 0.12 (Z 2.24–2.36) | all |
| segmented dome shell with open front-to-zenith slit (`anim_dome`) | primary | IVORY | 3.32 Ø × 1.74 rise (Z 2.36–4.10); slit 0.88 wide | all |
| dome panel seams (recessed meridian & latitude gore grooves on dome shell, 3 latitude rings × 3 radial seams per side, `anim_dome`) | secondary | IVORY (recessed shadow grooves, no dark rib trim) | ~0.04–0.05 wide × 0.04 deep grooves | all |
| twin arched slit shutter rails with brushed top guide flanges (`anim_dome`) | secondary | CHARCOAL, BRUSHED | 0.14 × 0.14 profile along both slit edges | all |
| rear slit shutter hood & drive housing (`anim_dome`, parked behind zenith) | accent | ORANGE, CHARCOAL | 0.96 × 0.70 × 0.24 | all |
| dark recessed dome interior cavity liner (`anim_dome`) | secondary | CHARCOAL | 3.08 Ø interior shell | game, elevations (front), three-quarter (front-right), top, scale |
| telescope assembly (fork mount yoke, stepped barrel, left-side finder tube, orange mid-band & cyan recessed lens, `anim_dome`) | primary | BRUSHED, IVORY, CHARCOAL, ORANGE, CYAN | barrel 0.62 Ø × 2.15 long (0.50 Ø front baffle, 0.44 Ø cyan lens), angled ~42° upward | game, elevations (front/left/right), three-quarter (front-right), top, scale |

## Provenance

- All five views (`game.png`, `elevations.png`, `three-quarter.png`, `top.png`, `scale.png`) were generated in **one** Nano Banana (`image-generator`) conversation anchored to `docs/art-direction/reference.png`, with `game.png` attached from Turn 2 onward and `docs/art-direction/mockups/335/scale.png` (shipped Blender renders of the colonist and silo) additionally attached for `scale.png`.
- Design attempts and HTTP 503 capacity retries per view (503 retries do not count toward the 3-attempt design cap):
  - `game.png`: 1 design attempt (0 retries).
  - `elevations.png`: 1 design attempt kept (an unrequested internal refinement attempt hit HTTP 503 and was discarded).
  - `three-quarter.png`: 2 design attempts (Attempt 2 fixed rear panel alignment and was kept; 0 retries).
  - `top.png`: 1 design attempt (succeeded after 1 HTTP 503 retry after 2-minute wait).
  - `scale.png`: 1 design attempt (succeeded after 2 HTTP 503 retries with 2-minute waits).

## Known mockup differences

- **Rotating dome trim ring contour (`game.png`, `elevations.png`, `three-quarter.png`, `top.png`, `scale.png`):** The `ORANGE` dome base trim ring shows a subtle flat-chamfered polygonal front edge following the collar rather than a pure circle; in Blender, build the rotating dome base trim ring and azimuth bearing rail strictly circular so `anim_dome` rotates 360° without corner overhang.
- **Side profile angles (`elevations.png`):** Slots 2 (right side) and 4 (left side) are turned roughly 55–60° off-front instead of pure 90° profiles, leaving part of the front airlock door visible in both side views.
- **Rear ladder top clearance (`elevations.png` slot 3 & `three-quarter.png` back-left view):** The ladder correctly starts above the rear maintenance hatch and does not reach the ground, but its upper rail tips slightly overlap the `ORANGE` rotating dome base ring; in Blender, terminate the ladder cleanly at the stationary `CHARCOAL` azimuth collar overhang (`Z = 2.12 m`) so it clears `anim_dome`.
- **Top view pitch, plinth silhouette, and finder-tube placement (`top.png`):** Camera is tilted slightly (~80–85° instead of a strict 90° plan view), revealing a thin sliver of the front lower drum, cooling louver, and telemetry cabinet; the outer base plinth edges flatten slightly along the left/right sides compared to the 12-sided collar above; and the small finder tube sits centered atop the rear telescope barrel instead of offset to the barrel's left side as in `game.png` and `scale.png` (`game.png` is authoritative).
- **Scale view colonist proportion (`scale.png`):** Silo-to-observatory footprint width matches true scale closely (~0.62 measured vs 0.615 true for 2.52 m vs 4.10 m), and silo-to-observatory height is within ~7%; the colonist reads slightly taller (~15–20% above 1.65 m relative to the buildings). Follow the table dimensions in Blender.

## Accepted deviations (owner)

- **2026-12-26 (PR #1182, Loop A 5-round cap):** Accepted the remaining numeric Loop A differences (`game` height/width 0.98 vs 1.22, `three-quarter` 0.88/1.04 vs 1.20, `top` 0.93 vs 1.04, one side elevation 1.08 vs 0.96, and ivory/slate share gaps in `three-quarter` and `top`). All `spec.md` parts are present; the differences stem from the AI mockup's shallower pitch (~25–30°) and ~55–60° side angles compared to Blender's strict 48°/90° orthographic renders, plus darker Cycles studio shading on the ivory dome.
