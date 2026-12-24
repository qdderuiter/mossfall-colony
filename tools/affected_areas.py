"""Which test areas cover a set of changed files.

    python tools/affected_areas.py <file> [<file> ...]   or one path per line on stdin
    python tools/affected_areas.py --changed             everything this checkout changed since origin/main

Prints "area1,area2" for the runner's area= argument, or "all" when the whole suite has to run.
"""

import fnmatch
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
EVERYTHING = "all"
# A picked selection runs as one CI job, which stops after 20 minutes including the Godot import. A selection longer
# than this runs as the full shards instead.
JOB_BUDGET_SECONDS = 900

# Only files whose effect stays within a few areas belong here. A file without an entry runs everything, so shared
# code (main.gd, world.gd, hud.gd, project.godot, the test base and runner, the workflow) must stay out.
# List every area that reaches the file, also through a property such as hud.minimap or a command in tests/net_client.gd.
AREAS_BY_PATH = {
    "scripts/audio/footsteps.gd": "audio building pause",
    "scripts/audio/hit_sound.gd": "audio mining_feel",
    "scripts/audio/pickup_chime.gd": "alerts audio juice pause wishes",
    "scripts/cinematic/*.gd": "intro tutorial",
    "scripts/npc/barks.gd": "barks",
    "scripts/ui/beacon_fade.gd": "hud",
    "scripts/ui/catch_card.gd": "fishing",
    "scripts/ui/creative_panel.gd": "creative menus",
    "scripts/ui/dev/*.gd": "dev_chat",
    "scripts/ui/event_dialog.gd": "event_dialog hud pause sleep",
    "scripts/ui/fishing_hud.gd": "fishing",
    "scripts/ui/help_panel.gd": "fishing hud labels settlers",
    "scripts/ui/mailbox_dialog.gd": "letters requests",
    "scripts/ui/minimap.gd": "build_menu gear geothermal hud medals minimap poi sky_drops storage",
    "scripts/ui/name_dialog.gd": "labels requests",
    "scripts/ui/pinned_recipes_panel.gd": "hud pinned_recipes",
    "scripts/ui/recipe_book.gd": "hud labels pinned_recipes recipe_book",
    "scripts/ui/remove_dialog.gd": "remove_confirm",
    "scripts/ui/scanner_hud.gd": "scanner",
    "scripts/ui/settler_bubbles.gd": "barks menus wishes",
    "scripts/ui/sleep_fade.gd": "sleep",
    "scripts/ui/stats_panel.gd": "labels section_stream stats",
    "scripts/ui/trade_dialog.gd": "trade",
    "scripts/ui/work_panel.gd": "menus requests settlers",
    "scripts/ui/world_map.gd": "dev_chat gamepad hud labels minimap pause photo_mode storage",
    "scripts/world/colony_banner.gd": "colony_identity pause",
    "scripts/world/drone_range_view.gd": "drone_restock drones lod_switch",
    "scripts/world/fauna_view.gd": "fauna",
    "scripts/world/finds_view.gd": "finds",
    "scripts/world/footprint_view.gd": "footprints",
    "scripts/world/forage_view.gd": "forage",
    "scripts/world/forestry_view.gd": "forestry",
    "scripts/world/pick_swing.gd": "mining_feel pick_swing",
    "scripts/world/poi_view.gd": "poi",
    "scripts/world/rover_view.gd": "rover",
    "scripts/world/vein_sparkle.gd": "menus mining_feel",
    # Documents that a test reads.
    "README.md": "gamepad",
    "docs/art-direction/intro-cinematic.md": "audio",
    "docs/audio-credits.md": "audio",
}
# Areas that read every script below a folder. They join the areas of a file that has an entry above.
AREAS_BY_FOLDER = {
    "scripts/": "game_version",  # the asset paths named in code
    "scripts/ui/": "menus",  # the spacing of panels
}
TEST_FILE = re.compile(r"tests/(?:core|features|art)/test_(\w+)\.gd$")
EXTENDS = re.compile(r'^extends "res://(tests/[\w/]+\.gd)"', re.MULTILINE)


def runner_areas(root=ROOT):
    """The area names tests/test_runner.gd knows."""
    text = (root / "tests/test_runner.gd").read_text(encoding="utf-8")
    block = re.search(r"const AREAS := \{(.*?)\n\}", text, re.DOTALL).group(1)
    return {name for line in re.findall(r"\[(.*?)\]", block) for name in re.findall(r'"(\w+)"', line)}


def _seconds(areas, root):
    """How long the runner expects these areas and smoke to take."""
    text = (root / "tests/test_runner.gd").read_text(encoding="utf-8")
    block = re.search(r"const AREA_SECONDS := \{(.*?)\n\}", text, re.DOTALL).group(1)
    seconds = dict(re.findall(r'"(\w+)": (\d+)', block))
    default = int(re.search(r"DEFAULT_AREA_SECONDS := (\d+)", text).group(1))
    return sum(int(seconds.get(area, default)) for area in areas | {"smoke"})


def _with_heirs(path, root):
    """The test file and every test file that extends it, directly or through another."""
    parents = {}
    for file in root.glob("tests/*/test_*.gd"):
        match = EXTENDS.search(file.read_text(encoding="utf-8"))
        if match:
            parents[file.relative_to(root).as_posix()] = match.group(1)
    family = [path]
    for parent in family:
        family.extend(child for child, of in parents.items() if of == parent)
    return family


def _areas_of(path, root, known):
    """The areas that cover one file, or None when only the whole suite does."""
    test = TEST_FILE.match(path)
    if test:
        if test.group(1) not in known:
            return None
        return {TEST_FILE.match(member).group(1) for member in _with_heirs(path, root)}
    found = [areas.split() for pattern, areas in AREAS_BY_PATH.items() if fnmatch.fnmatchcase(path, pattern)]
    if not found:
        return None
    found += [areas.split() for folder, areas in AREAS_BY_FOLDER.items() if path.startswith(folder)]
    return {name for areas in found for name in areas}


def pick(files, root=ROOT):
    """The runner's area= value for these changed files, or "all"."""
    known = runner_areas(root)
    paths = [file.strip().removesuffix(".uid") for file in files if file.strip()]
    if all(path.endswith(".md") for path in paths):
        return EVERYTHING  # documentation alone keeps running the full tiers
    picked = set()
    for path in paths:
        areas = _areas_of(path, root, known)
        if areas is not None:
            picked |= areas
        elif not path.endswith(".md"):
            return EVERYTHING
    if _seconds(picked, root) > JOB_BUDGET_SECONDS:
        return EVERYTHING
    return ",".join(sorted(picked))


def changed_files(root=ROOT):
    """Committed, staged, unstaged and new files of this checkout since it left origin/main."""
    def git(*args):
        return subprocess.run(["git", "-C", str(root), *args], check=True, capture_output=True, text=True).stdout

    base = git("merge-base", "origin/main", "HEAD").strip()
    return (git("diff", "--name-only", "--no-renames", base) + git("ls-files", "--others", "--exclude-standard")).splitlines()


def main(argv):
    if argv == ["--changed"]:
        files = changed_files()
    else:
        files = argv or sys.stdin.read().splitlines()
    print(pick(files))


if __name__ == "__main__":
    main(sys.argv[1:])
