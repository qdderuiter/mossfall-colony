extends "res://tests/test_base.gd"
## CI skips the seed sweeps for a PR that changes no script they load, so the list of those scripts must be complete.

const LIST_FILE := "res://tools/affected_areas.py"
const PROBE := preload("res://tests/sweeps/loaded_scripts.gd")


func run() -> bool:
	_test_sweep_scripts_are_listed()
	return true


func _test_sweep_scripts_are_listed() -> void:
	print("Scripts of the seed sweeps")
	var list := FileAccess.get_file_as_string(LIST_FILE).get_slice("SWEEP_SCRIPTS = (", 1).get_slice("\n)", 0)
	var output: Array = []
	var args := ["--headless", "--path", ProjectSettings.globalize_path("res://"), "res://tests/sweeps/loaded_scripts.tscn"]
	var code := OS.execute(OS.get_executable_path(), args, output, true)
	var loaded: Array[String] = []
	for line: String in "".join(output).split("\n"):
		if line.begins_with(PROBE.PREFIX):
			loaded.append(line.trim_prefix(PROBE.PREFIX).strip_edges())
	check(code == 0 and "scripts/world/world_gen.gd" in loaded, "the sweeps load on their own (exit %d, %d scripts)" % [code, loaded.size()])
	var missing := loaded.filter(func(path: String) -> bool: return not list.contains('"%s"' % path))
	check(missing.is_empty(), "every script they load is in SWEEP_SCRIPTS of tools/affected_areas.py (missing: %s)" % [missing])
