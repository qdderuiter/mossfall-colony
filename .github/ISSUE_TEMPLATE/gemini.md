---
name: Gemini story
about: UI, HUD, menus, settings, VFX juice, audio, catalogs or Godot visual runtime
title: "[P2 · NN] [Gemini] "
labels: ["agent:gemini", "model:gemini-carbon", "effort:medium"]
---

Replace NN with the next sequence for the chosen priority.

## Routing
- **Agent:** Gemini
- **Provider / Model:** `antigravity` / `gemini-4-carbon` *(use `gemini-4-hydrogen` for small HUD chips/catalogs/tags, or `gemini-4-neon` for complex visual/shader tuning or spatial UI)*
- **Effort:** `medium` (`thought_level: medium`)

## Player outcome

## Files and dependencies

List exact `scripts/ui/`, `scripts/audio/`, `scripts/world/`, or `scenes/` paths and any linked Codex/Claude tickets.

## Acceptance

- [ ] Concrete UI/visual/audio behavior verified at 1600x900 (and 1280x720 for menus/HUD)
- [ ] Headless tests pass via `powershell -NoProfile -File tools/local-compute.ps1 -Label "#NN tests" -Exe godot -ArgList "--headless --path . res://tests/test_runner.tscn --fixed-fps 60"` (exit code 0) with a `check()` per testable bullet
- [ ] PR body and linked issue embed labelled Before and After images per [COLLABORATION.md](COLLABORATION.md#pull-request-images)
