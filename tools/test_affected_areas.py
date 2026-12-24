"""The table that picks a pull request's test areas, checked against the repository it describes."""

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
        self.assertEqual(pick(["scripts/world/poi_view.gd"]), "game_version,poi")

    def test_several_files_give_the_union(self):
        files = ["scripts/ui/trade_dialog.gd", "scripts/npc/barks.gd", "scripts/npc/barks.gd.uid"]
        self.assertEqual(pick(files), "barks,game_version,menus,trade")

    def test_areas_that_read_a_whole_folder_join_its_mapped_files(self):
        for pattern in AREAS_BY_PATH:
            areas = pick([pattern.replace("*", "x"), "scripts/npc/barks.gd"]).split(",")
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

    def test_inherited_test_file_runs_the_areas_that_extend_it(self):
        areas = pick(["tests/features/test_requests.gd"]).split(",")
        self.assertEqual(areas, ["four_players", "prediction", "requests"])

    def test_documentation_alone_runs_everything(self):
        for files in (["README.md"], ["docs/audio-credits.md"], ["COLLABORATION.md", "README.md"], []):
            with self.subTest(files):
                self.assertEqual(pick(files), "all")

    def test_documentation_beside_a_mapped_file_adds_only_the_areas_that_read_it(self):
        self.assertEqual(pick(["COLLABORATION.md", "scripts/npc/barks.gd"]), "barks,game_version")
        self.assertEqual(pick(["README.md", "scripts/npc/barks.gd"]), "barks,game_version,gamepad")

    def test_table_names_only_areas_of_the_runner(self):
        table = [*AREAS_BY_PATH.values(), *affected_areas.AREAS_BY_FOLDER.values()]
        named = {name for areas in table for name in areas.split()}
        self.assertEqual(named - affected_areas.runner_areas(), set())

    def test_every_pattern_matches_a_file(self):
        self.assertEqual([pattern for pattern in AREAS_BY_PATH if not any(ROOT.glob(pattern))], [])

    def test_every_entry_fits_one_job(self):
        for pattern in AREAS_BY_PATH:
            with self.subTest(pattern):
                self.assertNotEqual(pick([pattern.replace("*", "x"), "scripts/npc/barks.gd"]), "all")

    def test_selection_too_long_for_one_job_runs_everything(self):
        self.assertEqual(pick([pattern.replace("*", "x") for pattern in AREAS_BY_PATH]), "all")


if __name__ == "__main__":
    unittest.main()
