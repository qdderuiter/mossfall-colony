# usage: table.py bench.txt : medians, ranges and the boot step table
import re, sys
from statistics import mean, median
runs, name = {}, None
for l in open(sys.argv[1], encoding="utf-8", errors="replace"):
    if l.startswith("## "): name = re.match(r"## (.*?(?:base|head))", l)[1]; runs[name] = {"boot": [], "steps": {}, "n": 0}
    elif name and l.startswith("BOOT "): runs[name]["boot"].append(float(l.split()[2]))
    elif name and (m := re.match(r"Boot step: ([\d.]+) s  (.*)", l)):
        if len(runs[name]["boot"]) > 0: runs[name]["steps"].setdefault(m[2].strip(), []).append(float(m[1]))
for side in ("base", "head"):
    rep = []
    for n, r in runs.items():
        if n.endswith(side) and not n.startswith("steps"):
            rep += r["boot"][1:]; print(n, "first %.2f" % r["boot"][0], "repeat", " ".join("%.3f" % b for b in r["boot"][1:]), "median %.3f" % median(r["boot"][1:]))
    if rep: print(side, len(rep), "median %.3f range %.3f to %.3f" % (median(rep), min(rep), max(rep)))
b, h = (next(r for n, r in runs.items() if n.startswith("steps") and n.endswith(s)) for s in ("base", "head"))
B, H = (sum(map(sum, r["steps"].values())) / 5 for r in (b, h))
print("counts", {len(v) for v in b["steps"].values()}, {len(v) for v in h["steps"].values()}, "boots", b["boot"], h["boot"])
print("| Step | Before mean s | Range s | Share | After mean s | Range s | Share |\n| --- | --- | --- | --- | --- | --- | --- |")
for k in b["steps"]:
    x, y = b["steps"][k], h["steps"][k]
    print(f"| {k} | {mean(x):.4f} | {min(x):.4f} to {max(x):.4f} | {mean(x)/B:.1%} | {mean(y):.4f} | {min(y):.4f} to {max(y):.4f} | {mean(y)/H:.1%} |")
print(f"| all steps | {B:.4f} | | 100% | {H:.4f} | | 100% |")
