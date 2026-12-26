extends "res://tests/test_base.gd"
## DeclaredScripts finds the scripts that declare a constant.

const ROOTS: PackedStringArray = ["res://tests/fixtures/declared_scripts"]


func run() -> bool:
	print("Declared scripts")
	_test_declared_scripts()
	_test_broken_script_stays_listed()
	return true


func _test_declared_scripts() -> void:
	var paths: Array[String] = []
	var rows: Array[int] = []
	for script in DeclaredScripts.with_constant(&"ROW", ROOTS):
		paths.append(script.resource_path.trim_prefix(ROOTS[0] + "/"))
		rows.append(script.get("ROW")["n"])
	check(paths == (["a.gd", "sub/b.gd"] as Array[String]) and rows == ([1, 2] as Array[int]),
		"the scripts that declare ROW are found in path order, with their rows %s %s" % [paths, rows])
	var reads := DeclaredScripts.folders_read
	DeclaredScripts.with_constant(&"ROW", ROOTS.duplicate())
	check(reads > 0 and DeclaredScripts.folders_read == reads, "a second call reads no folder again (%d read in all)" % reads)


func _test_broken_script_stays_listed() -> void:
	const FOLDER := TEST_SAVE_DIR + "/declared_scripts"
	const BROKEN := FOLDER + "/broken.gd"
	DirAccess.make_dir_recursive_absolute(FOLDER)
	FileAccess.open(BROKEN, FileAccess.WRITE).store_string("const ROW := {\"n\": nope}\n")
	Engine.print_error_messages = false  # the intended errors would fail the run
	var found := DeclaredScripts.with_constant(&"ROW", [FOLDER])
	Engine.print_error_messages = true
	DirAccess.remove_absolute(BROKEN)
	DirAccess.remove_absolute(FOLDER)
	check(found.size() == 1 and found[0].resource_path == BROKEN and found[0].get("ROW") == null,
		"a script that does not compile stays in the list without a row")
