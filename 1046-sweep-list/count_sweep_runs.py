"""Of the last 156 commits on main that touched scripts/, how many would run the seed sweeps? Run from the repo root."""
import subprocess, sys
sys.path.insert(0, "tools")
from affected_areas import SWEEP_SCRIPTS, pick, runs_sweeps
REACHED = {f"scripts/world/{n}.gd" for n in ("world_gen", "big_water", "finds", "vents", "world", "world_reuse")} | {
    "scripts/core/items.gd", "scripts/core/game_rules.gd"}  # scripts whose functions or constants the sweeps use
log = subprocess.run(["git", "log", "--no-renames", "--name-only", "--format=@%h", "-300", "4343979f"],
                     capture_output=True, text=True, encoding="utf-8").stdout
commits = [[l for l in c.splitlines()[1:] if l] for c in log.split("@")[1:]]
commits = [c for c in commits if any(f.startswith("scripts/") for f in c)][:156]
full = [c for c in commits if pick(c) == "all"]
picked = [c for c in commits if pick(c) != "all"]
print("commits:", len(commits), "| scripts on the list:", len(SWEEP_SCRIPTS))
print("full tiers, so sweeps before this PR:", len(full), "| still sweeps with the list:", sum(map(runs_sweeps, full)))
print("picked areas, no sweeps tier before or after:", len(picked), "| of these, touch a listed script:", sum(bool(set(SWEEP_SCRIPTS) & set(c)) for c in picked))
print("touch a script whose code or constants the sweeps use:", sum(bool(REACHED & set(c)) for c in commits))
