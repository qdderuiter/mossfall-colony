"""Which test areas run which function of the five scripts of #1025.

    python docs/evidence/1025/probe.py apply    adds a probe line to every function (never commit the result)
    powershell -NoProfile -File .claude/skills/verify-planet-colony/verify.ps1 -Cmd suite -NoSkip
    python docs/evidence/1025/probe.py report <evidence folder of the run> > docs/evidence/1025/reach.txt
    git checkout scripts tests && rm tests/reach_probe.gd*

Only entry points are probed (see ENTRY). A line of the report is "<script> <function>: <areas>". An area is listed when the function ran while that area was
running, on any instance. "own instances" counts only the areas in which an instance that they made themselves ran it.
"""

import re
import sys
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
SCRIPTS = ["scripts/ui/pause_menu.gd", "scripts/core/goal_tracker.gd", "scripts/world/stopgap_views.gd",
           "scripts/world/terrain_view.gd", "scripts/world/meadow_scatter.gd"]
PROBE = """extends RefCounted

# Touches no node: terrain and meadow code runs on worker threads, where the engine refuses node access.
static var area := "boot"
static var _born := {}  # instance id -> the area that was running at its first call
static var _seen := {}  # [area, script, function, instance id] already reported
static var _printed := {}
static var _lock := Mutex.new()


static func hit(script: String, function: String, instance: Object) -> void:
	var id := 0 if instance == null else instance.get_instance_id()
	_lock.lock()
	var key: Array = [area, script, function, id]
	if not _seen.has(key):
		_seen[key] = true
		var born: String = area if instance == null else _born.get_or_add(id, area)
		var line := "REACH %s %s %s %s" % [area, born, script, function]
		if not _printed.has(line):
			_printed[line] = true
			print(line)
	_lock.unlock()
"""
# Entry points only: public functions, engine callbacks and signal handlers. A private helper runs only through these,
# and some run once per cell.
ENTRY = re.compile(r"(static )?func (?!_)(\w+)\(|(static )?func (_ready|_process|_unhandled_input|_exit_tree|_on_\w+)\(")
CALL = 'preload("res://tests/reach_probe.gd").hit("%s", "%s", %s)\n'


def apply():
    (ROOT / "tests/reach_probe.gd").write_text(PROBE, encoding="utf-8", newline="\n")
    for path in SCRIPTS:
        name = Path(path).stem
        out = []
        function = None
        for line in (ROOT / path).read_text(encoding="utf-8").splitlines(keepends=True):
            out.append(line)
            found = ENTRY.match(line)
            if found:
                function = found.group(2) or found.group(4)
                assert line.rstrip().endswith(":"), line
                out.append("\t" + CALL % (name, function, "null" if found.group(1) or found.group(3) else "self"))
            # The point where PauseMenu's input handler has found an event that it acts on.
            if name == "pause_menu" and line.startswith("\t\treturn") and function == "_unhandled_input":
                out.append("\t" + CALL % (name, "_unhandled_input:acts", "self"))
                function = None
        (ROOT / path).write_text("".join(out), encoding="utf-8", newline="")
    runner = ROOT / "tests/test_runner.gd"
    text = runner.read_text(encoding="utf-8")
    marker = "\tvar area: Node = script.new()\n"
    assert marker in text
    text = text.replace(marker, '\tload("res://tests/reach_probe.gd").area = _area_name(path)\n' + marker)
    runner.write_text(text, encoding="utf-8", newline="")


def report(folder):
    any_instance, own = defaultdict(set), defaultdict(set)
    for log in Path(folder).glob("*.log"):
        for area, born, script, function in re.findall(r"^REACH (\S+) (\S+) (\S+) (\S+)\s*$",
                                                       log.read_text(encoding="utf-8", errors="replace"), re.MULTILINE):
            any_instance[script, function].add(area)
            if area == born:
                own[script, function].add(area)
    for (script, function), areas in sorted(any_instance.items()):
        mine = own[script, function]
        note = "" if mine == areas else f" [own instances: {len(mine)}]"
        print(f"{script} {function} ({len(areas)}){note}: {' '.join(sorted(areas))}")


if __name__ == "__main__":
    apply() if sys.argv[1] == "apply" else report(sys.argv[2])
