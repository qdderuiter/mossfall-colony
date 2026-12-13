---
name: Codex story
about: 3D asset, rigging, animation, LOD or Blender pipeline
title: "[P2 · NN] [Codex] "
labels: ["agent:codex", "model:codex-astra", "effort:medium"]
---

Replace NN with the next sequence for the chosen priority.

## Routing
- **Agent:** Codex
- **Provider / Model:** `codex` / `gpt-6.3-astra` *(use `gpt-6.1-terra` for compact single meshes or shader presets)*
- **Effort:** `medium` (`reasoningEffort: medium`; use `high` for character rigs, multi-clip animations, or cinematics)

## Scope

Include footprint in cells (1 cell = 1.47 m), pivot, `anim_` / `lamp_` / `emit_` names, materials, and exact `assets/models/` export paths.

## Handoff contract

Post a handoff comment on the linked Claude/Gemini story with asset path, dimensions in cells, pivot, node/animation names, and a screenshot.

## Acceptance

- [ ] Assets exported via `tools/local-compute.ps1` and `.import` files committed
- [ ] Headless tests pass (`tests/test_runner.tscn`, exit code 0) with a `check()` asserting asset/node presence
- [ ] Cost table (triangles, materials, draw calls via `tests/perf_report.tscn`) and labelled Before and After images embedded in the PR per [COLLABORATION.md](COLLABORATION.md#pull-request-images)
