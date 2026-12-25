import os, subprocess, sys, tempfile, time, re
godot, head, base = sys.argv[1:4]
def run(name, tree, args):
    with tempfile.TemporaryDirectory() as d:
        env = dict(os.environ, APPDATA=d)
        t = time.time()
        p = subprocess.run([godot, "--headless", "--path", tree, "--fixed-fps", "60", *args], env=env, capture_output=True, text=True, encoding="utf-8", errors="replace")
        out = p.stdout + p.stderr
        print(f"## {name} rc={p.returncode} wall={time.time()-t:.1f}s errors={out.count('SCRIPT ERROR')} passed={'ALL PASSED' in out} ok={out.count('  ok   ')}", flush=True)
        return out
boot = lambda n, tree, *a: print("\n".join(l for l in run(n, tree, ["res://tests/tmp_boot_bench.tscn", "--", *a]).splitlines() if l.startswith("BOOT") or l.startswith("Boot step")), flush=True)
area = lambda n, tree: run(n, tree, ["res://tests/test_runner.tscn", "--", "area=world_reuse"])
for i, order in enumerate((("head", head), ("base", base), ("base", base), ("head", head), ("head", head), ("base", base))):
    boot(f"{order[0]} off {i}", order[1])
print("\n".join(l for l in run("micro", head, ["res://tests/tmp_micro.tscn"]).splitlines() if l.startswith("MICRO")))
