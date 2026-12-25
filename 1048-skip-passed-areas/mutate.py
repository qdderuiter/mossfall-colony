import pathlib, shutil, subprocess, sys, tempfile
src = pathlib.Path(sys.argv[1])
M = {
 "exit code ignored on pass": ('if code == "0" and ', 'if '),
 "exit code ignored on failure": ('if code == "1" and failed', 'if failed'),
 "script error ignored": (' and SCRIPT_ERROR not in log', ''),
 "ALL PASSED ignored": (' and ALL_PASSED.search(log)', ''),
 "failed areas stored": ('started - set(failed.group(1).split(","))', 'started'),
 "changed files stored": (' and planned[area] == now.get(area)', ''),
 "failure in another shard ignored": ('stored = unchanged - unproven', 'stored = unchanged'),
 "old pass kept after failure": ('sorted(unproven & planned.keys())', '[]'),
 "other key deleted too": ('WHERE area = ? AND key = ?', 'WHERE area = ? AND ? != ""'),
 "unknown area skipped": ('area not in keys or passes.get(area) != keys[area]', 'passes.get(area) != keys.get(area)'),
}
jobs = {}
for name, (a, b) in M.items():
    d = pathlib.Path(tempfile.mkdtemp()) / "tools"; d.mkdir()
    for f in ("affected_areas.py", "area_keys.py", "test_area_keys.py"): shutil.copy(src / f, d)
    t = (d / "area_keys.py").read_text(encoding="utf-8"); assert t.count(a) == 1, name
    (d / "area_keys.py").write_text(t.replace(a, b), encoding="utf-8")
    jobs[name] = subprocess.Popen([sys.executable, "-m", "unittest", "test_area_keys.PassStoreTests"], cwd=d, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
for name, p in jobs.items():
    out = p.communicate()[0]
    print("caught" if p.returncode else "MISSED", "|", name, "|", [l for l in out.splitlines() if l.startswith(("FAIL:", "ERROR:"))][:1])
