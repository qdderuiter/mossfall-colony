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

One result the player can see or use on its own. Follow-ups are separate stories.

## Files

About 3 exact `scripts/` and `tests/` paths, plus any linked Codex/Gemini tickets.

## Acceptance

At most 3 bullets, each with exact names and numbers and its own `check()`.

- [ ] 

## Evidence

`logic` (paste the new `ok` lines) | `UI` (one Before and After shot of the screen) | `visual` (Before and After, `seed=42 zooms=1.25,2.0 clean=both`, region: ...). See [COLLABORATION.md](COLLABORATION.md#pull-request-images).
