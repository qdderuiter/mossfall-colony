# usage: bench_areas.py <godot> <head worktree> <base worktree> <areas> <out folder> [pairs]
# Runs the test areas on both checkouts in turn (head base base head ...), stamps every log line with the time it
# arrived, and prints per run: the test time (first area line to ALL PASSED), the boots by kind with their median gap
# (the time from the log line before a boot to its `World seed:` line), and the count of ok and FAIL lines.
import os, re, subprocess, sys, tempfile, time
from pathlib import Path
from statistics import median

godot, head, base, areas, out = sys.argv[1:6]
pairs = int(sys.argv[6]) if len(sys.argv) > 6 else 5
trees = {"head": head, "base": base}
order = [side for i in range(pairs) for side in (("head", "base") if i % 2 == 0 else ("base", "head"))]
Path(out).mkdir(parents=True, exist_ok=True)


def run(i: int, side: str) -> None:
    with tempfile.TemporaryDirectory() as user:
        began = time.perf_counter()
        clock = time.strftime("%H:%M:%S")
        p = subprocess.Popen([godot, "--headless", "--path", trees[side], "--fixed-fps", "60",
                              "res://tests/test_runner.tscn", "--", "area=" + areas],
                             env=dict(os.environ, APPDATA=user), stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                             text=True, encoding="utf-8", errors="replace")
        lines = [(time.perf_counter() - began, line.rstrip("\n")) for line in p.stdout]
        p.wait()
    Path(out, "run%d-%s.log" % (i, side)).write_text("".join("%9.3f %s\n" % l for l in lines), encoding="utf-8")
    first = next((n for n, l in enumerate(lines) if re.match(r"\[1/\d+\] ", l[1])), None)
    last = next((n for n, l in enumerate(lines) if "ALL PASSED" in l[1]), None)
    if first is None or last is None:
        print("run %d %s rc=%d: no area line or no ALL PASSED" % (i, side, p.returncode), flush=True)
        return
    kinds: dict[str, list[float]] = {}
    for n in range(first, last):
        if lines[n][1].startswith("World seed:"):
            after = lines[n + 1][1]
            kind = after[len("Built only: "):] if after.startswith("Built only: ") else "all"
            kinds.setdefault(kind, []).append(lines[n][0] - lines[n - 1][0])
    at = [(l[1].split()[-1], l[0]) for l in lines[first:last] if re.match(r"\[\d+/\d+\] ", l[1])] + [("", lines[last][0])]
    per_area = " ".join("%s=%.1f" % (a, u - t) for (a, t), (_, u) in zip(at, at[1:]))
    boots = "; ".join("%d x [%s] median %.3f s sum %.1f s" % (len(g), k, median(g), sum(g)) for k, g in sorted(kinds.items()))
    print("run %d %s start=%s rc=%d tests=%.1f s process=%.1f s ok=%d FAIL=%d boots=%d boot_time=%.1f s | %s | %s"
          % (i, side, clock, p.returncode, lines[last][0] - lines[first][0], lines[-1][0],
             sum(1 for l in lines if l[1].lstrip().startswith("ok ")), sum(1 for l in lines if "FAIL " in l[1]),
             sum(map(len, kinds.values())), sum(map(sum, kinds.values())), boots, per_area), flush=True)


for i, side in enumerate(order):
    run(i, side)
