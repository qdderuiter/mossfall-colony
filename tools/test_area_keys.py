"""The key of a test area, checked in a small repository against the picker's own answers, and the store of passed keys."""

import json
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from affected_areas import ROOT, pick, runner_areas, runs_sweeps
from area_keys import area_keys, ci_jobs_left, plan, record, results, stored_passes

GODOT = "4.8.stable.official"
SWEEPS = {file.stem.removeprefix("test_") for file in ROOT.glob("tests/sweeps/test_*.gd")}

ENTRY = "scripts/world/poi_view.gd"
ENTRY_THE_SWEEPS_LOAD = "scripts/world/world_light.gd"
SHARED = "scripts/ui/hud.gd"
PARENT_TEST = "tests/features/test_requests.gd"
TEST_IN_THE_RUNNER = "tests/art/test_models.gd"
ASSET = "assets/models/items/hand_scanner.glb"
DOCUMENT = "docs/plan.md"
NEW_SCRIPT = "scripts/world/a_new_file.gd"
RUN_EVERYTHING = [SHARED, ASSET, f"{ASSET}.import", "project.godot", ".github/workflows/godot-tests.yml",
                  "tests/test_runner.gd", "tests/test_base.gd", "tools/affected_areas.py", "tools/area_keys.py",
                  NEW_SCRIPT, TEST_IN_THE_RUNNER]
FILES = [ENTRY, f"{ENTRY}.uid", ENTRY_THE_SWEEPS_LOAD, DOCUMENT, "docs/audio-credits.md", *RUN_EVERYTHING]


class AreaKeysTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(ignore_cleanup_errors=True)
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        for path in FILES:
            self.write(path, "first")
        for file in ROOT.glob("tests/*/test_*.gd"):  # every area, so that pick() names no area without a key
            self.write(file.relative_to(ROOT).as_posix(), "")
        for heir in ("prediction", "four_players"):
            self.write(f"tests/features/test_{heir}.gd", f'extends "res://{PARENT_TEST}"')
        for path in (".gitignore", "tests/test_runner.gd", "tools/affected_areas.py", "tools/area_keys.py"):
            shutil.copy(ROOT / path, self.root / path)
        self.git("init", "-q")
        self.commit()
        self.areas = runner_areas(self.root)
        self.before = area_keys(GODOT, self.root)

    def write(self, path, text):
        file = self.root / path
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text(text, encoding="utf-8", newline="\n")

    def edit(self, path):
        with (self.root / path).open("a", encoding="utf-8", newline="\n") as file:
            file.write("\n# edited\n")

    def git(self, *args):
        command = ["git", "-C", str(self.root), "-c", "user.name=t", "-c", "user.email=t@example.com",
                   "-c", "commit.gpgsign=false", *args]
        return subprocess.run(command, check=True, capture_output=True, text=True).stdout

    def commit(self):
        self.git("add", "-A")
        self.git("commit", "-q", "-m", "files")

    def changed(self):
        """The areas whose key differs from the last call, or from the committed files."""
        now = area_keys(GODOT, self.root)
        areas = {area for area in now if now[area] != self.before.get(area)}
        self.before = now
        return areas

    def picked(self, path):
        answer = pick([path], self.root)
        return {"all": self.areas, "none": set()}.get(answer, set(answer.split(",")))

    def test_every_area_has_a_key(self):
        self.assertEqual(set(self.before), self.areas)
        self.assertEqual(self.changed(), set())

    def test_changed_file_changes_the_keys_that_the_picker_names(self):
        for path, areas in {ENTRY: {"game_version", "poi"},
                            f"{ENTRY}.uid": {"game_version", "poi"},
                            PARENT_TEST: {"four_players", "prediction", "requests"},
                            "tests/features/test_four_players.gd": {"four_players", "script_errors"},
                            "docs/audio-credits.md": {"audio"},
                            DOCUMENT: set()}.items():
            with self.subTest(path):
                self.edit(path)
                self.assertEqual(self.picked(path), areas)
                self.assertEqual(self.changed(), areas)

    def test_file_that_runs_everything_changes_every_key(self):
        for path in RUN_EVERYTHING:
            with self.subTest(path):
                self.edit(path)
                self.assertEqual(self.picked(path), self.areas)
                self.assertEqual(self.changed(), self.areas)

    def test_script_that_the_sweeps_load_also_changes_the_sweep_keys(self):
        self.assertTrue(runs_sweeps([ENTRY_THE_SWEEPS_LOAD]))
        self.assertFalse(self.picked(ENTRY_THE_SWEEPS_LOAD) & SWEEPS)
        self.edit(ENTRY_THE_SWEEPS_LOAD)
        self.assertEqual(self.changed(), self.picked(ENTRY_THE_SWEEPS_LOAD) | SWEEPS)

    def test_commit_does_not_change_a_key(self):
        self.edit(ENTRY)
        self.assertEqual(self.changed(), {"game_version", "poi"})
        self.commit()
        self.assertEqual(self.changed(), set())

    def test_edit_that_the_index_hides_changes_the_keys(self):
        self.git("update-index", "--assume-unchanged", ENTRY)
        self.edit(ENTRY)
        self.assertEqual(self.changed(), {"game_version", "poi"})

    def test_new_moved_and_deleted_files_change_the_keys(self):
        self.write("scripts/world/another_new_file.gd", "first")
        self.assertEqual(self.changed(), self.areas)
        (self.root / ENTRY).unlink()
        self.assertEqual(self.changed(), {"game_version", "poi"})
        (self.root / SHARED).rename(self.root / "scripts/ui/hud_2.gd")
        self.assertEqual(self.changed(), self.areas)

    def test_deleted_test_file_that_the_runner_loads_changes_every_other_key(self):
        (self.root / TEST_IN_THE_RUNNER).unlink()
        self.assertEqual(self.changed(), self.areas - {"models"})

    def test_file_that_a_sparse_checkout_leaves_out_keeps_its_place_in_the_keys(self):
        self.git("sparse-checkout", "set", "tools", "tests")
        self.assertFalse((self.root / SHARED).exists())
        self.assertEqual(self.changed(), set())
        blob = self.git("hash-object", "-w", "tests/test_runner.gd").strip()  # any other content
        self.git("update-index", "--cacheinfo", f"100644,{blob},{SHARED}")
        self.git("update-index", "--skip-worktree", SHARED)
        self.assertFalse((self.root / SHARED).exists())
        self.assertEqual(self.changed(), self.areas)

    def test_repository_inside_this_one_is_an_error_unless_it_is_outside_the_game(self):
        self.git("init", "-q", ".claude/worktrees/other")
        self.assertEqual(self.changed(), set())
        self.git("init", "-q", "addons/other")
        with self.assertRaisesRegex(ValueError, "addons/other/"):
            area_keys(GODOT, self.root)

    def test_another_godot_version_changes_every_key(self):
        other = area_keys("4.9.stable.official", self.root)
        self.assertEqual([area for area in self.areas if other[area] == self.before[area]], [])

    def test_empty_godot_version_is_an_error(self):
        with self.assertRaises(ValueError):
            area_keys("\n", self.root)

    def test_line_added_to_the_table_changes_the_keys(self):
        def keys():
            command = [sys.executable, str(self.root / "tools/area_keys.py"), GODOT]
            output = subprocess.run(command, check=True, capture_output=True, text=True).stdout
            return dict(line.split() for line in output.splitlines())

        without_the_line = keys()
        self.assertEqual(without_the_line, self.before)
        picker = self.root / "tools/affected_areas.py"
        table = "AREAS_BY_PATH = {\n"
        text = picker.read_text(encoding="utf-8")
        self.assertEqual(text.count(table), 1)
        self.write("tools/affected_areas.py", text.replace(table, f'{table}    "{NEW_SCRIPT}": "poi",\n'))
        with_the_line = keys()
        self.assertEqual({area for area in self.areas if with_the_line[area] != without_the_line[area]}, self.areas)
        self.edit(NEW_SCRIPT)  # ran everything before the line
        edited = keys()
        self.assertEqual({area for area in self.areas if edited[area] != with_the_line[area]}, {"game_version", "poi"})

    def test_edit_after_a_full_pass_runs_only_the_areas_the_picker_names(self):
        store = self.root / "passes.tmp"  # ignored by git, like the real store, which is outside the repository
        record(store, self.before, self.before, [run_log(self.areas)])
        self.assertEqual(plan(self.before, stored_passes(store), self.areas), (set(), self.areas))
        # The sweeps are the picker's second rule, and smoke runs with every selection.
        for path, sweeps in {ENTRY: set(), ENTRY_THE_SWEEPS_LOAD: SWEEPS}.items():
            with self.subTest(path):
                original = (self.root / path).read_bytes()
                self.edit(path)
                named = self.picked(path) | sweeps | {"smoke"}
                self.assertEqual(plan(area_keys(GODOT, self.root), stored_passes(store), self.areas),
                                 (named, self.areas - named))
                (self.root / path).write_bytes(original)

    def test_command_line_plans_records_and_skips(self):
        store, keys, log = (self.root / f"{name}.tmp" for name in ("passes", "keys", "log"))

        def tool(*args):
            command = [sys.executable, str(self.root / "tools/area_keys.py"), GODOT, "--store", store, "--keys", keys, *args]
            return subprocess.run(command, check=True, capture_output=True, text=True).stdout.split("\n")

        self.assertEqual(tool("--plan", "--areas=Poi, trade")[:2], ["poi,smoke,trade", ""])
        log.write_text(run_log(["smoke", "poi", "trade"]), encoding="utf-8")
        self.edit(ENTRY)
        self.assertEqual(tool("--record", log)[:2], ["stored: 2 areas passed on these files",
                                                    "not stored, their files changed during the run: poi"])
        self.assertEqual(tool("--plan", "--areas=poi,trade")[:2], ["poi,smoke", "trade"])
        self.assertEqual(tool("--plan", "--areas=trade")[:2], ["", "smoke,trade"])
        self.assertEqual(tool("--plan", "--areas=trade", "--no-skip")[:2], ["smoke,trade", ""])
        self.assertEqual(set(tool("--plan", "--tier=sweeps")[0].split(",")), SWEEPS | {"smoke"})

    def test_command_line_of_the_ci_workflow(self):
        store, log = self.root / "passes.tmp", self.root / "log.tmp"

        def tool(*args):
            command = [sys.executable, str(self.root / "tools/area_keys.py"), "ci", "--store", store, *args]
            return subprocess.run(command, check=True, capture_output=True, text=True)

        jobs = '[{"name":"affected","args":"area=poi,trade"}]'
        self.assertEqual(json.loads(tool("--ci-jobs", jobs).stdout), json.loads(jobs))
        log.write_text(run_log(["smoke", "poi", "trade"], failed=["poi"]), encoding="utf-8")
        self.assertEqual(tool("--forget-failed", "--record", log).stdout.splitlines(),
                         ["stored: 2 areas passed on these files", "not stored, they did not pass: poi"])
        second = tool("--ci-jobs", jobs)
        self.assertEqual(second.stdout, '[{"name":"affected","args":"area=poi shard=1/1"}]\n')
        self.assertEqual(second.stderr, "skipped, passed before on the same files: trade\n")
        log.write_text(run_log(["smoke", "poi"]), encoding="utf-8")
        tool("--forget-failed", "--record", log)
        self.assertEqual(tool("--ci-jobs", jobs).stdout, "[]\n")
        self.edit(DOCUMENT)
        self.assertEqual(tool("--ci-jobs", jobs).stdout, "[]\n")
        self.edit(ENTRY)
        self.assertEqual(tool("--ci-jobs", jobs).stdout, '[{"name":"affected","args":"area=poi shard=1/1"}]\n')
        log.write_text(run_log(["smoke", "poi"], failed=["poi"]), encoding="utf-8")
        tool("--forget-failed", "--record", log)
        self.assertEqual(set(stored_passes(store)), {"smoke", "trade"})


def run_log(areas, failed=()):
    """What tools/local-compute.ps1 logs for a run of tests/test_runner.gd."""
    lines = ["Godot Engine v4.8.stable.official"]
    for index, area in enumerate(areas):
        lines += [f"[{index + 1}/{len(areas)}] {area}", f"Area: {area}", "  ok something"]
        lines += ["[stderr]   FAIL failed on purpose"] if area in failed else []
    lines += [f"FAILED AREAS: {','.join(failed)}", "", f"{len(failed)} FAILED"] if failed else ["", "ALL PASSED"]
    return "\n".join([*lines, f"=== [2026-12-25T07:10:46] EXIT {1 if failed else 0} ===", ""])


class PassStoreTests(unittest.TestCase):
    KEYS = {"smoke": "s1", "gear": "g1", "poi": "p1"}

    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.store = Path(temp.name) / "passes.sqlite"

    def record(self, *logs, now=None):
        record(self.store, self.KEYS, now or self.KEYS, logs)
        return stored_passes(self.store)

    def test_passed_areas_are_stored_with_their_key(self):
        self.assertEqual(self.record(run_log(["smoke", "gear"]), run_log(["smoke", "poi"])), self.KEYS)

    def test_run_with_failed_area_selftest_stores_no_area(self):
        # The end of the log of `area=gear selftest=failed_area`: a check fails in every area.
        self.assertEqual(self.record(run_log(["smoke", "gear"], failed=["smoke", "gear"])), {})

    def test_area_that_failed_is_stored_only_after_it_passed_again(self):
        shards = [run_log(["smoke", "gear"], failed=["smoke"]), run_log(["smoke", "poi"])]
        self.assertEqual(self.record(*shards), {"gear": "g1", "poi": "p1"})
        self.assertEqual(self.record(run_log(["smoke"])), self.KEYS)

    def test_failure_forgets_a_pass_on_the_same_files_only(self):
        self.record(run_log(["smoke", "gear"]))
        failed = run_log(["smoke", "gear"], failed=["gear"])
        other_files = {**self.KEYS, "gear": "g2"}
        record(self.store, other_files, other_files, [failed])
        self.assertEqual(stored_passes(self.store), {"smoke": "s1", "gear": "g1"})
        self.assertEqual(self.record(failed), {"smoke": "s1"})

    def test_failure_forgets_every_pass_of_the_area_when_asked(self):
        self.record(run_log(["smoke", "gear", "poi"]))
        other_files = {**self.KEYS, "gear": "g2"}
        record(self.store, other_files, other_files, [run_log(["smoke", "gear"], failed=["gear"])], forget_failed=True)
        self.assertEqual(stored_passes(self.store), {"smoke": "s1", "poi": "p1"})

    def test_run_that_did_not_finish_cleanly_proves_nothing(self):
        passed = run_log(["smoke", "gear"])
        failed = run_log(["smoke", "gear"], failed=["gear"])
        for name, log in {
                "stopped from outside": passed.split("ALL PASSED")[0],
                "time limit": passed.replace("EXIT 0 ===", "TIMEOUT: stopped ==="),
                "crash on quit": passed.replace("EXIT 0", "EXIT -1073741819"),
                "crash after a failed check": failed.replace("EXIT 1", "EXIT -1073741819"),
                "no result": passed.replace("ALL PASSED", ""),
                "script error": passed.replace("  ok something", "[stderr] SCRIPT ERROR: Invalid call", 1),
                "failure outside an area": failed.replace("FAILED AREAS: gear", "")}.items():
            with self.subTest(name):
                self.assertEqual(results(log), ({"smoke", "gear"}, set()))

    def test_script_error_in_a_failed_run_proves_nothing(self):
        error = "[stderr] SCRIPT ERROR: Out of bounds get index '0' (on base: 'Array[int]')\n"
        counted = "[stderr]   FAIL script error at res://tests/features/test_gear.gd:9 Out of bounds get index '0'\n"
        verdict = "FAILED AREAS: gear"
        failed = run_log(["smoke", "gear", "poi"], failed=["gear"])
        for name, log in {
                # A timer of an earlier area can fail while a later one runs, and the runner charges it to the later one.
                "one that the runner counted": failed.replace(verdict, error + counted + verdict),
                "while the tree is freed": failed.replace("=== [", error + "=== [")}.items():
            with self.subTest(name):
                self.assertEqual(results(log), ({"smoke", "gear", "poi"}, set()))

    def test_area_whose_files_changed_during_the_run_is_not_stored(self):
        self.assertEqual(self.record(run_log(["smoke", "gear"]), now={**self.KEYS, "gear": "g2"}), {"smoke": "s1"})

    def test_run_of_single_tests_proves_no_area(self):
        self.assertEqual(self.record("Area: gear\n  ok something\n\nALL PASSED\n=== [t] EXIT 0 ===\n"), {})

    def test_unknown_area_is_run_so_that_the_runner_reports_it(self):
        self.assertEqual(plan(self.KEYS, self.KEYS, {"gaer"}), ({"gaer", "smoke"}, set()))


class CiJobsTests(unittest.TestCase):
    CORE = [{"name": f"core-{shard}", "args": f"tier=core shard={shard}/2"} for shard in (1, 2)]
    FEATURES = [{"name": f"features-{shard}", "args": f"tier=features shard={shard}/5"} for shard in range(1, 6)]
    ART = [{"name": "art", "args": "tier=art"}]
    FULL = CORE + FEATURES + [{"name": "sweeps-1", "args": "tier=sweeps"}]
    KEYS = {area: "now" for area in runner_areas()}

    def left(self, jobs, not_passed):
        """The jobs left when every area but these passed on the same files."""
        passes = {area: "before" if area in not_passed else "now" for area in self.KEYS}
        return ci_jobs_left(jobs, self.KEYS, passes)[0]

    @staticmethod
    def areas_in(tier):
        return {file.stem.removeprefix("test_") for file in ROOT.glob(f"tests/{tier}/test_*.gd")}

    def test_empty_store_keeps_every_job(self):
        self.assertEqual(ci_jobs_left(self.FULL + self.ART, self.KEYS, {}), (self.FULL + self.ART, set()))

    def test_nothing_is_left_when_every_area_passed(self):
        self.assertEqual(self.left(self.FULL + self.ART, set()), [])

    def test_area_that_did_not_pass_runs_alone_in_one_job(self):
        self.assertEqual(self.left(self.FULL, {"gear"}), [{"name": "features-1", "args": "area=gear shard=1/1"}])

    def test_smoke_runs_alone_when_only_smoke_did_not_pass(self):
        self.assertEqual(self.left(self.FULL, {"smoke"}), [{"name": "core-1", "args": "area=smoke"}])

    def test_smoke_only_selection_is_skipped_when_smoke_passed(self):
        jobs = [{"name": "affected", "args": "area=smoke"}]
        self.assertEqual(self.left(jobs, set()), [])
        self.assertEqual(self.left(jobs, {"smoke"}), jobs)

    def test_tier_with_areas_that_passed_takes_fewer_shards_and_the_others_stay_whole(self):
        some = set(sorted(self.areas_in("features"))[::2])
        jobs = self.left(self.FULL, some | self.areas_in("core"))
        self.assertEqual(jobs[:2], self.CORE)
        count = len(jobs) - 2
        self.assertIn(count, (2, 3, 4))
        area = f"area={','.join(sorted(some))}"
        self.assertEqual(jobs[2:], [{"name": f"features-{shard}", "args": f"{area} shard={shard}/{count}"}
                                    for shard in range(1, count + 1)])

    def test_full_run_without_the_art_tier_leaves_the_art_job_to_run(self):
        with tempfile.TemporaryDirectory() as folder:
            store = Path(folder) / "passes.sqlite"
            ran = [sorted({"smoke"} | self.areas_in(tier)) for tier in ("core", "features", "sweeps")]
            record(store, self.KEYS, self.KEYS, [run_log(areas) for areas in ran])
            self.assertEqual(ci_jobs_left(self.FULL + self.ART, self.KEYS, stored_passes(store))[0], self.ART)


if __name__ == "__main__":
    unittest.main()
