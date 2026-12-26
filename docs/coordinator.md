# Coordinator guide

Status: active. For the session that dispatches tickets, spends quota, and starts reviewers. Agents working one ticket don't need this page; they follow [COLLABORATION.md](../COLLABORATION.md). The reasons behind these rules are in [plan-workflow.md](plan-workflow.md).

## Dispatch order

Work through **active milestone tickets first** (currently `MVP — Playable Colony & Mood`), then the remaining ready tickets in P1, P2, P3 order and numeric sequence. Skip trackers, blocked tickets, and existing claims. The owner can override routing or priority.

## Open-PR cap

Keep **at most 4 open PRs**, not counting the bot's `chore/changelog` and draft mockups that wait on the owner. At 4, start nothing new: review, fix, or merge first. Fewer open PRs means fewer hot-file conflicts.

## Merging

- Branches don't have to be up to date with `main`, so approved PRs merge as soon as their own checks pass. Don't press "Update branch" on a PR that has no conflict.
- Two PRs that pass alone can still break `main` together. Every merge runs all tiers on `main`: **if that run is red, turn off auto-merge on the open PRs and fix or revert first.** A red run opens an issue labelled `main-red`, or comments on the open one, with the failed jobs and the suspects: the merges since the last green run. Close it when `main` is green again.

## Routing and delegation (T3 Code)

- **Current routing (owner, 2026-12-22):** Claude takes everything except 3D model and animation tickets, which stay on Codex, and mockup images, which stay on Gemini. Claude tickets run on `claudeAgent`: `claude-sonnet-5-6` by default; `claude-opus-5-6` for cross-cutting work, performance, netcode and bugs with an unknown cause; `claude-fable-5-2` only for the hardest multiplayer work (Steam invites, unexplained desyncs). Every ticket names its model and effort: `medium` by default, `high` for hard Opus work, Fable and fiddly Sonnet work. After two failed attempts, a Sonnet ticket switches to Opus instead of only raising effort.
- **GitHub milestone and labels (`agent:*`, `model:*`, `effort:*`) are the single source of truth for dispatch.** The issue's `## Routing` block repeats them. Model names live in the labels and the [issue templates](../.github/ISSUE_TEMPLATE); this page names only defaults.
- **Codex assets: the cheapest model that meets the reference.** Use `gpt-6.1-terra` for single meshes and shaders, and `gpt-6.3-astra` only for rigs, multi-clip animation, or cinematics. The first version matches silhouette, palette, and scale; detail passes are separate tickets.
- Execute directly when the current session matches the routing. Otherwise call `orchestrator_capabilities` before the first `delegate_task`, use `isolation: "worktree"`, and pass only the issue, files, acceptance checks, and evidence level. Use `thought_level` on Antigravity, `effort` on Direct Claude, and `reasoningEffort` on Codex. Changing the coordinator's model replays its history and costs quota.
- Run **up to three active `claudeAgent` delegates** (owner on Claude Max, 2026-12-23) and **two each** on `antigravity` and `codex`. These caps cover the whole PC, not each coordinator: before you dispatch, count the active delegates of every coordinator thread with `t3_thread_list` (`allProjects: true`, `includeSubagents: true`). A fix round sent to a finished author takes a slot too. As rolling or weekly quota runs low, finish open PRs first, and resume the same model after reset.
- **Hot-file serialization (across all providers):** run tickets that touch the same hot file one at a time: `scripts/ui/hud.gd` (only tickets that change what it still draws itself, such as world tags, toasts, inventory bars or the pause and weather chips; a panel with its own `HUD_PANEL` row does not count), `scripts/main.gd`, `tests/screenshot.gd`, and shared core files when they overlap (`items.gd`, `recipes.gd`, `player.gd`, `stopgap_views.gd`). Authors list expected touched files in their claim comment.
- **Codex mockup gate (active milestone only):** if the highest-priority ready Codex ticket in the active milestone has `needs:mockup` or an unchecked Nano Banana box, start its gate immediately. Run stages 1 and 2 of the [mockup flow](art-direction/mockup-flow.md): write `spec.md`, get the five views from one `image-generator` (Nano Banana) conversation using the [brief template](art-direction/README.md#nano-banana-mockup-brief-template) with the [art reference](art-direction/reference.png) attached, check each view before the next, show the owner the set, save it under `docs/art-direction/mockups/<issue>/`, switch to `mockup:approved`, then dispatch.

## Coordinator model choices

- Coordinate on Direct Claude Sonnet 5.6 at medium. Use Opus 5.6 for planning or workflow changes, including turning playtest notes into small stories.
- Let events wake you: watch the PRs you are merging and wait for delegate notifications. Keep one 30-minute queue check as a backup, not a short polling loop.
- Use Haiku 5.5 only for summaries, file searches and log reading. For a second opinion on a shared contract, ask Opus 5.6 at medium.
- Check both rolling and weekly limits before starting a ticket.
- **Handoff is automatic for Claude threads in T3 Code.** At a natural break after about 190k context, or after the current step from 230k, a hook on the owner's PC tells the thread to write a handoff file in `~/.claude/handoffs/`, continue in a fresh thread and settle itself. Follow the hook's steps. Don't commit handoff files; the next thread deletes the file after reading it. Delegates don't hand off.
- Threads the hook doesn't cover (Codex, Gemini) hand off by hand at a clean checkpoint around 190k–230k, with the same kind of file in the same folder.
- A ticket's handoff records issue, branch, SHA, routing, passing commands, remaining checks, next step and gotchas. A coordinator's also lists open PRs, watched PRs, paused tickets and owner decisions. Wait for active delegates to finish first, because they report only to the thread that started them.

## Review dispatch

- Start one reviewer per PR as soon as it is ready, without waiting for CI: `claudeAgent` / `claude-sonnet-5-6` at low, `isolation: "worktree"`. Put the [blocking rules](../COLLABORATION.md#review-and-merge) in the brief. Tell it to `git fetch` and read the rules from `origin/main`, to check the PR head with `gh pr view <N> --json headRefOid` (not the author's report), and to post its verdict as a PR comment whose first line is `APPROVED @ <head sha>` or `CHANGES NEEDED`. A new author commit needs a fresh reviewer at the new head; a merge from `main` does not.
- A PR that changes the save format, co-op networking or the release pipeline also gets a second reviewer on `claude-opus-5-6` at medium, with the same blocking rules. Enable auto-merge only after both approve.
- Fix PR text yourself; it needs no new review. A small code or docs fix (a comment, a string, an unnamed number) is also yours, followed by a fresh review of that commit only. Larger fixes go back to the author.

## Backlog

- **Auto-discovered bugs (owner, 2026-12-26):** When a coordinator uncovers a real, reproducible bug or test-isolation defect (including an unrelated CI failure), do not wait to ask the owner (delegates and reviewers stay within their brief and report unrelated bugs back to the coordinator):
  1. Check open issues for duplicates, then file a small bug ticket from the matching [issue template](../.github/ISSUE_TEMPLATE) (`bug`, routing labels, exact files, ≤3 acceptance checks).
  2. Dispatch the fix on its own `fix/<issue>-<slug>` branch and worktree following normal [dispatch order](#dispatch-order), provider delegate caps, and the 4-open-PR cap (ask the owner first only when the fix requires a product or design decision).
  3. Finish it through the normal loop: verify locally with `verify.ps1 -Cmd suite -Affected`, open the PR with `Closes #<N>` and evidence, follow [Review dispatch](#review-dispatch) (including second approval for save-format, co-op networking, and release-pipeline changes), enable squash auto-merge, and remove `status:review` and worktrees after merge.
- When an owner question implies a nontrivial feature or change (not a clear bug), offer to draft a ticket from the matching [issue template](../.github/ISSUE_TEMPLATE). Check priority, dependencies, routing and existing issues for duplicates before posting.
- **Oversized stories:** have Haiku draft small children from the issue text, check that each stands alone, post each with `Split from #N`, then close the parent with the links.
- Keep issue titles, routing labels and trackers #97 and #183 in sync. For a routing overview, run `python tools/routing_manifest.py` (prints a Markdown table from live issues); it is not committed, so it can't go stale.

## Housekeeping

- **After each merge, remove that PR's worktrees:** the author's and every reviewer's. Run `git worktree remove <path>` without `--force`; if it refuses, leave it. The daily run below tells regenerated `.import` files from someone's changes.
- Once a day, run `powershell -NoProfile -File tools/prune-worktrees.ps1` to list what was missed (idle for 24 hours, clean, and merged or closed, review checkouts included), then add `-Apply` to remove them. Each worktree keeps its own `.godot` import cache, so stale ones cost disk space and slow searches.
- Keep the owner's main checkout on `main` for playtesting; don't run agent work there.
