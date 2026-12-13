# Planet Colony Survivor

Before planning or starting work, check the open GitHub issues in
[qdderuiter/planet-colony-survivor](https://github.com/qdderuiter/planet-colony-survivor/issues).
The backlog is already prioritized. Follow the priority and sequence in the
issue titles (P1 before P2 before P3, then lowest sequence number first).
Keep that order unless the user explicitly directs otherwise.

Read [COLLABORATION.md](COLLABORATION.md) first as the centralised base to evaluate every task, honor the 3-agent split (**Codex** for 3D/Blender/LODs/art shaders, **Claude** for core gameplay/simulation/docs/ticket refinement, **Gemini** for UI/HUD/menus/VFX/audio/catalogs/Godot visual hookups), and execute or delegate (`delegate_task`) using each ticket's explicit `## Routing` provider, model, and effort level.

Limit delegated subagents to **at most 1 active delegate per provider** at a time (`antigravity`, `claudeAgent`, `codex`) so each provider's ~4-hour rolling quota lasts; queue additional tickets for the same provider sequentially. When asked to implement a Codex ticket whose highest-priority ready issue carries `needs:mockup`, immediately start the Automatic Visual Mockup Gate (short brief + `image-generator`; see COLLABORATION.md) instead of skipping it or asking first.

**If you were delegated one specific ticket, skip the backlog scan above.** Read only that issue and the sections listed under "Delegated to one ticket?" in COLLABORATION.md. Never search inside `.agent-workspaces/` or `screenshots/`.

Run ALL local Blender renders, Godot imports, headless test runs, and screenshot captures through `powershell -NoProfile -File tools/local-compute.ps1` (60% CPU/RAM cap and single-job machine-wide lock) so parallel agent sessions never crash the owner's PC.

Every ticket PR must include a labeled before image and a labeled after image in its body. Follow the [shared image requirements](COLLABORATION.md#pull-request-images) before marking a PR ready or merging it.
