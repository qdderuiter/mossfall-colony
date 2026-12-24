"""The table that picks a pull request's test areas, checked against the repository it describes."""

import fnmatch
import unittest

import affected_areas
from affected_areas import AREAS_BY_PATH, ROOT, pick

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


class AffectedAreasTests(unittest.TestCase):
    def test_mapped_file(self):
        self.assertEqual(pick(["scripts/ui/trade_dialog.gd"]), "trade")

    def test_several_files_give_the_union(self):
        files = ["scripts/ui/trade_dialog.gd", "scripts/npc/barks.gd", "scripts/npc/barks.gd.uid"]
        self.assertEqual(pick(files), "barks,trade")

    def test_shared_file_runs_everything(self):
        for path in SHARED_FILES:
            with self.subTest(path):
                self.assertEqual(pick(["scripts/ui/trade_dialog.gd", path]), "all")

    def test_file_without_an_entry_runs_everything(self):
        self.assertEqual(pick(["scripts/ui/trade_dialog.gd", "scripts/world/a_new_file.gd"]), "all")

    def test_test_file_runs_its_area(self):
        self.assertEqual(pick(["tests/features/test_trade.gd"]), "trade")

    def test_inherited_test_file_runs_the_areas_that_extend_it(self):
        areas = pick(["tests/features/test_requests.gd"]).split(",")
        self.assertEqual(areas, ["four_players", "prediction", "requests"])

    def test_documentation_alone_runs_everything(self):
        self.assertEqual(pick(["README.md"]), "all")

    def test_documentation_beside_a_mapped_file_adds_nothing(self):
        self.assertEqual(pick(["README.md", "scripts/ui/trade_dialog.gd"]), "trade")

    def test_table_names_only_areas_of_the_runner(self):
        named = {name for areas in AREAS_BY_PATH.values() for name in areas.split()}
        self.assertEqual(named - affected_areas.runner_areas(), set())

    def test_every_pattern_matches_a_file(self):
        files = [path.relative_to(ROOT).as_posix() for folder in ("scripts", "docs") for path in (ROOT / folder).rglob("*")]
        self.assertEqual([p for p in AREAS_BY_PATH if not any(fnmatch.fnmatchcase(f, p) for f in files)], [])

    def test_every_entry_fits_one_job(self):
        for pattern in AREAS_BY_PATH:
            with self.subTest(pattern):
                self.assertNotEqual(pick([pattern.replace("*", "x")]), "all")

    def test_selection_too_long_for_one_job_runs_everything(self):
        self.assertEqual(pick([pattern.replace("*", "x") for pattern in AREAS_BY_PATH]), "all")


if __name__ == "__main__":
    unittest.main()
