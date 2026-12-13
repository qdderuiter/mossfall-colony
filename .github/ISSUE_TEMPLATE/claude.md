---
name: Claude story
about: Core gameplay, simulation, AI, logistics or save/load
title: "[P2 · NN] [Claude] "
labels: ["agent:claude", "model:claude-sonnet", "effort:medium"]
---

Replace NN with the next sequence for the chosen priority.

## Routing
- **Agent:** Claude
- **Provider / Model:** `antigravity` / `claude-sonnet-5-5` *(fallback: `claudeAgent` / `claude-sonnet-5-5`; use `claude-opus-5-5` for cross-cutting architecture or `claudeAgent` / `claude-haiku-5-5` for small Tier 1 loops)*
- **Effort:** `medium` (`thought_level: medium` / `effort: medium`)

## Player outcome

## Files and dependencies

List exact `scripts/` and `tests/` paths, plus any linked Codex/Gemini tickets.

## Acceptance

- [ ] Concrete gameplay/state invariants verified by headless `check()` in `tests/test_runner.gd`
- [ ] Headless tests pass via `powershell -NoProfile -File tools/local-compute.ps1 -Label "#NN tests" -Exe godot -ArgList "--headless --path . res://tests/test_runner.tscn --fixed-fps 60"` (exit code 0)
- [ ] PR body and linked issue embed labelled Before and After images per [COLLABORATION.md](COLLABORATION.md#pull-request-images)
