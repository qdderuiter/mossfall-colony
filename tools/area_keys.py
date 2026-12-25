"""A key for every test area, and the store of the keys that areas passed on.

    python tools/area_keys.py <godot version>
        Prints one "<area> <key>" line per area, for the files as they are on disk, committed or not. A key changes when
        a file that reaches the area changes. Which file reaches which area is the picker's decision (affected_areas.py).
    python tools/area_keys.py <godot version> --store <file> --keys <file> --plan [--tier core] [--areas a,b] [--no-skip]
        Writes the keys to the --keys file and prints two lines: the areas to run, and the areas to skip because they
        passed on the same key. Either line can be empty.
    python tools/area_keys.py <godot version> --store <file> --ci-jobs <json>
        For .github/workflows/godot-tests.yml: prints its list of test jobs without the areas that passed on the same key.
    python tools/area_keys.py <godot version> --store <file> [--keys <file>] --record <log> [<log> ...] [--forget-failed]
        Stores the areas that passed in these logs of tools/local-compute.ps1 or CI. An area that failed is not stored.
        With the --keys file of the --plan before the run, neither is an area whose files changed since. --forget-failed
        also drops what an area that failed passed on before with other files.
"""

import argparse
import contextlib
import hashlib
import json
import re
import sqlite3
import subprocess
import sys
from pathlib import Path

from affected_areas import ROOT, TEST_FILE, AreaFiles, areas_of, runs_sweeps, seconds

SMOKE = "smoke"  # runs with every selection
# What tests/test_runner.gd and the script around it (tools/local-compute.ps1, or the CI job) write in a log.
# A run of single tests (test=) has no STARTED line.
STARTED = re.compile(r"^\[\d+/\d+\] (\w+)$", re.MULTILINE)
ALL_PASSED = re.compile(r"^ALL PASSED$", re.MULTILINE)
FAILED_AREAS = re.compile(r"^FAILED AREAS: (\S+)$", re.MULTILINE)
EXIT = re.compile(r"^=== \[\S+\] EXIT (-?\d+) ===\s*\Z", re.MULTILINE)
SCRIPT_ERROR = "SCRIPT ERROR"
COUNTED_SCRIPT_ERROR = "FAIL script error at "  # the runner's line for each one it saw before its verdict


def _git(root, *args, stdin=None):
    return subprocess.run(["git", "-C", str(root), *args], input=stdin, check=True, stdout=subprocess.PIPE,
                          encoding="utf-8").stdout


def _blobs(root, tests):
    """The git blob id of every file that git does not ignore, as it is on disk. A deleted file is absent."""
    blobs, on_disk = {}, set()
    for entry in _git(root, "ls-files", "-z", "-t", "--stage").split("\0")[:-1]:
        info, path = entry.split("\t", 1)
        tag, _mode, blob, _stage = info.split()
        if (root / path).exists():
            on_disk.add(path)
        elif tag == "S":  # left out by a sparse checkout, not deleted
            blobs[path] = blob
    for path in _git(root, "ls-files", "-z", "--others", "--exclude-standard").split("\0")[:-1]:
        if not path.endswith("/"):
            on_disk.add(path)
        elif areas_of(path, tests) != set():
            raise ValueError(f"{path} is another git repository, so its files have no blob id here; move or ignore it")
    # Hashes the contents instead of reading the index, which can miss an edit (assume-unchanged).
    paths = sorted(on_disk)
    ids = _git(root, "hash-object", "--stdin-paths", stdin="".join(f"{path}\n" for path in paths)).split()
    blobs.update(zip(paths, ids, strict=True))
    return blobs


def area_keys(godot_version, root=ROOT):
    """The key of every area of the runner."""
    if not godot_version.strip():
        raise ValueError("the Godot version is empty")
    tests = AreaFiles(root)
    sweeps = {file.stem.removeprefix("test_") for file in root.glob("tests/sweeps/test_*.gd")}
    keys = {area: hashlib.sha256(godot_version.strip().encode()) for area in tests.areas}
    for path, blob in sorted(_blobs(root, tests).items()):
        reached = areas_of(path, tests)
        if reached is None:
            reached = tests.areas
        elif runs_sweeps([path], root):
            # The entry of a script names no sweep, but the picker's second rule says that the sweeps load it.
            reached = reached | sweeps
        for area in reached & tests.areas:
            keys[area].update(f"\0{path}\0{blob}".encode())
    return {area: key.hexdigest() for area, key in sorted(keys.items())}


def _open_store(store):
    # SQLite, because suite runs of several worktrees write the one file at the same time.
    db = sqlite3.connect(store)
    db.execute("CREATE TABLE IF NOT EXISTS passes (area TEXT PRIMARY KEY, key TEXT NOT NULL)")
    return contextlib.closing(db)


def stored_passes(store):
    """The key that each area last passed on."""
    with _open_store(store) as db:
        return dict(db.execute("SELECT area, key FROM passes"))


def plan(keys, passes, wanted):
    """The areas to run and the areas to skip. An unknown name is run, so that the runner reports it."""
    wanted = wanted | {SMOKE}
    run = {area for area in wanted if area not in keys or passes.get(area) != keys[area]}
    if run:
        run.add(SMOKE)
    return run, wanted - run


def ci_jobs_left(jobs, keys, passes, root=ROOT):
    """The CI test jobs without the areas that passed on these keys, and those areas. A job selects tier=<tier> or
    area=<names>, as one of several shards or whole. A selection with fewer areas left takes fewer shards."""
    shards = {}
    for job in jobs:
        shards.setdefault(job["args"].split()[0], []).append(job)
    wanted = {}
    for selection in shards:
        kind, value = selection.split("=")
        wanted[selection] = _areas_in(value, root) if kind == "tier" else set(value.split(","))
    run, skipped = plan(keys, passes, set().union(*wanted.values()))
    left = []
    for selection, group in shards.items():
        areas = wanted[selection] - {SMOKE}
        todo = areas & run
        if todo == areas:
            left += group
        elif todo:
            count = -(-len(group) * seconds(todo, root) // seconds(areas, root))  # rounded up
            left += [{"name": job["name"], "args": f"area={','.join(sorted(todo))} shard={shard}/{count}"}
                     for shard, job in enumerate(group[:count], 1)]
    if run and not left:
        left = [{"name": jobs[0]["name"], "args": f"area={SMOKE}"}]
    return left, skipped


def results(log):
    """The areas that started in one run, and those of them that passed."""
    started = set(STARTED.findall(log))
    end = EXIT.search(log)
    code = end.group(1) if end else ""
    if code == "0" and ALL_PASSED.search(log) and SCRIPT_ERROR not in log:
        return started, started
    # The runner names the failed areas only when it finished and nothing failed outside an area. A script error after that
    # is of an unknown area. It is counted, not placed: tools/local-compute.ps1 can log it above the runner's verdict.
    failed = FAILED_AREAS.search(log)
    if code == "1" and failed and log.count(SCRIPT_ERROR) <= log.count(COUNTED_SCRIPT_ERROR):
        return started, started - set(failed.group(1).split(","))
    return started, set()


def record(store, planned, now, logs, forget_failed=False):
    """Stores the areas that passed in every log they started in, and forgets a pass on the same files that failed here.
    Returns the areas stored, those whose files changed, and those that did not pass."""
    started, unproven = set(), set()
    for log in logs:
        ran, passed = results(log)
        started |= ran
        unproven |= ran - passed
    unchanged = {area for area in started if area in planned and planned[area] == now.get(area)}
    stored = unchanged - unproven
    with _open_store(store) as db, db:
        db.executemany("INSERT OR REPLACE INTO passes VALUES (?, ?)", [(area, planned[area]) for area in sorted(stored)])
        db.executemany("DELETE FROM passes WHERE area = ? AND key = ?",
                       [(area, planned[area]) for area in sorted(unproven & planned.keys())])
        if forget_failed:
            db.executemany("DELETE FROM passes WHERE area = ?", [(area,) for area in sorted(unproven)])
    return stored, started - unproven - unchanged, unproven


def _areas_in(tier, root=ROOT):
    files = root.glob(f"tests/{'*' if tier == 'all' else tier}/test_*.gd")
    return {match.group(1) for file in files if (match := TEST_FILE.match(file.relative_to(root).as_posix()))}


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("godot_version")
    parser.add_argument("--store", type=Path)
    parser.add_argument("--keys", type=Path)
    action = parser.add_mutually_exclusive_group()
    action.add_argument("--plan", action="store_true")
    action.add_argument("--record", type=Path, nargs="+", metavar="LOG")
    action.add_argument("--ci-jobs", type=json.loads, metavar="JSON")
    parser.add_argument("--tier", default="all")
    parser.add_argument("--areas", default="")
    parser.add_argument("--no-skip", action="store_true")
    parser.add_argument("--forget-failed", action="store_true")
    args = parser.parse_args()
    if (args.plan or args.record or args.ci_jobs) and not args.store:
        parser.error("--plan, --record and --ci-jobs need --store")
    if args.plan and not args.keys:
        parser.error("--plan needs --keys")

    keys = area_keys(args.godot_version)
    lines = "".join(f"{area} {key}\n" for area, key in keys.items())
    if args.plan:
        args.keys.write_text(lines, encoding="utf-8")
        named = {area.strip().lower() for area in args.areas.split(",") if area.strip()}
        passes = {} if args.no_skip else stored_passes(args.store)
        for areas in plan(keys, passes, named or _areas_in(args.tier)):
            print(",".join(sorted(areas)))
    elif args.ci_jobs:
        left, skipped = ci_jobs_left(args.ci_jobs, keys, stored_passes(args.store))
        print(f"skipped, passed before on the same files: {', '.join(sorted(skipped)) or 'none'}", file=sys.stderr)
        print(json.dumps(left, separators=(",", ":")))
    elif args.record:
        planned = keys
        if args.keys:
            planned = dict(line.split() for line in args.keys.read_text(encoding="utf-8").splitlines())
        logs = [log.read_text(encoding="utf-8", errors="replace") for log in args.record]
        stored, edited, unproven = record(args.store, planned, keys, logs, args.forget_failed)
        print(f"stored: {len(stored)} areas passed on these files")
        if unproven:
            print(f"not stored, they did not pass: {', '.join(sorted(unproven))}")
        if edited:
            print(f"not stored, their files changed during the run: {', '.join(sorted(edited))}")
    else:
        print(lines, end="")


if __name__ == "__main__":
    main()
