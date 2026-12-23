extends "res://tests/test_base.gd"
## The runner itself: a script error fails the run, and area= selects what runs.


func run() -> bool:
	_test_script_error_fails_run()
	# A selection child that ran everything would otherwise start children of its own, forever.
	if not SELECTION_CHILD_ARG in OS.get_cmdline_user_args():
		_test_area_selects_only_that_area()
		_test_unknown_area_fails_run()
		_test_area_outside_tier_fails_run()
		_test_test_argument_runs_only_that_test()
		_test_unrunnable_test_fails_run()
		_test_shared_test_name_runs_every_area()
		_test_run_leaves_real_settings_alone()
		_test_pause_run_leaves_real_settings_alone()
	return true


## Runs this scene again in a child process that hits a script error. Its output is captured, so the
## intended error never shows up in this run's log.
func _test_script_error_fails_run() -> void:
	var output: Array = []
	var args := ["--headless", "--path", ProjectSettings.globalize_path("res://"), "res://tests/test_runner.tscn", "--", SELFTEST_ARG]
	var code := OS.execute(OS.get_executable_path(), args, output, true)
	var text := "".join(output)
	check(code == 1 and text.contains("script error at res://tests/test_runner.gd:") and text.contains("the run stopped before the last test") and not text.contains("ALL PASSED"),
		"a script error fails the run with exit code 1 and names the file and line (got %d)" % code)


## Runs this scene again in a child process with `user_args`; returns [exit code, output].
func _run_selection_child(user_args: Array[String]) -> Array:
	var output: Array = []
	var args := ["--headless", "--path", ProjectSettings.globalize_path("res://"), "res://tests/test_runner.tscn", "--fixed-fps", "60", "--", SELECTION_CHILD_ARG]
	args.append_array(user_args)
	var code := OS.execute(OS.get_executable_path(), args, output, true)
	return [code, "".join(output)]


func _test_area_selects_only_that_area() -> void:
	var result := _run_selection_child(["area=gear"])
	var ran: Array[String] = []
	var ok_counts := {}  # ok lines per area; "" collects any printed outside an area
	var current := ""
	for line: String in (result[1] as String).split("\n"):
		if line.begins_with(AREA_HEADER):
			current = line.trim_prefix(AREA_HEADER).strip_edges()
			ran.append(current)
		elif line.begins_with("  ok "):
			ok_counts[current] = ok_counts.get(current, 0) + 1
	check(result[0] == 0 and ran == (["smoke", "gear"] as Array[String]) and ok_counts.keys() == ran,
		"area=gear prints ok lines from the smoke and gear areas only (exit %d, ran %s, ok lines %s)" % [result[0], ran, ok_counts])


func _test_unknown_area_fails_run() -> void:
	var result := _run_selection_child(["area=nope"])
	var text: String = result[1]
	var listed := text.get_slice("Valid areas: ", 1).get_slice("\n", 0).strip_edges().split(", ")
	var expected: Array = []
	for names: Array in load("res://tests/test_runner.gd").AREAS.values():
		expected.append_array(names)
	check(result[0] != 0 and text.contains("Unknown area 'nope'") and Array(listed) == expected and not text.contains("ALL PASSED"),
		"area=nope fails the run and lists the valid areas (exit %d)" % result[0])


func _test_area_outside_tier_fails_run() -> void:
	var result := _run_selection_child(["tier=core", "area=gear"])  # gear is a features area
	var text: String = result[1]
	check(result[0] != 0 and text.contains("is not in tier 'core'") and not text.contains("ALL PASSED"),
		"area=gear with tier=core fails the run (exit %d)" % result[0])


func _test_test_argument_runs_only_that_test() -> void:
	var result := _run_selection_child(["test=area_outside_tier_fails_run"])
	var text: String = result[1]
	check(result[0] == 0 and text.count("  ok ") == 1 and text.contains("area=gear with tier=core") and not text.contains(AREA_HEADER + "smoke"),
		"test=<name> runs that test function alone (exit %d, %d ok lines)" % [result[0], text.count("  ok ")])


func _test_unrunnable_test_fails_run() -> void:
	var unknown := _run_selection_child(["test=nope"])
	var needs_setup := _run_selection_child(["test=production"])  # test_building passes it the game
	check(unknown[0] != 0 and (unknown[1] as String).contains("Unknown test 'nope'")
		and needs_setup[0] != 0 and (needs_setup[1] as String).contains("Run area=building instead"),
		"test= names an unknown test, or the area to run for one that needs setup")


## "rover" is in two areas, and only the rover area's runs alone.
func _test_shared_test_name_runs_every_area() -> void:
	var both := _run_selection_child(["test=save"])
	var one := _run_selection_child(["test=rover"])
	var both_text: String = both[1]
	var one_text: String = one[1]
	check(both[0] == 0 and both_text.contains(AREA_HEADER + "save") and both_text.contains(AREA_HEADER + "depots")
		and one[0] == 0 and one_text.contains(AREA_HEADER + "rover") and one_text.contains("Not run: 'rover' in area=four_players"),
		"test= runs a shared name in every area that can, and says which it skips (exits %d, %d)" % [both[0], one[0]])


## The real settings file is the player's, not the tests'. Compared by hash ("" when absent) and by write time,
## because a rewrite of identical bytes still counts as touching it.
func _test_run_leaves_real_settings_alone() -> void:
	var before := [FileAccess.get_sha256(GameSettings.PATH), FileAccess.get_modified_time(GameSettings.PATH)]
	var result := _run_selection_child(["area=menus,hud"])
	var after := [FileAccess.get_sha256(GameSettings.PATH), FileAccess.get_modified_time(GameSettings.PATH)]
	check(result[0] == 0 and before == after,
		"area=menus,hud leaves the real %s byte-identical or absent (exit %d)" % [GameSettings.PATH, result[0]])
	check(GameSettings.path == RUNNER_SETTINGS_PATH, "the runner points GameSettings at the test save folder")


## test_pause saves and reloads settings, so it is the features-tier run most likely to hit the real file.
func _test_pause_run_leaves_real_settings_alone() -> void:
	var before := [FileAccess.get_sha256(GameSettings.PATH), FileAccess.get_modified_time(GameSettings.PATH)]
	var result := _run_selection_child(["area=pause"])
	var after := [FileAccess.get_sha256(GameSettings.PATH), FileAccess.get_modified_time(GameSettings.PATH)]
	check(result[0] == 0 and before == after,
		"area=pause leaves the real %s byte-identical or absent (exit %d)" % [GameSettings.PATH, result[0]])
