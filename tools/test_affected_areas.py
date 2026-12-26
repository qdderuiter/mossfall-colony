"""The table that picks a pull request's test areas, checked against the repository it describes."""

import fnmatch
import re
import tempfile
import unittest
from pathlib import Path

import affected_areas
from affected_areas import AREAS_BY_PATH, ROOT, SHARED_SCRIPTS, SWEEP_SCRIPTS, pick, runs_art, runs_sweeps

SHARED_FILES = [
    "scripts/main.gd",
    "scripts/ui/hud.gd",
    "scripts/world/world.gd",
    "tests/test_base.gd",
    "tests/test_runner.gd",
    "project.godot",
    ".github/workflows/godot-tests.yml",
    ".github/actions/setup-godot/action.yml",
    "tools/affected_areas.py",
    "tools/area_keys.py",
    "tools/blender/export_glb.py",
    "tools/branding/render_brand.gd",
    "export_presets.cfg",
    "docs/art-direction/mockups/238.jpg",
]

FILES_OUTSIDE_THE_GAME = [
    ".claude/skills/verify-planet-colony/verify.ps1",
    ".github/workflows/changelog.yml",
    "CHANGELOG.md",
    "COLLABORATION.md",
    "docs/audit/inventory.csv",
    "docs/evidence/311/motion.webp",
    "release.cmd",
    "tools/lint_repo.py",
    "tools/local-compute.ps1",
    "tools/mossfall-tools/src/main.rs",
]

# Areas that test only shared scripts. smoke runs with every selection.
AREAS_WITHOUT_AN_ENTRY = {"big_water", "big_water_sweep", "declared_scripts", "find_sweep",
                          "framing_palm_sweep", "game_rules", "milestones", "overdrive", "pod_room_sweep",
                          "smoke", "start_area_sweep", "start_rock_sweep", "sweep_scripts"}


class AffectedAreasTests(unittest.TestCase):
    def test_mapped_file(self):
        self.assertEqual(pick(["scripts/world/poi_view.gd"]), "game_version,poi")

    def test_several_files_give_the_union(self):
        files = ["scripts/ui/trade_dialog.gd", "scripts/world/finds_view.gd", "scripts/world/finds_view.gd.uid"]
        self.assertEqual(pick(files), "dialog_style,finds,four_players,game_version,menus,trade,trade_items")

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
        self.assertEqual(pick(["tests/sweeps/test_vent_sweep.gd"]), "vent_sweep")

    def runs_every_area(self, path, root=ROOT):
        return pick([path], root) == "all" and runs_sweeps([path], root) and runs_art([path], root)

    def test_changed_test_file_that_the_runner_loads_runs_every_area(self):
        runner = (ROOT / "tests/test_runner.gd").read_text(encoding="utf-8")
        named = re.findall(r'preload\("res://(tests/\w+/test_\w+\.gd)"\)', runner)
        self.assertIn("tests/art/test_models.gd", named)
        for path in named:
            for changed in (path, f"{path}.uid"):
                with self.subTest(changed):
                    self.assertTrue(self.runs_every_area(changed))

    def test_deleted_test_file_that_the_runner_loads_runs_every_area(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            for tier in ("art", "features"):
                (root / "tests" / tier).mkdir(parents=True)
            (root / "tests/test_runner.gd").write_text(
                (ROOT / "tests/test_runner.gd").read_text(encoding="utf-8")
                + 'const A := preload("res://tests/features/test_alpha.gd")\n', encoding="utf-8")
            (root / "tests/features/test_alpha.gd").write_text('extends "res://tests/features/test_beta.gd"\n', encoding="utf-8")
            (root / "tests/features/test_gamma.gd").touch()
            for path in ("tests/art/test_models.gd", "tests/features/test_beta.gd"):  # neither is on disk
                for deleted in (path, f"{path}.uid"):
                    with self.subTest(deleted):
                        self.assertTrue(self.runs_every_area(deleted, root))
            self.assertTrue(self.runs_every_area("tests/features/test_alpha.gd", root))
            self.assertEqual(pick(["tests/features/test_gamma.gd"], root), "gamma")

    def test_other_files_do_not_run_the_art_tier(self):
        self.assertFalse(runs_art(["tests/art/test_sky.gd", "tests/features/test_hud.gd", "scripts/ui/hud.gd"]))

    def test_power_cable_test_runs_the_art_tier(self):
        self.assertTrue(runs_art(["tests/test_power_cable.py"]))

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

    def test_test_file_that_script_errors_runs_also_runs_script_errors(self):
        """test_script_errors.gd starts the runner with area= (which adds smoke) and test=."""
        source = (ROOT / "tests/core/test_script_errors.gd").read_text(encoding="utf-8")
        areas = {"smoke", *re.findall(r'"area=(\w+)"', source)}
        tests = re.compile(rf"^func _test_(?:{'|'.join(re.findall(r'"test=(\w+)"', source))})\(", re.MULTILINE)
        run = [file for file in ROOT.glob("tests/*/test_*.gd")
               if file.stem.removeprefix("test_") in areas or tests.search(file.read_text(encoding="utf-8"))]
        self.assertLessEqual({"smoke", "gear", "rover", "four_players", "save", "depots", "building"},
                             {file.stem.removeprefix("test_") for file in run})
        for file in run:
            with self.subTest(file.name):
                self.assertIn("script_errors", pick([file.relative_to(ROOT).as_posix()]).split(","))

    def test_files_outside_the_game_run_nothing(self):
        for path in FILES_OUTSIDE_THE_GAME:
            with self.subTest(path):
                self.assertTrue((ROOT / path).is_file())
                self.assertEqual(pick([path]), "none")
        self.assertEqual(pick(FILES_OUTSIDE_THE_GAME), "none")

    def test_file_outside_the_game_adds_nothing_to_a_mapped_file(self):
        self.assertEqual(pick([*FILES_OUTSIDE_THE_GAME, "scripts/world/poi_view.gd"]), "game_version,poi")

    def test_no_file_that_the_game_or_a_test_reads_runs_nothing(self):
        read = {path for folder in ("scripts", "tests") for file in ROOT.glob(f"{folder}/**/*.gd")
                for path in re.findall(r'"res://((?!scripts/|assets/)[^"]+\.\w+)"', file.read_text(encoding="utf-8"))}
        self.assertIn("docs/audio-credits.md", read)
        self.assertEqual([path for path in sorted(read) if pick([path]) == "none"], [])

    def test_empty_list_runs_everything(self):
        self.assertEqual(pick([]), "all")

    def test_documentation_alone_runs_the_areas_that_read_it(self):
        self.assertEqual(pick(["docs/audio-credits.md"]), "audio")
        self.assertEqual(pick(["COLLABORATION.md", "README.md"]), "gamepad")

    def test_documentation_beside_a_mapped_file_adds_only_the_areas_that_read_it(self):
        self.assertEqual(pick(["COLLABORATION.md", "scripts/world/poi_view.gd"]), "game_version,poi")
        self.assertEqual(pick(["README.md", "scripts/world/poi_view.gd"]), "game_version,gamepad,poi")

    def test_runner_areas_are_the_test_files_in_the_tier_folders(self):
        in_folders = {file.name.removeprefix("test_").removesuffix(".gd") for tier in ("core", "features", "art", "sweeps")
                      for file in (ROOT / "tests" / tier).iterdir() if re.fullmatch(r"test_\w+\.gd", file.name)}
        self.assertEqual(affected_areas.runner_areas(), in_folders)
        with tempfile.TemporaryDirectory() as folder:  # holds no test_runner.gd, so a read of it would fail
            for path in ("core/test_alpha.gd", "core/test_alpha.gd.uid", "core/helper.gd", "features/test_beta.gd",
                         "art/test_gamma.gd", "sweeps/test_delta.gd", "test_base.gd"):
                file = Path(folder, "tests", path)
                file.parent.mkdir(parents=True, exist_ok=True)
                file.touch()
            self.assertEqual(affected_areas.runner_areas(Path(folder)), {"alpha", "beta", "gamma", "delta"})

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
                self.assertNotIn(pick([pattern.replace("*", "x")]), ("all", "none"))

    def test_selection_too_long_for_one_job_runs_everything(self):
        self.assertEqual(pick([pattern.replace("*", "x") for pattern in AREAS_BY_PATH]), "all")

    def test_hud_alone_runs_the_full_tiers_without_the_sweeps(self):
        self.assertEqual(pick(["scripts/ui/hud.gd"]), "all")
        self.assertFalse(runs_sweeps(["scripts/ui/hud.gd"]))

    def test_world_generator_runs_the_sweeps(self):
        self.assertTrue(runs_sweeps(["scripts/world/world_gen.gd"]))
        self.assertTrue(runs_sweeps(["scripts/ui/hud.gd", "scripts/world/world_gen.gd.uid"]))

    def test_every_sweep_script_runs_the_sweeps(self):
        for path in SWEEP_SCRIPTS:
            with self.subTest(path):
                self.assertTrue((ROOT / path).is_file())
                self.assertTrue(runs_sweeps([path]))

    def test_file_of_an_unknown_kind_runs_the_sweeps(self):
        for path in ("project.godot", ".github/workflows/godot-tests.yml", "tools/affected_areas.py", "tests/test_base.gd",
                     "scenes/main.tscn", "assets/worlds/ores.json"):
            with self.subTest(path):
                self.assertTrue(runs_sweeps(["scripts/ui/hud.gd", path]))
        self.assertTrue(runs_sweeps([]))

    def test_assets_other_tests_and_documents_do_not_run_the_sweeps(self):
        files = ["assets/models/items/hand_scanner.glb", "assets/models/items/hand_scanner.glb.import",
                 "tools/blender/export_glb.py", "tests/features/test_hud.gd", "COLLABORATION.md", "scripts/ui/hud.gd"]
        self.assertFalse(runs_sweeps(files))

    def test_changed_sweep_runs_in_a_full_run(self):
        self.assertTrue(runs_sweeps(["tests/sweeps/test_vent_sweep.gd", "scripts/ui/hud.gd"]))


if __name__ == "__main__":
    unittest.main()
