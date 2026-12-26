"""The report of which steps of a run a booting test function reads, checked on a fixture and on the test files."""

import unittest

import boot_needs
from boot_needs import EVERYTHING, HUD, adds_this_script, all_boots, boots_in, diff_since, moved_functions, read_run, report, step_times

# A test file as tests/core/ holds them. Tabs indent it, as in every GDScript file.
FIXTURE = '''extends "res://tests/test_base.gd"

func _test_reads_the_world() -> void:
	var main := await _fresh_run()
	var world: World = main.world
	check(world.find_building("crash_pod") != null, "the main scene has a pod, says the main.hud")  # not main.camera
	main.queue_free()

func _test_reads_the_hud() -> void:
	var main := await _fresh_run()
	check(main.hud.visible, "the HUD shows")
	await _free_run(main)

func _test_hands_the_run_to_a_helper() -> void:
	var main := await _fresh_run()
	_place_a_crate(main)
	main.queue_free()

func _test_calls_get_node() -> void:
	var main := await _fresh_run()
	check(main.get_node("Logic/Objects/Player1") != null, "player 1 is there")
	main.queue_free()

func _test_reads_views_and_goals() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.world_seed = 42
	main.build_only = ["views"]
	add_child(main)
	check(main.views != null and _done(main.world), "the views and a goal")
	main.free()

func _test_sends_a_click() -> void:
	var main := await _fresh_run()
	_click(Vector2(10, 10))
	check(main.world.buildings.size() == 1, "a click builds nothing")
	main.queue_free()

func _test_boots_twice() -> void:
	var main := await _fresh_run()
	check(main.camera != null, "the first run has a camera")
	main.free()
	main = await _fresh_run(["world", "players"])
	var p: Player = get_tree().get_first_node_in_group("players")
	check(p.world == main.world, "the second run has a player")
	main.free()

func _place_a_crate(main: Node) -> void:
	main.world.place_building("crate", Vector2i(3, 3))

func _done(world: World) -> bool:
	return world.goals.is_done("build_smelter")
'''

BOOT_CALL_ONLY = '''diff --git a/tests/core/test_power.gd b/tests/core/test_power.gd
--- a/tests/core/test_power.gd
+++ b/tests/core/test_power.gd
@@ -165,5 +165,5 @@ func _test_poles() -> void:
 func _test_sums() -> void:
-	var main := await _fresh_run()
+	var main := await _fresh_run(["world"])
 	var world: World = main.world
 	check(world.buildings.size() == 1, "one building")
@@ -210,4 +210,4 @@
 func _test_untouched_boot() -> void:
 	var main := await _fresh_run()
-	check(main.world != null, "a world")
+	check(main.world != null, "there is a world")
'''
WITH_AN_ASSERTION = BOOT_CALL_ONLY.replace(' \tcheck(world.buildings.size() == 1, "one building")',
    '-\tcheck(world.buildings.size() == 1, "one building")\n+\tcheck(world.buildings.size() >= 1, "one building")\n+\tprint(1)')


class BootNeedsTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.run_ = read_run()
        cls.fixture = {boot.function: boot for boot in boots_in("tests/core/test_fixture.gd", FIXTURE, cls.run_)
                       if boot.function != "_test_boots_twice"}
        cls.twice = [boot for boot in boots_in("tests/core/test_fixture.gd", FIXTURE, cls.run_)
                     if boot.function == "_test_boots_twice"]

    def test_the_run_is_read_from_main(self):
        run = self.run_
        self.assertEqual(run.steps[0], "world")
        self.assertEqual(len(run.steps), len(set(run.steps)))
        self.assertEqual((run.part_step["views"], run.part_step["meadow"], run.part_step["camera"]), ("views", "cover", "camera"))
        self.assertEqual(run.world_part_step, {"stats": "goals", "goals": "goals", "sleep": "goals"})
        self.assertEqual(run.scene_parts, {"world", "objects", "hud"})
        self.assertEqual(run.with_needs({"lamps"}), {"lamps", "camera", "players", "world"})

    def test_a_function_that_reads_only_the_world_needs_the_world(self):
        self.assertEqual(self.fixture["_test_reads_the_world"].needs, {"world"})

    def test_a_function_that_reads_the_hud_needs_the_hud(self):
        self.assertEqual(self.fixture["_test_reads_the_hud"].needs, {"world", HUD})

    def test_a_function_that_hands_the_run_to_a_helper_needs_everything(self):
        self.assertEqual(self.fixture["_test_hands_the_run_to_a_helper"].needs, {EVERYTHING})

    def test_a_function_that_calls_get_node_needs_everything(self):
        boot = self.fixture["_test_calls_get_node"]
        self.assertEqual((boot.needs, boot.why), ({EVERYTHING}, ['calls `main.get_node("Logic/Objects/Player1")`']))

    def test_a_part_read_through_the_world_or_in_a_helper_counts(self):
        boot = self.fixture["_test_reads_views_and_goals"]
        self.assertEqual((boot.needs, boot.built), ({"world", "views", "goals"}, ["views"]))

    def test_input_needs_everything(self):
        self.assertEqual(self.fixture["_test_sends_a_click"].why, ["sends input"])

    def test_each_boot_of_a_function_has_its_own_needs(self):
        first, second = self.twice
        self.assertEqual((first.needs, first.built), ({"world", "players", "camera"}, []))
        self.assertEqual((second.needs, second.built), ({"world", "players"}, ["world", "players"]))

    def test_the_table_counts_a_function_that_boots_twice_once(self):
        self.assertIn("| `players` | world | 1 | 0 |", report(self.run_, self.twice, {}, 0))

    def test_step_times_are_the_median_of_the_whole_repeat_boots(self):
        labels = {label: step for label, step in self.run_.label_step.items()}
        boot = lambda seconds: "\n".join("Boot step: %.4f s  %s" % (seconds, label) for label in labels) + "\nWorld seed: 42\n"
        part = "Boot step: 9.0000 s  map\nWorld seed: 42\n"
        times, count = step_times(boot(5.0) + boot(0.1) + part + boot(0.3) + boot(0.2), self.run_)
        self.assertEqual(count, 3)
        self.assertAlmostEqual(times["players"], 0.2)
        self.assertAlmostEqual(times["cover"], 0.2 * sum(1 for step in labels.values() if step == "cover"))

    def test_a_moved_function_with_only_its_boot_call_changed_counts_no_other_line(self):
        self.assertEqual(moved_functions(BOOT_CALL_ONLY), {"tests/core/test_power.gd _test_sums": {"other": 0, "assertions": 0}})

    def test_a_changed_assertion_in_a_moved_function_is_counted(self):
        self.assertEqual(moved_functions(WITH_AN_ASSERTION), {"tests/core/test_power.gd _test_sums": {"other": 3, "assertions": 2}})

    def test_this_checkout_moved_test_functions_by_their_boot_call_only(self):
        diff = diff_since("origin/main")
        if diff is None:
            self.skipTest("git has no origin/main here to compare with")
        if not adds_this_script("origin/main"):
            self.skipTest("this checkout is not the change that moved the tests")
        moved = moved_functions(diff)
        print("\n%d moved test functions, %d changed lines beside their boot calls, %d changed assertion lines"
              % (len(moved), sum(m["other"] for m in moved.values()), sum(m["assertions"] for m in moved.values())))
        self.assertEqual({key: counts for key, counts in moved.items() if counts["other"]}, {})

    def test_a_smaller_boot_builds_every_step_its_function_reads(self):
        for boot in all_boots(self.run_):
            if not boot.built or boot.file == boot_needs.TESTS_OF_THE_BOOT:
                continue
            with self.subTest("%s %s" % (boot.file, boot.function)):
                self.assertFalse(boot.why, "the text cannot tell what it reads, so it keeps the full boot")
                self.assertLessEqual(boot.needs, self.run_.with_needs(set(boot.built)))


if __name__ == "__main__":
    unittest.main()
