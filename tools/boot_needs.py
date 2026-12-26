#!/usr/bin/env python3
"""Which steps of a run does each test function that boots the main scene read?

    python tools/boot_needs.py                   one line per booting test function, then the count per step
    python tools/boot_needs.py --times <log>     adds each step's time from a `boot_steps=1` test log (median of its repeat boots)
    python tools/boot_needs.py --moved [<base>]  checks the test functions this checkout moved to another boot since <base>
                                                 (origin/main): exit 1 when a line other than the boot call changed

`Main._steps()` in scripts/main.gd lists the steps. `_fresh_run()` builds all of them and `_fresh_run(["world"])` only
those named and what they need. A function needs a step when its text reads a part that step makes:
`main.views` needs `views`, `world.goals` needs `goals`. `main.hud` needs the HUD, which is in the scene and not a
step, and which most steps wire up. A function needs everything when the text cannot tell: it calls `main.get_node`
or another method of the run, hands `main` to a helper, sends input or searches the scene tree.

The answer is what the text reads, and a part can matter without being read: a check that nothing happened passes
on a boot without the part that would have done it. So the report picks the candidates, and a person decides.
"""
from __future__ import annotations

import argparse
import re
import statistics
import subprocess
import sys
from dataclasses import dataclass, field
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MAIN = "scripts/main.gd"
WORLD = "scripts/world/world.gd"
TIERS = ("core", "features")
EVERYTHING = "everything"
HUD = "hud"
TESTS_OF_THE_BOOT = "tests/core/test_world_reuse.gd"  # its smaller boots check what a boot leaves out
SCENE = "scene"  # the part of a boot that is no step: the scene with its HUD, and the end of `_ready`

STEP_ROW = re.compile(r'\{"name": "(\w+)", "needs": \[([^\]]*)\], "build": (\w+)\}')
FUNC = re.compile(r"^(?:static )?func (\w+)\(", re.MULTILINE)
BOOT = re.compile(
    r'(?<![\w.])(?:var )?(\w+)(?:: \w+)? :?= (?:await )?'
    r'(?:_fresh_run\(([^()]*)\)|load\("res://scenes/main\.tscn"\)\.instantiate\(\))'
)
BUILD_ONLY = "{var}.build_only = "
STRING_OR_COMMENT = re.compile(r'''("(?:[^"\\\n]|\\.)*"|'(?:[^'\\\n]|\\.)*')|#[^\n]*''')
CLOCK_LABEL = re.compile(r'BootClock\.step\("([^"]+)"\)')
CLOCK_LINE = re.compile(r"^Boot step: ([\d.]+) s  (.+)$")
# What a test may do with the run without reading a part of it.
LIFECYCLE = ("queue_free", "free", "world_seed", "build_only", "tree_exited", "is_queued_for_deletion")
# Text that reaches parts of the run without naming them, so the function needs everything.
REACHES_ANYTHING = {
    r"\bInput\.|\bInputEvent\w*\.new\(|\bpush_input\(|\b_click\(": "sends input",
    r"\bget_tree\(\)\.root\b|\bget_viewport\(\)": "reads the scene tree or the viewport",
    r"\bget_nodes_in_group\((?!\"players\"\))|\bget_first_node_in_group\((?!\"players\"\))": "reads a node group",
    r"\bfind_child(?:ren)?\(": "searches the scene tree",
    r"\breload_current_scene\(|\bGameSession\.(?:tutorial|host_online|play_intro)\b": "starts a tutorial, an online run or the intro",
}
PLAYERS_TEXT = re.compile(r'\bPlayer\d?\b|"players"')


@dataclass
class Run:
    """The run as scripts/main.gd builds it."""
    steps: list[str]
    needs: dict[str, list[str]]
    part_step: dict[str, str]  # a member of Main -> the step that makes it
    world_part_step: dict[str, str]  # a member of World that a later step fills -> that step
    scene_parts: set[str]  # members that are nodes of the scene
    label_step: dict[str, str]  # a BootClock label -> its step, or SCENE

    def with_needs(self, names: set[str]) -> set[str]:
        out = set(names)
        for step in reversed(self.steps):  # backwards: a step needs only earlier ones
            if step in out:
                out.update(self.needs[step])
        return out

    def boot_call(self, needed: set[str]) -> str:
        return "_fresh_run([%s])" % ", ".join('"%s"' % step for step in self.steps if step in needed)


def _functions(text: str) -> dict[str, str]:
    """Every function of a GDScript file: its name -> its text, the `func` line included."""
    found = list(FUNC.finditer(text))
    return {m.group(1): text[m.start():(found[i + 1].start() if i + 1 < len(found) else len(text))]
            for i, m in enumerate(found)}


def read_run(root: Path = ROOT) -> Run:
    text = (root / MAIN).read_text(encoding="utf-8")
    functions = _functions(text)
    rows = STEP_ROW.findall(text)
    members = set(re.findall(r"^var (\w+)", text, re.MULTILINE))
    run = Run(steps=[name for name, _, _ in rows],
              needs={name: re.findall(r'"(\w+)"', needs) for name, needs, _ in rows},
              part_step={}, world_part_step={},
              scene_parts=set(re.findall(r"^@onready var (\w+)", text, re.MULTILINE)),
              label_step={})
    for name, _, build in rows:
        body = functions[build]
        for member in re.findall(r"^\t+(\w+) = ", body, re.MULTILINE):
            if member in members:
                run.part_step.setdefault(member, name)
        if name != "world":
            for member in re.findall(r"^\t+world\.(\w+) = ", body, re.MULTILINE):
                run.world_part_step.setdefault(member, name)
        for label in CLOCK_LABEL.findall(body):
            run.label_step[label] = name
    for label in CLOCK_LABEL.findall(functions["_ready"]):
        run.label_step[label] = label if label in run.steps else SCENE  # `_ready` ends the last step itself
    for label in CLOCK_LABEL.findall((root / WORLD).read_text(encoding="utf-8")):
        run.label_step.setdefault(label, "world")
    return run


@dataclass
class Boot:
    file: str
    function: str
    var: str
    built: list[str]  # the steps the boot names today; empty: all of them
    needs: set[str] = field(default_factory=set)  # steps, HUD, or EVERYTHING
    why: list[str] = field(default_factory=list)  # what makes it need everything

    @property
    def tier(self) -> str:
        return self.file.split("/")[1]


def _without_comments(text: str, strings: bool = True) -> str:
    """`text` without its comments, and with every string emptied when `strings` is false."""
    return STRING_OR_COMMENT.sub(lambda m: (m.group(1) if strings else '""') if m.group(1) else "", text)


def _called(body: str, functions: dict[str, str], seen: set[str]) -> str:
    """`body` and the text of the functions of the same file that it calls, directly or through one of them."""
    out = body
    for name in re.findall(r"\b(\w+)\(", body):
        if name in functions and name not in seen:
            seen.add(name)
            out += _called(functions[name], functions, seen)
    return out


def _needs_of(boot: Boot, body: str, reach: str, run: Run) -> None:
    """Fills `needs` and `why` from `body`, the text between this boot and the next one of the same variable, and
    `reach`, that text with the helpers it calls. Neither has comments."""
    var = re.escape(boot.var)
    code = _without_comments(body, strings=False)
    for use in re.finditer(r"(?<![\w.])%s\b(?:\.(\w+))?" % var, code):
        member = use.group(1)
        if member is None:
            before = code[:use.start()].rsplit("\n", 1)[-1]
            if not re.search(r"\b(?:add_child|remove_child|is_instance_valid|_free_run)\($", before):
                boot.why.append("hands `%s` on" % boot.var)
        elif member in LIFECYCLE:
            continue
        elif member in run.scene_parts:
            boot.needs.update({"world": ("world",), "objects": ("world", "players")}.get(member, (HUD,)))
        elif member in run.part_step:
            boot.needs.add(run.part_step[member])
        elif member not in ("get_node", "get_node_or_null"):
            boot.why.append("uses `%s.%s`" % (boot.var, member))
    for path in re.findall(r"(?<![\w.])%s\.get_node(?:_or_null)?\(([^()]*)\)" % var, body):
        boot.why.append("calls `%s.get_node(%s)`" % (boot.var, path))
    for member, step in run.world_part_step.items():
        if re.search(r'\.%s\b|"%s"' % (member, member), reach):
            boot.needs.add(step)
    if PLAYERS_TEXT.search(reach):
        boot.needs.add("players")
    for pattern, reason in REACHES_ANYTHING.items():
        if re.search(pattern, reach):
            boot.why.append(reason)
    boot.why = list(dict.fromkeys(boot.why))
    boot.needs = {EVERYTHING} if boot.why else run.with_needs(boot.needs | {"world"})


def boots_in(path: str, text: str, run: Run) -> list[Boot]:
    """One Boot per boot call in a function of `text`, a test file."""
    functions = _functions(_without_comments(text))
    out = []
    for name, body in functions.items():
        calls = list(BOOT.finditer(body))
        for i, call in enumerate(calls):
            var = call.group(1)
            again = next((later.start() for later in calls[i + 1:] if later.group(1) == var), len(body))
            rest = body[call.end():again]
            built = re.findall(r'"(\w+)"', call.group(2) or "")
            inline = re.search(re.escape(BUILD_ONLY.format(var=var)) + r"\[([^\]]*)\]", rest)
            if inline:
                built = re.findall(r'"(\w+)"', inline.group(1))
            boot = Boot(path, name, var, built)
            _needs_of(boot, rest, _called(rest, functions, {name}), run)
            out.append(boot)
    return out


def all_boots(run: Run, root: Path = ROOT) -> list[Boot]:
    out = []
    for tier in TIERS:
        for file in sorted((root / "tests" / tier).glob("test_*.gd")):
            out += boots_in(file.relative_to(root).as_posix(), file.read_text(encoding="utf-8"), run)
    return out


def step_times(log: str, run: Run) -> tuple[dict[str, float], int]:
    """Per step and for SCENE: the median seconds over the whole repeat boots in a `boot_steps=1` log, and how many."""
    boots: list[dict[str, float]] = [{}]
    for line in log.splitlines():
        m = CLOCK_LINE.match(line.strip())
        if m:
            step = run.label_step.get(m.group(2), SCENE)
            boots[-1][step] = boots[-1].get(step, 0.0) + float(m.group(1))
        elif boots[-1]:
            boots.append({})
    timed = set(run.label_step.values())
    whole = [boot for boot in boots if set(boot) == timed][1:]  # the first boot of a process makes what the others reuse
    return {step: statistics.median(boot[step] for boot in whole) for step in timed} if whole else {}, len(whole)


def report(run: Run, boots: list[Boot], times: dict[str, float], whole_boots: int) -> str:
    lines = []
    for boot in boots:
        now = "all" if not boot.built else " ".join(boot.built)
        needs = EVERYTHING + " (%s)" % "; ".join(boot.why) if boot.why \
            else " ".join(s for s in run.steps + [HUD] if s in boot.needs)
        lines.append("%s %s [%s]: builds %s, reads %s" % (boot.file, boot.function, boot.var, now, needs))
    lines.append("")
    header = "| Step | Needs | " + ("Repeat boot, median of %d | " % whole_boots if times else "") \
        + " | ".join("%s functions that need it" % t for t in TIERS) + " |"
    lines += [header, "|" + " --- |" * header.count(" | ") + " --- |"]
    for step in [SCENE] + run.steps + [HUD]:
        cells = ["`%s`" % step, " ".join(run.needs.get(step, [])) or "-"]
        if times:
            cells.append("%.3f s" % times[step] if step in times else "in `scene`")
        for tier in TIERS:
            cells.append(str(len({(b.file, b.function) for b in boots if b.tier == tier
                                  and (step == SCENE or step in b.needs or EVERYTHING in b.needs)})))
        lines.append("| " + " | ".join(cells) + " |")
    kinds: dict[str, int] = {}
    for boot in boots:
        kind = EVERYTHING if EVERYTHING in boot.needs or HUD in boot.needs else run.boot_call(boot.needs)
        kinds[boot.tier + ": " + kind] = kinds.get(boot.tier + ": " + kind, 0) + 1
    lines += ["", "Boot calls by what they read:"] + ["%3d  %s" % (count, kind) for kind, count in sorted(kinds.items())]
    return "\n".join(lines)


# --- The moved test functions ---------------------------------------------------------------------------------------

BOOT_LINE = re.compile(r"_fresh_run\(|\.build_only = ")
ASSERTION = re.compile(r"\bcheck\(")
TEST_FILE = re.compile(r"tests/(?:%s)/test_\w+\.gd " % "|".join(TIERS))


def moved_functions(diff: str) -> dict[str, dict[str, int]]:
    """From a unified diff of test files: every function with a changed boot call -> how many other lines of it changed
    (`other`) and how many of those assert (`assertions`)."""
    out: dict[str, dict[str, int]] = {}
    file = function = ""
    changed: dict[str, list[str]] = {}
    for line in diff.splitlines():
        if line.startswith("+++ "):
            file = line[4:].removeprefix("b/")
        elif line.startswith("@@"):
            m = re.search(r"\bfunc (\w+)\(", line.split("@@", 2)[2])
            function = m.group(1) if m else ""
        elif line.startswith(("diff ", "index ", "--- ")):
            continue
        else:
            m = re.match(r"^[ +-](?:static )?func (\w+)\(", line)
            if m:
                function = m.group(1)
            if line[:1] in "+-" and line[1:].strip():
                changed.setdefault("%s %s" % (file, function), []).append(line[1:])
    for key, lines in changed.items():
        if TEST_FILE.match(key) and any(BOOT_LINE.search(line) for line in lines):
            other = [line for line in lines if not BOOT_LINE.search(line)]
            out[key] = {"other": len(other), "assertions": sum(1 for line in other if ASSERTION.search(line))}
    return out


def _git(root: Path, *args: str) -> str | None:
    done = subprocess.run(["git", *args], cwd=root, capture_output=True, text=True, encoding="utf-8")
    return done.stdout if done.returncode == 0 else None


def diff_since(base: str, root: Path = ROOT) -> str | None:
    """The changes to the test files since the commit this checkout left `base` at; None when git cannot tell."""
    fork = _git(root, "merge-base", "HEAD", base)
    return None if fork is None else _git(root, "diff", "-U0", "--function-context", fork.strip(), "--", "tests")


def adds_this_script(base: str, root: Path = ROOT) -> bool:
    """Whether this checkout is the change that added this script since `base`. Only that change moved tests to a
    smaller boot without touching anything else; a later one may add a booting test or change an assertion."""
    fork = _git(root, "merge-base", "HEAD", base)
    added = None if fork is None else _git(root, "diff", "--name-only", "--diff-filter=A", fork.strip(), "--", "tools")
    return added is not None and "tools/boot_needs.py" in added.split()


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--times", metavar="LOG", help="a test log made with `-- boot_steps=1`")
    parser.add_argument("--moved", nargs="?", const="origin/main", metavar="BASE")
    args = parser.parse_args(argv)
    if args.moved:
        diff = diff_since(args.moved)
        if diff is None:
            print("git has no commit '%s' to compare with" % args.moved, file=sys.stderr)
            return 2
        moved = moved_functions(diff)
        for key, counts in sorted(moved.items()):
            print("%s: %d other changed lines, %d of them assertions" % (key, counts["other"], counts["assertions"]))
        other = sum(counts["other"] for counts in moved.values())
        assertions = sum(counts["assertions"] for counts in moved.values())
        print("%d moved test functions, %d changed lines beside their boot calls, %d changed assertion lines"
              % (len(moved), other, assertions))
        return 1 if other else 0
    run = read_run()
    times, whole_boots = ({}, 0)
    if args.times:
        times, whole_boots = step_times(Path(args.times).read_text(encoding="utf-8", errors="replace"), run)
    print(report(run, all_boots(run), times, whole_boots))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
