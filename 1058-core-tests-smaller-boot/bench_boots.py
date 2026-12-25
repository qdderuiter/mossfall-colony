# usage: bench_boots.py <godot> <worktree> <out folder>
# 5 runs of tests/tmp_boot_bench.tscn (1 first boot, then 5 rounds of one repeat boot per kind of boot), then one
# run with the boot steps on. Prints the BOOT lines; the step run's whole output goes to <out folder>/steps.log.
import os, subprocess, sys, tempfile, time
from pathlib import Path
godot, tree, out = sys.argv[1:4]
Path(out).mkdir(parents=True, exist_ok=True)
def run(name, *args):
    with tempfile.TemporaryDirectory() as d:
        t = time.time()
        p = subprocess.run([godot, "--headless", "--path", tree, "--fixed-fps", "60", "res://tests/tmp_boot_bench.tscn", "--", *args],
            env=dict(os.environ, APPDATA=d), capture_output=True, text=True, encoding="utf-8", errors="replace")
        text = p.stdout + p.stderr
        print(f"## {name} rc={p.returncode} wall={time.time()-t:.1f}s errors={text.count('ERROR')} start={time.strftime('%H:%M:%S', time.localtime(t))}")
        print("\n".join(l for l in text.splitlines() if l.startswith("BOOT")), flush=True)
        return p.stdout
for i in range(5):
    run(f"run {i}")
Path(out, "steps.log").write_text(run("steps", "boot_steps=1"), encoding="utf-8")
