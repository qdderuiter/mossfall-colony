extends "res://tests/test_base.gd"
## The runner itself: a script error or a changed settings file fails the run, area= selects what runs, and
## shard= splits it evenly. The areas come from the tests folders.


func run() -> bool:
	_test_script_error_fails_run()
	_test_settings_change_fails_run()
	_test_shards_are_complete_and_balanced()
	_test_areas_come_from_the_folder()
	_test_run_order()
	# A selection child that ran everything would otherwise start children of its own, forever.
	if not SELECTION_CHILD_ARG in OS.get_cmdline_user_args():
		_test_area_selects_only_that_area()
		_test_unknown_area_fails_run()
		_test_area_outside_tier_fails_run()
		_test_failed_areas_are_named()
		_test_test_argument_runs_only_that_test()
		_test_unrunnable_test_fails_run()
		_test_shared_test_name_runs_every_area()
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


## verify.ps1 repeats the named areas, so a failure outside an area must leave the line out.
func _test_failed_areas_are_named() -> void:
	var inside := _run_selection_child(["area=gear", FAILED_AREA_SELFTEST_ARG])
	var outside := _run_selection_child([SETTINGS_SELFTEST_ARG])
	check(inside[0] == 1 and (inside[1] as String).contains(FAILED_AREAS_HEADER + "smoke,gear")
		and outside[0] == 1 and not (outside[1] as String).contains(FAILED_AREAS_HEADER),
		"a run names its failed areas, but not when something failed outside them (exits %d, %d)" % [inside[0], outside[0]])


## The child watches a stand-in, so the player's real settings file is never written.
func _test_settings_change_fails_run() -> void:
	var result := _run_selection_child([SETTINGS_SELFTEST_ARG])
	var text: String = result[1]
	check(result[0] == 1 and text.contains("the run changed " + SELFTEST_SETTINGS_PATH) and not text.contains("ALL PASSED")
		and GameSettings.path == RUNNER_SETTINGS_PATH,
		"a run that changes its watched settings file fails, and GameSettings points at the test save folder (exit %d)" % result[0])


func _test_shards_are_complete_and_balanced() -> void:
	const MAX_OVER_AVERAGE := 1.25  # the longest shard, against the average shard
	var runner: Node = load("res://tests/test_runner.gd").new()
	var problems: Array[String] = []
	for split: Array in [["features", 5], ["core", 2], ["sweeps", 1]]:
		var expected: Array = runner._selected_areas(split[0], [] as Array[String])
		var placed: Array = []
		var seconds: Array[int] = []
		for shard in range(1, split[1] + 1):
			runner._shard = shard
			runner._shard_count = split[1]
			var part: Array = runner._shard_areas(expected)
			var total := 0
			for path: String in part:
				total += runner._area_seconds(path)
				if runner._area_name(path) != runner.SMOKE:
					placed.append(path)
			if not part.any(func(path: String) -> bool: return runner._area_name(path) == runner.SMOKE):
				problems.append("%s shard %d has no smoke" % [split[0], shard])
			seconds.append(total)
		var wanted: Array = expected.filter(func(path: String) -> bool: return runner._area_name(path) != runner.SMOKE)
		placed.sort()
		wanted.sort()
		if placed != wanted:
			problems.append("%s areas are not each in exactly one shard" % split[0])
		var average: float = seconds.reduce(func(sum: int, one: int) -> int: return sum + one) / float(seconds.size())
		if seconds.max() > MAX_OVER_AVERAGE * average:
			problems.append("%s shards are uneven: %s s" % [split[0], seconds])
		print("  %s shard seconds: %s" % [split[0], seconds])
	runner.free()
	check(problems.is_empty(), "5 features, 2 core and 1 sweeps shards hold every area once, smoke in all, none over 1.25x the average %s" % [problems])


func _test_areas_come_from_the_folder() -> void:
	const FOLDER := TEST_SAVE_DIR + "/areas"
	const FILES: Array[String] = ["test_beta.gd", "test_alpha.gd", "helper.gd", "test_alpha.gd.uid"]
	DirAccess.make_dir_recursive_absolute(FOLDER)
	for file in FILES:
		FileAccess.open(FOLDER.path_join(file), FileAccess.WRITE).store_string("")
	var areas: Array[String] = load("res://tests/test_runner.gd")._areas_in(FOLDER)
	for file in FILES:
		DirAccess.remove_absolute(FOLDER.path_join(file))
	DirAccess.remove_absolute(FOLDER)
	check(areas == (["alpha", "beta"] as Array[String]), "a tier's areas are the test_<area>.gd files in its folder %s" % [areas])


func _test_run_order() -> void:
	var runner: Node = load("res://tests/test_runner.gd").new()
	var core: Array = runner._selected_areas("core", [] as Array[String]).map(runner._area_name)
	var tiers: Array[String] = []
	for path: String in runner._selected_areas("all", [] as Array[String]):
		var tier := path.get_base_dir().get_file()
		if tiers.is_empty() or tiers.back() != tier:
			tiers.append(tier)
	runner.free()
	var rest := core.slice(1)
	var sorted := rest.duplicate()
	sorted.sort()
	check(core[0] == "smoke" and not rest.is_empty() and rest == sorted and tiers == (["core", "features", "art", "sweeps"] as Array[String]),
		"tier=core runs smoke first and the rest alphabetically; the tiers run in the order %s" % [tiers])
