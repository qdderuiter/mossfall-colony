"""The table that picks a pull request's test areas, checked against the repository it describes."""

import fnmatch
import re
import unittest

import affected_areas
from affected_areas import AREAS_BY_PATH, ROOT, SHARED_SCRIPTS, pick

SHARED_FILES = [
    "scripts/main.gd",
    "scripts/ui/hud.gd",
    "scripts/world/world.gd",
    "tests/test_base.gd",
    "tests/test_runner.gd",
    "project.godot",
    ".github/workflows/godot-tests.yml",
    "tools/affected_areas.py",
]

# Areas that test only shared scripts. smoke runs with every selection.
AREAS_WITHOUT_AN_ENTRY = {"big_water", "camera", "game_rules", "milestones", "overdrive", "smoke"}


class AffectedAreasTests(unittest.TestCase):
    def test_mapped_file(self):
        self.assertEqual(pick(["scripts/world/poi_view.gd"]), "game_version,poi")

    def test_several_files_give_the_union(self):
        files = ["scripts/ui/trade_dialog.gd", "scripts/world/finds_view.gd", "scripts/world/finds_view.gd.uid"]
        self.assertEqual(pick(files), "finds,four_players,game_version,menus,trade,trade_items")

    def test_areas_that_read_a_whole_folder_join_its_mapped_files(self):
        for pattern in AREAS_BY_PATH:
            if not pattern.startswith("scripts/"):
                continue  # only scripts take folder areas
            areas = pick([pattern.replace("*", "x")]).split(",")
            with self.subTest(pattern):
                self.assertIn("game_version", areas)
                if pattern.startswith("scripts/ui/"):
                    self.assertIn("menus", areas)

    def test_shared_file_runs_everything(self):
        for path in SHARED_FILES:
            with self.subTest(path):
                self.assertEqual(pick(["scripts/ui/trade_dialog.gd", path]), "all")

    def test_file_without_an_entry_runs_everything(self):
        self.assertEqual(pick(["scripts/ui/trade_dialog.gd", "scripts/world/a_new_file.gd"]), "all")

    def test_test_file_runs_its_area(self):
        self.assertEqual(pick(["tests/features/test_trade.gd"]), "trade")

    def test_capture_tool_runs_the_areas_that_reach_it(self):
        sources = {file: file.read_text(encoding="utf-8") for file in ROOT.glob("tests/**/*.gd")
                   if file.name != "test_runner.gd"}  # it runs with every selection
        reached = [ROOT / "tests/screenshot.gd"]
        for file in reached:
            names = [re.escape(f"res://{file.relative_to(ROOT).as_posix()}")]
            names += re.findall(r"^class_name (\w+)", sources[file], re.MULTILINE)
            uses = re.compile(rf"\b(?:{'|'.join(names)})\b")
            reached.extend(user for user, text in sources.items() if user not in reached and uses.search(text))
        areas = sorted(file.stem.removeprefix("test_") for file in reached if file.parent != ROOT / "tests")
        self.assertEqual(pick(["tests/screenshot.gd"]).split(","), areas)

    def test_inherited_test_file_runs_the_areas_that_extend_it(self):
        areas = pick(["tests/features/test_requests.gd"]).split(",")
        self.assertEqual(areas, ["four_players", "prediction", "requests"])

    def test_documentation_alone_runs_everything(self):
        for files in (["README.md"], ["docs/audio-credits.md"], ["COLLABORATION.md", "README.md"], []):
            with self.subTest(files):
                self.assertEqual(pick(files), "all")

    def test_documentation_beside_a_mapped_file_adds_only_the_areas_that_read_it(self):
        self.assertEqual(pick(["COLLABORATION.md", "scripts/world/poi_view.gd"]), "game_version,poi")
        self.assertEqual(pick(["README.md", "scripts/world/poi_view.gd"]), "game_version,gamepad,poi")

    def test_table_names_every_area_of_the_runner(self):
        table = [*AREAS_BY_PATH.values(), *affected_areas.AREAS_BY_FOLDER.values()]
        named = {name for areas in table for name in areas.split()}
        self.assertEqual(affected_areas.runner_areas() - named, AREAS_WITHOUT_AN_ENTRY,
                         "add a new area to the entries of the scripts it tests")
        self.assertEqual(named - affected_areas.runner_areas(), set())

    def test_every_script_is_mapped_or_shared(self):
        scripts = [file.relative_to(ROOT).as_posix() for file in ROOT.glob("scripts/**/*.gd")]
        entries = {path: [p for p in AREAS_BY_PATH if fnmatch.fnmatchcase(path, p)] for path in scripts}
        self.assertEqual([path for path in scripts if not entries[path] and path not in SHARED_SCRIPTS], [],
                         "add an entry to AREAS_BY_PATH, or to SHARED_SCRIPTS")
        self.assertEqual([path for path in scripts if entries[path] and path in SHARED_SCRIPTS], [], "in both")
        self.assertEqual([path for path, found in entries.items() if len(found) > 1], [], "in two entries")
        self.assertEqual(sorted(set(SHARED_SCRIPTS) - set(scripts)), [], "shared scripts that do not exist")

    def test_shared_script_runs_everything(self):
        for path in SHARED_SCRIPTS:
            with self.subTest(path):
                self.assertEqual(pick([path]), "all")

    def test_folder_entry_covers_its_files_and_subfolders(self):
        for folder in ("scripts/audio", "scripts/ui/menu"):
            with self.subTest(folder):
                areas = pick([f"{folder}/a_new_file.gd"])
                self.assertNotEqual(areas, "all")
                self.assertEqual(pick([f"{folder}/deeper/a_new_file.gd"]), areas)

    def test_every_pattern_matches_a_file(self):
        self.assertEqual([pattern for pattern in AREAS_BY_PATH if not any(ROOT.glob(pattern))], [])

    def test_every_entry_fits_one_job(self):
        for pattern in AREAS_BY_PATH:
            with self.subTest(pattern):
                # A document alone runs everything, so it is checked beside one small script.
                beside = ["scripts/world/poi_view.gd"] if pattern.endswith(".md") else []
                self.assertNotEqual(pick([pattern.replace("*", "x"), *beside]), "all")

    def test_selection_too_long_for_one_job_runs_everything(self):
        self.assertEqual(pick([pattern.replace("*", "x") for pattern in AREAS_BY_PATH]), "all")


if __name__ == "__main__":
    unittest.main()
