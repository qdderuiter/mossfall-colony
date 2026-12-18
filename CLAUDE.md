# Planet Colony Survivor technical notes

Follow [COLLABORATION.md](COLLABORATION.md) for dispatch, local commands and [PR evidence](COLLABORATION.md#pull-request-images). These notes cover GDScript and project-specific checks.

- Windows and Godot 4.7.2 are the current target. Use [README.md](README.md) to find the game design scope. `scenes/main.tscn` renders in 3D while gameplay runs in a hidden `Logic` Node2D. Keep pixel-to-metre conversion in `scripts/world/space.gd` so simulation and visuals agree. See [the 3D port plan](docs/plan-3d-port.md).
- Use typed variables, parameters, returns and signals. Use tabs, `PascalCase` class names, `snake_case` files and members, `_` for private helpers, and `UPPER_SNAKE` constants. Start scripts with class/extends and a `##` purpose comment. Use explicit types for values read from untyped Dictionaries because `:=` cannot infer them.
- Use shared sheet-size constants. If the sheet layout changes, check `Items`, `World`, `ColonistSprite`, `resource_sprite.gdshader`, `hud.gd`, and the sheet-size tests together so UVs and frames agree.
- Commit source `.uid` and `.import` metadata so Godot resolves resources consistently. Keep generated caches, exports, and raw Blender frames out of git. Preserve intended `project.godot` changes because the owner's editor can rewrite it.
- Use original art with smooth filtering. When reviewing captures, check grounding, scale, shadows, missing textures, and HUD readability. Update the README when controls, layout, or the art pipeline changes.
