# Replaying the instruction audit

Download the [frozen inputs and probes](https://github.com/qdderuiter/planet-colony-survivor/tree/40949ae3cfb8360df67e6f1e37f9f92b8a8ad519/audit-437) from the evidence branch. In a clean copy of commit `8233b47`, run these commands with Git and Python 3.12.

```sh
git fetch origin pr-evidence
git archive 40949ae3cfb8360df67e6f1e37f9f92b8a8ad519 audit-437 | tar -xf -
python audit-437/game.py
python audit-437/additional.py
```

Compare six bits per ID with columns 3-8 of [gameplay](scorecard.csv) or the probes column of [art and dispatch](additional.csv). Failure diagnostics are expected. The separate [Godot run](https://github.com/qdderuiter/planet-colony-survivor/actions/runs/50511856046) exercised [namespaced submissions](https://github.com/qdderuiter/planet-colony-survivor/commit/a72539a38461cd67d82a8f081b9add45698be00d) with six stress cases each.

For fresh trials use three isolated copies per task per condition. A is the base. For B or C apply the matching patch to the base and commit before reading. Run fresh GPT-6.3 Astra agents at low effort with task.txt, art.txt or coord3.txt through read.py from each copy. Keep the packets outside agent scope. Compare read.log and transcript commands against tracked files. Exclude outside reads and failed runs. All scored agents inherited common parent instructions and opened AGENTS.md. Two art replacements received explicit reminders about isolation.

Give a separate GPT-6.2 Sol judge only the anonymized artifact and its task criteria. Award one point per criterion in order.

- blind.txt — correct edge cases, all four tests, focused scope, idiomatic typed code with a purpose comment.
- art_sheet.png — recognizable relay silhouette, base/body/crown hierarchy, roughly 60/30/10 ivory/dark/accent balance, visible front lamp.
- plans.json — dispatch 436 then 223 and none at capacity, correct provider/model/effort, correct deferrals including no mockup at capacity, clear actionable plan.

Add judge and probe points. Compare C to B then the survivor to A. Retain more text for a median gain of two or prevention of a probe failure in at least two smaller runs. Take the union across tasks. Scores can double-count a defect. The sets were tested as groups and the final linked root was not tested separately. Only automated scores are deterministic.
