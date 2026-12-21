# Shoreline scatter kit: reeds, cattails and lily pads (#337)

Three-piece low-poly shoreline scatter kit (`assets/models/meadow/reeds.glb`, `cattails.glb`, `lily_pads.glb`), designed to match the faceted meadow flora in `docs/art-direction/reference.png` and `tools/blender/meadow_palms.py`.
Mockup views present all three assets side by side in one consistent row (left: reeds, centre: cattails, right: lily pads). Relative scale is true in `game.png`, `elevations.png` and `three-quarter.png`; `scale.png` is an exception (see below).
Combined kit presentation footprint: `~2.1 × 0.7` cells (`3.1 × 1.0` m), max height `1.15` m (`1 cell = 1.47 m`). Front: open fan of the reed clump, tallest cattail heads forward-right, hero notched lily pad with lotus blossom angled toward the front.

| Part | Tier | Colour | Size (m) | Views |
| --- | --- | --- | --- | --- |
| reeds: root-crown collar | secondary | dark olive-brown (`#4A3B28`) | 0.34 Ø × 0.08 | game, elevations, three-quarter |
| reeds: arching faceted blades ×10 (2 tiers) | primary | teal-green base (`#1F5A45`) to meadow green (`#58A638`) & yellow-green tips (`#9BC946`) | 0.74 × 0.74 × 0.85 (blades 0.05–0.07 wide, >= 0.04 thick) | all |
| cattails: root-crown collar | secondary | dark olive-brown (`#4A3B28`) | 0.38 Ø × 0.09 | game, elevations, three-quarter |
| cattails: upright stalks ×5 | primary | meadow green (`#58A638`) | 0.05 Ø × 0.85–1.15 | all |
| cattails: bevelled velvet seed heads ×5 + spike tips | accent | warm cocoa brown (`#6E3F24`) / tan highlight (`#8C5632`) | 0.10 Ø × 0.26 (+ 0.08 tip) | all |
| cattails: flanking sword leaves ×8 | secondary | teal-green base (`#1F5A45`) to meadow green (`#58A638`) | 0.80 × 0.80 × 0.50–0.85 | all |
| lily pads: hero notched pad ×1 | primary | sunlit leaf green (`#5BA83A`) with teal rim/underside (`#23664E`) | 0.48 Ø × 0.045 | all |
| lily pads: flanking notched pads ×2 | primary | sunlit leaf green (`#5BA83A`) with teal rim/underside (`#23664E`) | 0.34 Ø × 0.04 and 0.26 Ø × 0.04 | all |
| lily pads: faceted lotus blossom ×1 (on hero pad) | accent | warm ivory petals (`#EAE2D0`) + golden-amber centre (`#E89B2D`) | 0.18 Ø × 0.12 | all |

## Known mockup differences

- `elevations.png`: the three scatter pieces sit slightly closer together horizontally than in `game.png` so all four orthographic views fit cleanly in four equal-width columns without shrinking the assets.
- `top.png`: OpenAI image generation; the reed and cattail blades are more symmetrical than in `game.png`, and some counts are obscured. The view retains slight visible side faces.

- `scale.png`: OpenAI image generation; lily pads appear oversized relative to the reeds and cattails, and exact scale against the colonist and silo cannot be verified from the image. Some blade counts are obscured.
- `game.png`, `elevations.png`, and `three-quarter.png`: Nano Banana (image-generator).

## Accepted deviations (owner)

- 2026-12-21: image generator switch. The owner said to use OpenAI image generation when Gemini cannot produce the mockups, as long as the set stays consistent and uses the reference art. `top.png` and `scale.png` were made that way after the Gemini image quota ran out.
- 2026-12-21: the owner authorised merging this mockup draft after a review. The oversized lily pads in `scale.png` and the symmetry in `top.png` listed above are accepted for the mockup step; the 3D models must follow the sizes in the table, not `scale.png`.
