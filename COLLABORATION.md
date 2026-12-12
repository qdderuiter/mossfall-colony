# Working together

Before planning, read the [open issues](https://github.com/qdderuiter/planet-colony-survivor/issues). Sort by priority P1, P2, P3 and then numeric sequence. Within that order take the first ready story for your role. Keep existing claims and dependencies intact. Only the owner overrides priorities.

| Owner | Scope |
| --- | --- |
| Codex | Blender generators, meshes, materials, rigs, animation, GLBs and related import files in tools/blender and assets/models |
| Claude | Gameplay, scenes, terrain shaders, lighting, placement, model loading, UI, tests and integration |
| Shared | Tracking only. Split work into linked stories with one writer per file. |

## Start a session

Run `powershell -NoProfile -File tools/setup-agents.ps1` from the main checkout once with Git and authenticated GitHub CLI. Open the sibling folder ending in -codex or -claude in the corresponding app. Keep the original checkout for playtesting. Existing sessions must re-read these instructions. No background polling is implied.

1. Check the owner in the title or matching agent label. Until labels exist use the title and issue comments. Resolve conflicts before editing. Skip trackers, blocked work and existing claims.
2. Re-read the issue, claim with a signed comment such as “Codex working on #123 in codex/123-palm” and add status:in-progress if available. Recheck for competing claims. Earliest claim wins. If GitHub cannot be reached, avoid claiming new work.
3. In your own clean worktree fetch origin and create one branch per issue from origin/main using the pattern above. Never reset, switch or clean another checkout. Keep generated Godot caches local.
4. For a dependency, link the blocking issue and specify the missing file, node or behavior. Set status:blocked. On handoff give the asset path, dimensions, pivots, animation names and a screenshot. Recheck dependencies before resuming.
5. Follow the CLAUDE.md review checklist. Link the PR with “Closes #123”, include tests and before/after evidence, replace the current status with status:review and use merge commits. Keep owner labels. Close shared trackers only after all linked work passes in game.

## Model contract

Use [the visual target](docs/art-direction/reference.png) and the existing generators. Create original geometry. One cell is 1.47 m (see scripts/world/space.gd). Use Blender Z up, front -Y, exporting Y up, front +Z. Ground the origin at the footprint center unless the existing asset requires a different pivot. Keep snake_case filenames and preserve anim_ moving nodes, lamp_ anchors and emit_ materials. Match the ivory hull, slate trim and machine accents in tools/blender/building_models.py. Compare mesh counts, materials and draw cost with a similar existing model. Test changes at gameplay zoom, including shadows and moving parts. Commit only intended outputs and their import metadata.
