# Art direction

`reference.png` is the target look for the game, chosen by the owner (2026-12-12). Every visual issue
should move the game toward it:

- Bright, soft green meadow with broad darker and lighter patches and soft cloud-like shade.
- Dense low-poly leafy grass clumps and small pebbles scattered over the meadow.
- Worn dirt paths and a packed-dirt base area under the colony.
- Faceted low-poly rocks in grey, blue-teal and warm brown, sitting in the grass.
- Clean white and orange machines with dark trim, soft daylight shadows, no harsh black.
- Low-poly palms and plants at the edges.

The image is a mood target, not an asset: never copy pixels from it.

## Comparison captures

`tests/capture_colony.sh <outdir> [key=value ...]` renders the reference colony (`colony=1` in
`tests/screenshot.gd`: silo near 57% width, player left of it, two solar panels and a battery in front, drone
hub behind, crash pod right) at seed 42, noon, paused, 1600x900, through Forward+ on lavapipe. It writes four
PNGs (`colony_z1.25_hud.png`, `colony_z1.25_clean.png`, `colony_z2.0_hud.png`, `colony_z2.0_clean.png`) and
`meta.json` (git SHA, Godot version, renderer, seed, elapsed, zoom, frames, resolution). `clean` hides every
CanvasLayer (HUD, name tags) and the build ghost; the scene is otherwise identical. Extra `key=value` args pass
through to `screenshot.gd` (for example `elapsed=` for dusk). Each visual story should capture before and after
with this script and link both sets in its PR.

`captures/<short-sha>/` archives the shots of untouched main at that commit (`demo=1` at both zooms plus the
colony set). Needs `godot` 4.7.2, `xvfb-run` and lavapipe (`VK_ICD_FILENAMES` defaults to
`/usr/share/vulkan/icd.d/lvp_icd.json`); about 40 to 80 s per shot.
