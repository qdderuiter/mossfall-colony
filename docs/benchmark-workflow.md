# Workflow benchmark

Status: active. How to measure workflow changes.

Compares ticket throughput before and after the 2026-12-14 workflow change ([plan-workflow.md](plan-workflow.md)).

## How to measure

```
python tools/workflow_metrics.py --since <start> --until <end>
```

Use a 24-hour window in which agents were actively working, so it compares with the baseline. Append the output below as a new run, then fill in the comparison table. The script reads GitHub and the job log that `tools/local-compute.ps1` writes to `%LOCALAPPDATA%\planet-colony-survivor\compute-history.jsonl`.

## What to compare

| Metric | Baseline | Next run | Better when |
|---|---|---|---|
| Ticket PRs merged per 24 h | 27 | 67 | higher |
| Ticket PRs merged with no commit after opening | 14 of 27 (52%) | 3 of 67 (4%) | higher share |
| Commits after PR opened (total / per ticket PR) | 38 / 1.4 | 170 / 2.5 | lower |
| Open to merge, hours (median / p90) | 0.5 / 1.8 | 0.6 / 4.4 | lower |
| Lines changed per ticket PR (median) | 377 | 288 | lower (smaller stories) |
| Total lines merged in window (sum of ticket PR lines) | 12,122 | 56,428 (22,115 without #472 and #475) | context |
| Files changed per ticket PR (median) | 14 | 9 | lower |
| Full suite runs per merged ticket | not recorded | 1.8 (120 `tests` jobs / 67) | lower |
| Slot wait per job, minutes (median) | not recorded | 0 (general lane p90 0.4) | lower |
| Daily quota used per merged ticket (Gemini / Codex / Claude) | not recorded | not recorded (no figures supplied) | lower |

## Limits of the baseline

- **No compute log yet.** Queue waits were only observed: about 15 jobs queued at once around 05:00, and a full suite held the one slot for about 8 minutes.
- **No token or quota figures.** GitHub does not record them. For the next run, note each provider's "daily % left" at the start and end of the window.
- **Change requests are undercounted.** Most review verdicts were reported to the coordinator and not posted on the PR. "Commits after opening" is the better measure of rework.
- **Mixed work.** Smaller stories will raise the ticket count by itself, so read lines and files per ticket next to it. Total lines merged per 24 h is the sum of the Lines column.

## Run 0: baseline, old workflow

**Window** 2026-12-13T06:00Z to 2026-12-14T06:00Z

#### Pull requests

| Metric | Value |
|---|---|
| PRs merged | 43 |
| Ticket PRs (body links an issue with Closes #N) | 27 |
| Ticket PRs by agent | Claude 17, Codex 8, Gemini 2 |
| Open to merge, hours (median / p90) | 0.5 / 1.8 |
| Commits after the PR opened (median / total) | 0 / 38 |
| Ticket PRs merged with no commit after opening | 14 |
| Change requests posted on the PR (total) | 5 |
| Lines changed per ticket PR (median) | 377 |
| Files changed per ticket PR (median) | 14 |
| Images embedded per ticket PR (median) | 0 |

| PR | Agent | Hours open | Commits after opening | Lines | Images |
|---|---|---|---|---|---|
| #164 | Codex | 0.2 | 0 | 174 | 0 |
| #165 | Codex | 0.1 | 0 | 380 | 0 |
| #167 | Codex | 0.1 | 0 | 31 | 0 |
| #169 | Codex | 0.5 | 1 | 50 | 0 |
| #193 | Claude | 0.1 | 1 | 199 | 4 |
| #166 | Claude | 1.1 | 6 | 937 | 4 |
| #170 | Codex | 0.9 | 1 | 60 | 0 |
| #205 | Claude | 1.1 | 1 | 1292 | 0 |
| #206 | Claude | 1.2 | 2 | 860 | 0 |
| #208 | Claude | 1.0 | 3 | 550 | 0 |
| #209 | Claude | 0.9 | 4 | 741 | 0 |
| #207 | Claude | 1.2 | 4 | 645 | 0 |
| #270 | Claude | 0.1 | 0 | 284 | 6 |
| #271 | Codex | 0.1 | 0 | 196 | 24 |
| #274 | Claude | 0.1 | 0 | 191 | 0 |
| #273 | Claude | 1.3 | 0 | 299 | 0 |
| #279 | Claude | 0.1 | 0 | 416 | 4 |
| #275 | Claude | 1.8 | 1 | 377 | 4 |
| #342 | Gemini | 0.0 | 0 | 137 | 10 |
| #344 | Gemini | 0.1 | 0 | 1032 | 6 |
| #347 | Claude | 0.3 | 0 | 407 | 7 |
| #345 | Claude | 1.6 | 2 | 287 | 5 |
| #346 | Claude | 2.3 | 3 | 238 | 3 |
| #171 | Codex | 15.8 | 9 | 97 | 0 |
| #350 | Codex | 0.6 | 0 | 1131 | 0 |
| #352 | Claude | 0.0 | 0 | 588 | 6 |
| #355 | Claude | 0.0 | 0 | 523 | 13 |

#### Godot and Blender slot

No compute history at `C:\Users\Quinten\AppData\Local\planet-colony-survivor\compute-history.jsonl` (local-compute.ps1 logs jobs from 2026-12-14 on).

## Run 1: new workflow

**Window** 2026-12-20T05:00Z to 2026-12-21T05:00Z

#### Pull requests

| Metric | Value |
|---|---|
| PRs merged | 78 |
| Ticket PRs (body links an issue with Closes #N) | 67 |
| Ticket PRs by agent | Claude 22, Codex 10, Gemini 35 |
| Open to merge, hours (median / p90) | 0.6 / 4.4 |
| Commits after the PR opened (median / total) | 2 / 170 |
| Ticket PRs merged with no commit after opening | 3 |
| Change requests posted on the PR (total) | 56 |
| Lines changed per ticket PR (median) | 288 |
| Files changed per ticket PR (median) | 9 |
| Images embedded per ticket PR (median) | 0 |

| PR | Agent | Hours open | Commits after opening | Lines | Images |
|---|---|---|---|---|---|
| #459 | Codex | 4.4 | 5 | 117 | 1 |
| #467 | Codex | 0.6 | 1 | 136 | 18 |
| #468 | Claude | 1.2 | 3 | 388 | 10 |
| #469 | Claude | 1.1 | 4 | 425 | 3 |
| #471 | Claude | 0.2 | 0 | 184 | 0 |
| #466 | Codex | 2.4 | 3 | 564 | 3 |
| #473 | Codex | 0.9 | 3 | 530 | 15 |
| #472 | Claude | 1.5 | 3 | 15335 | 0 |
| #474 | Codex | 0.1 | 1 | 106 | 5 |
| #477 | Codex | 0.1 | 1 | 442 | 1 |
| #475 | Codex | 0.2 | 1 | 18978 | 2 |
| #479 | Claude | 0.6 | 2 | 836 | 4 |
| #481 | Claude | 0.6 | 2 | 181 | 0 |
| #484 | Claude | 0.3 | 2 | 82 | 0 |
| #485 | Claude | 0.6 | 1 | 456 | 0 |
| #488 | Claude | 0.3 | 0 | 543 | 0 |
| #489 | Codex | 1.3 | 5 | 297 | 7 |
| #406 | Gemini | 28.0 | 3 | 84 | 0 |
| #494 | Gemini | 0.8 | 3 | 188 | 0 |
| #492 | Claude | 1.0 | 1 | 573 | 9 |
| #500 | Gemini | 0.4 | 3 | 93 | 0 |
| #408 | Gemini | 28.9 | 3 | 146 | 0 |
| #499 | Gemini | 2.3 | 3 | 556 | 0 |
| #502 | Gemini | 2.5 | 1 | 4 | 0 |
| #503 | Gemini | 2.2 | 1 | 134 | 0 |
| #501 | Gemini | 2.7 | 2 | 36 | 0 |
| #493 | Gemini | 3.8 | 4 | 189 | 2 |
| #405 | Gemini | 31.3 | 9 | 604 | 0 |
| #505 | Gemini | 0.2 | 2 | 501 | 4 |
| #504 | Gemini | 1.2 | 5 | 400 | 2 |
| #507 | Gemini | 0.2 | 2 | 161 | 0 |
| #508 | Claude | 0.3 | 2 | 299 | 2 |
| #510 | Gemini | 0.1 | 1 | 170 | 0 |
| #509 | Gemini | 0.3 | 2 | 137 | 8 |
| #511 | Gemini | 0.2 | 2 | 445 | 2 |
| #512 | Gemini | 0.2 | 1 | 177 | 2 |
| #515 | Gemini | 0.1 | 0 | 185 | 0 |
| #513 | Gemini | 0.3 | 2 | 174 | 8 |
| #524 | Claude | 0.3 | 2 | 716 | 6 |
| #530 | Claude | 0.7 | 1 | 1274 | 10 |
| #412 | Gemini | 34.3 | 3 | 329 | 0 |
| #491 | Claude | 7.1 | 3 | 529 | 0 |
| #534 | Gemini | 0.2 | 2 | 42 | 2 |
| #397 | Gemini | 34.8 | 3 | 1217 | 0 |
| #514 | Claude | 2.7 | 9 | 245 | 4 |
| #535 | Gemini | 0.3 | 2 | 124 | 0 |
| #533 | Claude | 0.7 | 4 | 163 | 0 |
| #537 | Gemini | 0.4 | 1 | 61 | 0 |
| #539 | Gemini | 0.2 | 1 | 319 | 0 |
| #540 | Claude | 0.4 | 1 | 22 | 0 |
| #516 | Gemini | 3.2 | 3 | 288 | 2 |
| #536 | Gemini | 1.1 | 3 | 770 | 0 |
| #541 | Claude | 1.1 | 5 | 320 | 0 |
| #542 | Claude | 0.4 | 3 | 353 | 0 |
| #543 | Gemini | 0.5 | 3 | 575 | 0 |
| #544 | Claude | 0.9 | 3 | 317 | 0 |
| #545 | Gemini | 0.3 | 2 | 260 | 0 |
| #532 | Codex | 3.6 | 5 | 110 | 0 |
| #546 | Gemini | 0.3 | 2 | 219 | 0 |
| #548 | Gemini | 0.2 | 1 | 143 | 0 |
| #547 | Gemini | 0.6 | 4 | 884 | 0 |
| #549 | Gemini | 0.5 | 3 | 136 | 0 |
| #553 | Gemini | 0.3 | 1 | 910 | 4 |
| #551 | Claude | 0.6 | 3 | 377 | 4 |
| #556 | Codex | 0.6 | 3 | 180 | 0 |
| #554 | Gemini | 0.8 | 2 | 272 | 0 |
| #550 | Claude | 1.2 | 3 | 417 | 15 |

#### Godot and Blender slot

| Jobs | Count | Run minutes (total) | Wait minutes (median / p90) |
|---|---|---|---|
| Godot_v4.8-stable_win64 | 3 | 0 | 0 / 0 |
| Godot_v4.8-stable_win64_console | 465 | 452 | 0 / 0.6 |
| blender | 25 | 8 | 0 / 0.7 |
| import | 14 | 14 | 0.0 / 1.4 |
| powershell | 8 | 3 | 0.5 / 3.7 |
| screenshot | 47 | 14 | 0 / 0 |
| tests | 120 | 329 | 0.0 / 0 |

| Lane | Count | Run minutes (total) | Wait minutes (median / p90) |
|---|---|---|---|
| exclusive | 68 | 25.7 | 0.0 / 2.7 |
| fast | 40 | 25.7 | 0.0 / 1.2 |
| general | 574 | 768.2 | 0.0 / 0.4 |

Slot timeouts (exit 75): 0. Killed jobs (exit 124/137): 2.


#### Notes on run 1

- **Window** chosen as the 24 hours since 2026-12-14T12:00Z with the most merged ticket PRs (67; the optimum started 05:36Z, rounded to 05:00Z).
- **Total lines** are the sum of the Lines column. #472 (15,335) and #475 (18,978) look generated or asset-heavy, so the median is the fairer size figure.
- **Commits after opening** rose, but 56 change requests were posted on PRs, so more review feedback is now visible than in run 0. The two are not directly comparable.
- **Quota and tokens** are not recorded: no provider "daily % left" figures were supplied.
- **Agent mix** changed: run 0 had Claude 17, Codex 8, Gemini 2; run 1 had Claude 22, Codex 10, Gemini 35. Gemini PRs are smaller, which lowers the medians.
- **Slot figures** come from the compute log, which did not exist for run 0, so there is no baseline for them.
