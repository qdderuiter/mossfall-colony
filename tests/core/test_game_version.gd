extends "res://tests/test_base.gd"
## GameVersion reads the VERSION file; saves record it.


func run() -> bool:
	print("Game version")
	var file_text := FileAccess.get_file_as_string("res://VERSION").strip_edges()
	check(not file_text.is_empty(), "the VERSION file has content")
	check(GameVersion.text() == "v" + file_text, "GameVersion.text() is the VERSION file with a v: " + GameVersion.text())
	var number := RegEx.create_from_string("^v\\d+\\.\\d+\\.\\d+$")
	check(number.search(GameVersion.text()) != null, "the version looks like vMAJOR.MINOR.PATCH")
	var preset := ConfigFile.new()
	var preset_error := preset.load("res://export_presets.cfg")
	var include_filter: String = preset.get_value("preset.0", "include_filter", "")
	check(preset_error == OK and "VERSION" in include_filter.split(","), "the export preset includes VERSION")
	return true
