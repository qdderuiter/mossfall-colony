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

One asset or one change to an asset. Follow the house style anchor and modeling rules in [docs/art-direction/README.md](https://github.com/qdderuiter/planet-colony-survivor/blob/main/docs/art-direction/README.md). The runtime hookup is a separate Gemini or Claude story.

- **Footprint & pivot:** `<W×D>` cells (`1 cell = 1.47 m`), height `<H>` m, grounded at `Z = 0`, front `-Y` (exports `+Z`), footprint-centered pivot unless specified.
- **Silhouette (base / body / crown):** primary mass, secondary framing (plinth, collars, recessed bays), and top-view readable crown feature.
- **Details & seams (`>= 0.04 m`):** chunky vents/louvers/rails/conduits readable at `zooms=1.25,2.0`; separate adjacent `IVORY` parts with `CHARCOAL`/`BRUSHED` collars or recesses.
- **Materials (60 / 30 / 10):** map part groups via `Kit.finish()` (`IVORY`, `CHARCOAL`, `BRUSHED`, `ORANGE`, `CYAN`); note any exception (`GLASS`, `AMBER`, `RUBBER`, `WOOD`).
- **Node hooks & export path:** exact `anim_` / `lamp_` / `emit_` names (`snake_case`), `assets/models/...` output path, and sibling asset for `tests/perf_report.tscn` cost comparison.

## Mockup brief

For `needs:mockup` tickets, send `image-generator` (Nano Banana) a brief built from the **Nano Banana mockup brief template** in [docs/art-direction/README.md](https://github.com/qdderuiter/planet-colony-survivor/blob/main/docs/art-direction/README.md#nano-banana-mockup-brief-template) with `docs/art-direction/reference.png` attached (clean 3D Blender-style render, no ink outlines, plain light-grey background, front-3/4 + side/rear + scale check).

<!-- Paste the ticket's filled brief here, or write "N/A (shader/LOD/review-only)" -->

## Handoff contract

Post a handoff comment on the linked Claude/Gemini story with asset path, dimensions in cells, pivot, node/animation names, and a screenshot.

## Acceptance

At most 3 bullets. The mockup gate and the asset `check()` (GLB loads with its named nodes) always apply.

- [ ] Owner-approved mockup saved under `docs/art-direction/mockups/<issue>.png` before Blender work begins
- [ ] 

## Evidence

`visual`: focused Before and After close-up of the asset at `seed=42`, one zoom, in one region where it appears, plus the cost table (triangles, materials, draw calls via `tests/perf_report.tscn`). See [COLLABORATION.md](https://github.com/qdderuiter/planet-colony-survivor/blob/main/COLLABORATION.md#pull-request-images).
