# usage: bench.py <godot> <head worktree> <base worktree>
# 5 alternating runs per side of tmp_boot_bench (1 first and 5 repeat boots of seed 42), then one run per side with the boot steps on.
import os, subprocess, sys, tempfile, time
godot, head, base = sys.argv[1:4]
trees = {"head": head, "base": base}
def run(name, side, *args):
    with tempfile.TemporaryDirectory() as d:
        t = time.time()
        p = subprocess.run([godot, "--headless", "--path", trees[side], "--fixed-fps", "60", "res://tests/tmp_boot_bench.tscn", "--", *args],
            env=dict(os.environ, APPDATA=d), capture_output=True, text=True, encoding="utf-8", errors="replace")
        out = p.stdout + p.stderr
        print(f"## {name} {side} rc={p.returncode} wall={time.time()-t:.1f}s errors={out.count('ERROR')} start={time.strftime('%H:%M:%S', time.localtime(t))}")
        print("\n".join(l for l in out.splitlines() if l.startswith("BOOT") or "oot step" in l), flush=True)
for i, side in enumerate("head base base head head base base head head base".split()):
    run(f"run {i}", side)
for side in ("base", "head"):
    run("steps", side, "boot_steps=1")
