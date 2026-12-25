# usage: ci_boots.py <run id>...   (needs gh, run in the repo)
# Per CI run: the test time of each features shard ("Running test tier" to "ALL PASSED") and their sum, the boots
# ("World seed:" lines) by kind, where a boot of only some steps has a "Built only:" line after it, and per kind the
# median and the sum of the gaps from the log line before a boot to its "World seed:" line. Then the wall time and
# the runner-minutes over the successful jobs of the run.
import json, re, subprocess, sys, time
from datetime import datetime
from statistics import median


def gh(*a):
    for _ in range(4):
        p = subprocess.run(["gh", *a], capture_output=True, text=True, encoding="utf-8", errors="replace")
        if p.returncode == 0 and p.stdout:
            return p.stdout
        print("  gh failed:", a, p.returncode, p.stderr.strip()[:200], file=sys.stderr)
        time.sleep(3)
    sys.exit("gh gave no answer")


when = lambda s: datetime.fromisoformat(s[:26].rstrip("Z"))
for run in sys.argv[1:]:
    data = json.loads(gh("run", "view", run, "--json", "status,conclusion,headSha,event,jobs"))
    print(f"run {run} {data['event']} {data['headSha'][:8]} {data['status']} {data['conclusion']}")
    total, kinds = 0.0, {}
    for job in sorted(data["jobs"], key=lambda j: j["name"]):
        name = re.search(r"\((features-\d)\)", job["name"])
        if not name or job["conclusion"] != "success":
            continue
        log = gh("api", "--allow-escape-sequences", f"repos/{{owner}}/{{repo}}/actions/jobs/{job['databaseId']}/logs")
        lines = [m.groups() for m in re.finditer(r"(?m)^\ufeff?(\S+Z) (.*)", log)]
        begin = next(i for i, l in enumerate(lines) if l[1].startswith("Running test tier"))
        end = next(i for i, l in enumerate(lines) if i > begin and "ALL PASSED" in l[1])
        took = (when(lines[end][0]) - when(lines[begin][0])).total_seconds()
        mine = {}
        for i in range(begin, end):
            if lines[i][1].startswith("World seed:"):
                after = lines[i + 1][1]
                kind = after[len("Built only: "):] if after.startswith("Built only: ") else "all"
                mine.setdefault(kind, []).append((when(lines[i][0]) - when(lines[i - 1][0])).total_seconds())
        for kind, gaps in mine.items():
            kinds.setdefault(kind, []).extend(gaps)
        total += took
        print(f"  {name[1]}: {took:.1f} s, {sum(map(len, mine.values()))} boots, {sum(map(sum, mine.values())):.1f} s in boot gaps")
    for kind, gaps in sorted(kinds.items()):
        print(f"  boots of [{kind}]: {len(gaps)}, median gap {median(gaps):.2f} s, sum {sum(gaps):.1f} s")
    print(f"  features shards: {total:.1f} s of tests, {sum(map(len, kinds.values()))} boots, {sum(map(sum, kinds.values())):.1f} s in boot gaps")
    core = [(when(j["startedAt"]), when(j["completedAt"])) for j in data["jobs"]
            if re.search(r"\(features-\d\)", j["name"]) and j["conclusion"] == "success"]
    print(f"  features jobs, checkout and import included: {sum((e - s).total_seconds() for s, e in core) / 60:.1f} runner-minutes over {len(core)} jobs")
    good = [j for j in data["jobs"] if j["conclusion"] == "success"]
    spans = [(when(j["startedAt"]), when(j["completedAt"])) for j in good]
    other = [j["name"] + "=" + str(j["conclusion"] or j["status"]) for j in data["jobs"] if j["conclusion"] != "success"]
    print(f"  wall {(max(e for _, e in spans) - min(s for s, _ in spans)).total_seconds() / 60:.1f} min, "
          f"runner {sum((e - s).total_seconds() for s, e in spans) / 60:.1f} min, over {len(good)} successful jobs; other jobs: {other}")
