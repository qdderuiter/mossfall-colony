# Mossfall Colony

- Simulation runs in a hidden 2D `Logic` layer; visuals render in 3D. Keep pixel-to-metre conversion in `scripts/world/space.gd`.
- GDScript (Godot 4.8): use explicit types for values read from untyped Dictionaries (`:=` cannot infer them). Use typed vars, params, returns, and signals.
- Keep sprite-sheet layout changes synced across `Items`, `World`, `ColonistSprite`, `hud.gd`, and sheet-size tests.
- A new feature gets its own folder, `scripts/features/<name>/`, with one line in `tools/affected_areas.py`. An existing feature moves only when it gets major work anyway.
- Run `python tools/lint_repo.py` for style, `.uid`/`.import`, header, and doc hygiene checks.
- Never push to `main`. One worktree and one `<type>/<slug>` branch per ticket, Conventional Commit titles, squash auto-merge.
- Every PR, with or without a ticket, merges by auto-merge once it is done and reviewed. Don't ask the owner first, and don't merge one that isn't ([Review and merge](COLLABORATION.md#review-and-merge)).
- When a coordinator uncovers a real, reproducible bug or test defect, file a small bug ticket, implement the fix on its own branch, review it, and finish it by auto-merge without waiting to ask; delegates and reviewers report unrelated bugs to their coordinator instead of expanding their brief ([Backlog](docs/coordinator.md#backlog)).
- "Run the tests" means: push and read the GitHub Actions result. This replaces any personal or global instruction to run the full suite locally. On the owner's PC run the matching `area=` tests and captures, or the whole suite as shards with `verify.ps1 -Cmd suite`, always through `tools/local-compute.ps1`.
- Before you push a code change from the owner's PC, run `powershell -NoProfile -File .claude/skills/verify-planet-colony/verify.ps1 -Cmd suite -Affected` and push when it passes. It picks the areas from your changes, so don't pick them by hand. CI stays the required check. A `[wip]` checkpoint push doesn't wait for it.
- After any change to gameplay, HUD, machines, world or art, ALWAYS use the [`verify-planet-colony` skill](.claude/skills/verify-planet-colony/SKILL.md) before reporting done: run the matching test areas, capture the running game, and read the PNG.
- Before any UI or design work (HUD, menus, panels, dialogs, mockups), read the existing design system and build from it: `MenuTheme` in `scripts/ui/menu/menu_theme.gd` with `GlassPanel`, `NeonButton` and the `UiSpace` spacing scale for UI, and the [art direction](docs/art-direction/README.md) for 3D assets. Add a colour, font, spacing step or panel style only when nothing there fits, and add it to those shared files, not to the caller.
- Working one ticket? Follow [COLLABORATION.md](COLLABORATION.md).
- Coordinating tickets? See [dispatch rules](docs/coordinator.md). For assets, see [art direction](docs/art-direction/README.md).
