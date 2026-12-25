# usage: ci_boots.py <run id>...   (needs gh, run in the repo)
# Per CI run: the summed test time of the core and features shards ("Running test tier" to "ALL PASSED"), the boots
# ("World seed:" lines) and the median gap from the log line before a boot to its "World seed:" line.
import json, re, subprocess, sys, time
from datetime import datetime
from statistics import median
from concurrent.futures import ThreadPoolExecutor
def gh(*a):
    for _ in range(4):
        p = subprocess.run(["gh", *a], capture_output=True, text=True, encoding="utf-8", errors="replace")
        if p.returncode == 0 and p.stdout: return p.stdout
        print("  gh failed:", a, p.returncode, p.stderr.strip()[:200], file=sys.stderr); time.sleep(3)
    sys.exit("gh gave no answer")
when = lambda s: datetime.fromisoformat(s[:26].rstrip("Z"))
for run in sys.argv[1:]:
    data = json.loads(gh("run", "view", run, "--json", "status,conclusion,headSha,event,createdAt,updatedAt,jobs"))
    print(f"run {run} {data['event']} {data['headSha'][:8]} {data['status']} {data['conclusion']}")
    total, gaps, areas, minutes, ends, starts, missing = 0.0, [], {}, 0.0, [], [], []
    shards = [j for j in data["jobs"] if j["status"] == "completed" and re.search(r"\((core|features)-\d\)", j["name"])]
    logs = dict(zip([j["databaseId"] for j in shards], ThreadPoolExecutor(8).map(lambda j: gh("api", "--allow-escape-sequences", f"repos/{{owner}}/{{repo}}/actions/jobs/{j['databaseId']}/logs"), shards)))
    for job in sorted(data["jobs"], key=lambda j: j["name"]):
        done = job["status"] == "completed"
        if done:
            s, e = when(job["startedAt"]), when(job["completedAt"])
            minutes += (e - s).total_seconds() / 60; starts.append(s); ends.append(e)
        name = re.search(r"\((.*)\)", job["name"])
        if not done: missing.append(job["name"])
        if not done or not name or not re.match(r"(core|features)-\d", name[1]): continue
        lines = [m.groups() for m in re.finditer(r"(?m)^\ufeff?(\S+Z) (.*)", logs[job["databaseId"]])]
        begin = next(i for i, l in enumerate(lines) if l[1].startswith("Running test tier"))
        end = next((i for i, l in enumerate(lines) if i > begin and "ALL PASSED" in l[1]), None)
        if end is None: print("  no ALL PASSED in", name[1]); continue
        took = (when(lines[end][0]) - when(lines[begin][0])).total_seconds()
        mine = [(when(lines[i][0]) - when(lines[i-1][0])).total_seconds() for i in range(begin, end) if lines[i][1].startswith("World seed:")]
        at = [(l[1].split()[-1], when(l[0])) for l in lines[begin:end] if re.match(r"\[\d+/\d+\] ", l[1])] + [("", when(lines[end][0]))]
        for (area, t), (_, u) in zip(at, at[1:]): areas[area] = (u - t).total_seconds()
        total += took; gaps += mine
        print(f"  {name[1]}: {took:.1f} s, {len(mine)} boots, median gap {median(mine):.2f} s")
    if gaps: print(f"  sum {total:.1f} s, {len(gaps)} boots, median gap {median(gaps):.2f} s, gaps under 1.5 s: {sum(g < 1.5 for g in gaps)}, world_reuse {areas.get('world_reuse')} s")
    if ends: print(f"  wall {(max(ends)-min(starts)).total_seconds()/60:.1f} min from first job start to last job end, runner {minutes:.1f} min, all jobs; not finished: {missing}")
