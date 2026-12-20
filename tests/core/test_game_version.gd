extends "res://tests/test_base.gd"
## GameVersion reads the VERSION file; saves record it.


func run() -> bool:
	print("Game version")
	var file_text := FileAccess.get_file_as_string("res://VERSION").strip_edges()
	check(not file_text.is_empty(), "the VERSION file has content")
	check(GameVersion.text() == "v" + file_text, "GameVersion.text() is the VERSION file with a v: " + GameVersion.text())
	var number := RegEx.create_from_string("^v\\d+\\.\\d+\\.\\d+$")
	check(number.search(GameVersion.text()) != null, "the version looks like vMAJOR.MINOR.PATCH")
	return true
