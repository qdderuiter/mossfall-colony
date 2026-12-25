# usage: table.py <output of bench_areas.py>
# Per side: the median and range of the test time, the process time and the time in boot gaps, then per area the
# median seconds per side, and per kind of boot the median gap over all runs of a side.
import re, sys
from statistics import median

runs = []
for line in open(sys.argv[1], encoding="utf-8", errors="replace"):
    m = re.search(r"run (\d+) (head|base) start=(\S+) rc=(\d+) tests=([\d.]+) s process=([\d.]+) s ok=(\d+) FAIL=(\d+) boots=(\d+) boot_time=([\d.]+) s \| (.*) \| (.*)", line)
    if m:
        runs.append({"i": int(m[1]), "side": m[2], "start": m[3], "rc": int(m[4]), "tests": float(m[5]), "process": float(m[6]),
                     "ok": int(m[7]), "fail": int(m[8]), "boots": int(m[9]), "boot_time": float(m[10]),
                     "kinds": {k: (int(n), float(md), float(s)) for n, k, md, s in re.findall(r"(\d+) x \[([^\]]*)\] median ([\d.]+) s sum ([\d.]+) s", m[11])},
                     "areas": {a: float(s) for a, s in re.findall(r"(\w+)=([\d.]+)", m[12])}})
print("| Run | Side | Start | Tests s | Process s | Boots | In boot gaps s | ok lines | FAIL lines |\n| --- | --- | --- | --- | --- | --- | --- | --- | --- |")
for r in runs:
    print("| %(i)d | %(side)s | %(start)s | %(tests).1f | %(process).1f | %(boots)d | %(boot_time).1f | %(ok)d | %(fail)d |" % r)
spread = lambda values: "%.1f (%.1f to %.1f)" % (median(values), min(values), max(values))
print()
for side in ("base", "head"):
    mine = [r for r in runs if r["side"] == side]
    print("%s, %d runs: tests %s s, process %s s, boot gaps %s s" % (side, len(mine), spread([r["tests"] for r in mine]),
          spread([r["process"] for r in mine]), spread([r["boot_time"] for r in mine])))
    for kind in sorted({k for r in mine for k in r["kinds"]}):
        per_run = [r["kinds"][kind] for r in mine if kind in r["kinds"]]
        print("   boots of [%s]: %d a run, median gap %.3f s (run medians %.3f to %.3f), %.1f s a run"
              % (kind, per_run[0][0], median(p[1] for p in per_run), min(p[1] for p in per_run), max(p[1] for p in per_run), median(p[2] for p in per_run)))
print("\n| Area | Base median s | Head median s |\n| --- | --- | --- |")
for area in runs[0]["areas"]:
    print("| %s | %.1f | %.1f |" % (area, *(median(r["areas"][area] for r in runs if r["side"] == side) for side in ("base", "head"))))
