extends "res://tests/test_base.gd"
## The runner itself: a script error must fail the run.


func run() -> bool:
	_test_script_error_fails_run()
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
