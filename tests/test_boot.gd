extends Node
## Entry point of test_runner.tscn. Loads test_runner.gd and exits 1 if it cannot run: a scene
## whose script fails to parse never calls quit(), so it would hold the shared compute slot.

const RUNNER_PATH := "res://tests/test_runner.gd"


func _ready() -> void:
	var runner: GDScript = load(RUNNER_PATH)
	if runner == null or not runner.can_instantiate():
		printerr("FAIL %s did not load; see the parse errors above." % RUNNER_PATH)
		get_tree().quit(1)
		return
	add_child(runner.new())
