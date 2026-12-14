# Plan: a cheaper, steadier ticket workflow

Owner's decision, 2026-12-14. Goal: keep quality high while spending fewer tokens and less time in the shared Godot slot. Rules live in [COLLABORATION.md](../COLLABORATION.md) and [CLAUDE.md](../CLAUDE.md); this page records why.

## What cost the most

On 2026-12-13 and 14, most fix rounds were process, not bugs:

- Missing evidence: extra regions or zooms (PRs #349, #354), a frame-rate comparison (PR #288).
- Review findings the author could not have known: unnamed numbers, a weak test (PR #348, three rounds).
- Merge conflicts in a few shared files: `tests/test_runner.gd`, `scripts/ui/hud.gd`, `README.md`, `tests/screenshot.gd` (PR #348 after #352).
- The full suite (about 8 minutes) ran for every PR and every re-review, and about 15 jobs queued for the one Godot slot.
- Reviews opened many images, which are among the most expensive things an agent reads.

## Changes

| # | Change | Where | Status |
|---|---|---|---|
| 1 | The runner fails on script errors and aborts, and the juice checks stop flaking | #353 | Ticket |
| 2 | Per-area test files; a PR runs its own areas plus a smoke test; full suite on `main` every 5 merges | #357, COLLABORATION.md "Review and auto-merge" | Ticket, rule in place |
| 3 | Evidence levels `logic`, `UI`, `visual`; one region for visual changes | COLLABORATION.md "Pull request images", CLAUDE.md checklist | In place |
| 4 | Story shape: one player result, at most 3 bullets, files listed, one test, an evidence level | COLLABORATION.md "Story shape", issue templates | In place |
| 5 | Rewrite large backlog stories: Haiku drafts splits from issue text, the coordinator checks batches of 10 | COLLABORATION.md "Story shape" | In progress |
| 6 | The coordinator fixes small review findings itself; tickets that share hot files run one at a time | COLLABORATION.md | In place |
| 7 | Coordinator on `claude-sonnet-5-5`; Opus only for planning | COLLABORATION.md, CLAUDE.md | In place |
| 8 | Screenshots batched: `zooms=1.25,2.0 clean=both` in one launch | `tests/screenshot.gd`, CLAUDE.md | In place |

## Order

1 before 2, because a smaller test run is only safe if a green result is real. Until #357 lands, authors still run the full suite, and reviewers rerun it only when `main` changed the PR's files.

## Trade-offs

- Running one area per PR can miss a break in another area. The full run on `main` every 5 merges catches it, with at most 5 suspects.
- One region per visual change can miss a region-specific problem. A ticket that changes a specific region names it.
- Small fixes by the coordinator spend coordinator tokens, but far fewer than a new author turn.
