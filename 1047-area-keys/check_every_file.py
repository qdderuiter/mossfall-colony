"""python check_every_file.py <repo> <base tools/affected_areas.py>
For every tracked file: which keys does a change of that file change, and is that what the picker says?"""
import importlib.util, subprocess, sys
from collections import Counter
from multiprocessing import Pool
from pathlib import Path
REPO, BASE = Path(sys.argv[1]).resolve(), sys.argv[2]
sys.path.insert(0, str(REPO / "tools"))
import affected_areas as head, area_keys
spec = importlib.util.spec_from_file_location("base_picker", BASE); base = importlib.util.module_from_spec(spec); spec.loader.exec_module(base)

def check(path):
    def keys(blob):
        area_keys._blobs = lambda root, tests: {path: blob}
        return area_keys.area_keys("4.8", REPO)
    a, b = keys("1"), keys("2")
    changed = {n for n in a if a[n] != b[n]}
    areas = head.runner_areas(REPO)
    sweeps = {f.stem[5:] for f in (REPO / "tests/sweeps").glob("test_*.gd")}
    said = head.pick([path], REPO)
    want = {"all": areas, "none": set()}.get(said, set(said.split(",")))
    kind = said if said in ("all", "none") else "picked areas"
    if kind == "picked areas" and head.runs_sweeps([path]) and not sweeps <= want:
        want, kind = want | sweeps, "picked areas and the sweeps"
    same = said == base.pick([path], REPO) and head.runs_sweeps([path]) == base.runs_sweeps([path])
    return path, kind, changed == want, same

if __name__ == "__main__":
    files = subprocess.run(["git", "-C", str(REPO), "ls-files", "-z"], capture_output=True, encoding="utf-8").stdout.split("\0")[:-1]
    with Pool(4) as pool: rows = pool.map(check, files, chunksize=20)
    print(len(rows), "tracked files,", len(head.runner_areas(REPO)), "areas")
    for kind, n in Counter(r[1] for r in rows).items(): print(f"  {n:5} files: {kind}")
    print("keys differ from the picker:", [r[0] for r in rows if not r[2]])
    print("picker answers another way than on the base:", [r[0] for r in rows if not r[3]])
