---
name: Codex story
about: 3D asset, rigging, animation, LOD or Blender pipeline
title: "[P2 · NN] [Codex] "
labels: ["agent:codex", "model:codex-astra", "effort:medium", "needs:mockup"]
---

Replace NN with the next sequence for the chosen priority.

## Routing
- **Agent:** Codex
- **Provider / Model:** `codex` / `gpt-6.3-astra` *(use `gpt-6.1-terra` for compact single meshes or shader presets)*
- **Effort:** `medium` (`reasoningEffort: medium`; use `high` for character rigs, multi-clip animations, or cinematics)
- **Mockup:** `required` (`needs:mockup` — remove or replace with `mockup:approved` for shader/LOD/review-only tickets)

## Scope

One asset or one change to an asset. Footprint in cells (1 cell = 1.47 m), pivot, `anim_` / `lamp_` / `emit_` names, materials, and the exact `assets/models/` export path. The runtime hookup is a separate Gemini or Claude story.

## Handoff contract

Post a handoff comment on the linked Claude/Gemini story with asset path, dimensions in cells, pivot, node/animation names, and a screenshot.

## Acceptance

At most 3 bullets. The mockup gate and the asset `check()` (GLB loads with its named nodes) always apply.

- [ ] Owner-approved mockup saved under `docs/art-direction/mockups/<issue>.png` before Blender work begins
- [ ] 

## Evidence

`visual`: Before and After, `seed=42 zooms=1.25,2.0 clean=both`, one region where the asset appears, plus the cost table (triangles, materials, draw calls via `tests/perf_report.tscn`). See [COLLABORATION.md](COLLABORATION.md#pull-request-images).
