# Lush blossoming plains ground shader & micro-flora (#498)

Scope: Terrain surface shader (`scripts/world/terrain3d.gdshader`) and high-performance `MeadowScatter` micro-flora (`scripts/world/meadow_scatter.gd`) for the standard plains biome (`WorldGen.Region.RED_PLAINS`), matching `docs/art-direction/reference.png`.
Reference patch footprint: `8×8` cells (`11.76 × 11.76 m`, `1 cell = 1.47 m`). Micro-flora height range: `0.06–0.38 m` (kept low beneath buildings and colonists). Front: game-camera south (`+Z` in Godot). The game camera is 48° down; the generated views are only approximate matches (see Known mockup differences).

| Part / Layer | Tier | Colour / Palette | Size (m) | Views |
| --- | --- | --- | --- | --- |
| Broad dappled meadow turf fields (`terrain3d.gdshader`) | primary | Warm meadow green `#699152` (`MEADOW_A`), cool meadow `#578552` (`MEADOW_B`), sunlit `#80A14F` (`MEADOW_LIGHT`), muted olive `#6B824A` (`MEADOW_OLIVE`), shaded blue-green moss `#457354` (`MEADOW_MOSS`) | 6–20 cells (9–29 m) world-space patches | game, three-quarter, top, scale |
| Multi-scale micro-blade turf breakup & roughness grain (`terrain3d.gdshader`) | secondary | Soft ±4–7% value/normal-free albedo & roughness modulation, distance-faded beyond gameplay zoom | 0.12–0.45 m sub-cell strokes, fades smoothly at distance | game, three-quarter, top, scale |
| Subtle soil & pebble speckles (`terrain3d.gdshader`) | accent | Warm earth `#8F805C` (`MEADOW_CLAY`) & muted stone `#A89E85` (`HIGH_STONE`), very low contrast | 0.05–0.14 m speckles | game, three-quarter, top |
| Low-poly leafy grass blades (`meadow/grass`) | primary | Bright-to-deep meadow greens (`#6BA84A` sunlit tips, `#3E7546` shaded roots) | 0.25–0.42 m wide × 0.14–0.28 m high | all |
| Low-poly clover / lime ground tufts (`meadow/lime`, `meadow/tuft`) | secondary | Fresh lime-emerald (`#84BD4C`–`#5C9948`), chunky faceted cards/clusters | 0.22–0.38 m wide × 0.10–0.22 m high | all |
| Low-poly teal-green rosette shrubs (`meadow/rosette`) | secondary | Cool teal-emerald (`#2D826E`–`#469E7E`) anchoring dense clusters | 0.35–0.65 m wide × 0.18–0.38 m high | all |
| Pinpoint wildflower accents (`meadow/blossom` + micro-blossom tufts) | accent | Small pinpoint blooms in warm cream `#F4F1DC`, pale sky-blue `#B8D9F2`, soft buttercup `#F2D26B`, and rare coral-pink `#E88B7D` | 0.05–0.12 m flower heads on 0.10–0.20 m stems | all |
| ColonyYard packed-dirt & rim pebbles (`ColonyYard` + `EDGE_BATCH`) | secondary | Packed dirt in the shader's `SOIL` base `vec3(0.45, 0.36, 0.26)` (about `#735C42`, before lighting and mixing in `terrain3d.gdshader`) with scattered small grey/brown rim pebbles (`0.08–0.20 m`) and rim blossoms; zero foliage inside `SPAWN_CLEAR` / `BLOCK_MARGIN` | Yard rim band ~1–2 cells | three-quarter, scale |

## Performance budget notes (implementation target)

- **Ground shader (`scripts/world/terrain3d.gdshader`):** Zero extra draw calls, zero extra terrain triangles. Use world-space analytic multi-scale noise or a single `<= 512×512` seamless detail texture (benchmark both in `tests/perf_report.tscn`), with distance attenuation so gameplay zooms (`1.25×` and `2.0×`) stay crisp with zero shimmer/aliasing.
- **`MeadowScatter` micro-flora (`scripts/world/meadow_scatter.gd`):**
  - Keep `shadow: false` on every small ground plant (`+0` shadow-pass triangles).
  - Keep batched `MultiMeshInstance3D` per kit model per chunk (`EDGE_BATCH` for sparse blossoms/pebbles); total draw call increase `<= +4` over `origin/main` baseline.
  - Use low-poly chunky blade/tuft/blossom cards (`>= 0.04 m` readable silhouette width) to fill gaps between teal rosettes without high-poly mesh bloat.
  - Distance-fade / cull cleanly beyond visible camera radius so off-screen or distant terrain costs zero extra fill.
- **Target verification (`tests/perf_report.tscn`, `-Exclusive`, RX 6650 XT, `1600×900`):**
  - Draw calls: `<= +4` vs `origin/main`
  - Shadow-pass triangles: `+0` vs `origin/main`
  - Frame time: `<= +5%` vs `origin/main`

## Provenance

- `game.png`, `top.png`, `scale.png`, `elevations.png`, `three-quarter.png`: the PR body states all five were generated in a single Nano Banana (`image-generator`) session anchored to `docs/art-direction/reference.png`. The commit that added them (`0beb070c`) records no per-image generator or session id, so the per-image generator is not recorded beyond that statement.
- No OpenAI fallback use is recorded for any of the five images. (The owner allowed OpenAI image generation as a fallback on 2026-12-21 when Gemini cannot, if consistent and using reference art.)

## Known mockup differences

- Issue #498 is a terrain shader + micro-flora biome ticket rather than a single standalone building. The five canonical views from `docs/art-direction/mockup-flow.md` are adapted to show: (1) `game.png` hero meadow patch, (2) `elevations.png` four level-camera micro-flora kit silhouettes on a shared ground line, (3) `three-quarter.png` sunlit lush meadow vs shaded meadow-to-yard rim transition, (4) `top.png` straight-down turf breakup and organic scatter distribution, and (5) `scale.png` meadow alongside a packed-dirt `ColonyYard`, silo, and colonist.
- Backgrounds: `game.png`, `top.png` and `scale.png` are full-frame meadow, not the plain flat light-grey background that `mockup-flow.md` asks for. Only `elevations.png` and `three-quarter.png` use a plain light-grey background.
- Camera angle: `three-quarter.png` is about a 3/4 view, exact angle not measured. The left plate's top face measures about 621 px wide by 383 px high (ratio 0.62), which would imply about 38° only if the plate is square; that was not verified. It is not asserted to be 48°. `game.png` and `scale.png` are likewise not measured against the 48° game camera, and `scale.png` looks perspective-like rather than orthographic. `top.png` is not measured to be exactly straight down.
- Dirt colour: `three-quarter.png` renders the yard dirt lighter and more orange, sampled at about `#C7A377` (median of a plain-dirt patch), than the shader's `SOIL` base (about `#735C42`). The shader value is authoritative; the image only conveys the idea of a clean packed-dirt rim. `scale.png` yard dirt was not sampled. The earlier `#9A7B56` value matched neither the shader nor the ticket and was removed.
- Scale: `scale.png` shows a colonist and silo beside the yard, but relative sizes were not measured or verified; do not treat it as true scale.

## Accepted deviations (owner)
