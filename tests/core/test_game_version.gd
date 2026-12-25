extends "res://tests/test_base.gd"
## GameVersion reads the VERSION file; saves record it. The export preset ships what the game loads.

const ASSET_DIR := "res://assets/"
const CODE_DIRS: Array[String] = ["res://scripts", "res://scenes", "res://resources"]
const CELL_SAMPLES := 64  # cells tried per deposit type, enough to reach every model variant
## Asset paths the game computes. Each one is resolved in _loaded_assets, so add a new one in both places.
const COMPUTED_PATHS: Array[String] = [
	"audio/", "audio/music/", "models/meadow/", "models/characters/%s.glb", "models/trees/%s.glb",
	"models/deposits/%s.glb", "models/deposits/plant_%d.glb", "models/crops/crop_%s.glb",
]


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
	_test_export_filter(preset.get_value("preset.0", "exclude_filter", ""))
	return true


## The export leaves out assets the game never loads (#454). The editor still finds those, so only this test notices
## when new code loads one: then remove it from exclude_filter.
func _test_export_filter(exclude_filter: String) -> void:
	var patterns: Array[String] = []
	for pattern in exclude_filter.split(","):
		if pattern.strip_edges().begins_with("assets/"):
			patterns.append(pattern.strip_edges())
	var assets := _files_below(ASSET_DIR.trim_suffix("/"))
	var excluded := assets.filter(func(path: String) -> bool: return _matches_any(path, patterns))
	var code := _game_code()
	var literals := _asset_literals(code)
	var computed := literals.filter(func(path: String) -> bool: return path.ends_with("/") or "%" in path)
	var unknown := computed.filter(func(path: String) -> bool: return not path.trim_prefix(ASSET_DIR) in COMPUTED_PATHS)
	check(unknown.is_empty(), "the export check knows every computed asset path %s" % [unknown])
	var loaded := _loaded_assets(literals, assets, code)
	var lost := excluded.filter(func(path: String) -> bool: return path in loaded)
	check(not excluded.is_empty() and lost.is_empty(), "the export keeps every asset the game loads %s" % [lost])
	var stale := patterns.filter(func(pattern: String) -> bool:
		return not assets.any(func(path: String) -> bool: return _matches_any(path, [pattern])))
	check(stale.is_empty(), "every asset pattern in the export preset matches a file %s" % [stale])


## Every asset path the game can load: written out in the code, or built from one of COMPUTED_PATHS.
func _loaded_assets(literals: Array[String], assets: Array[String], code: String) -> Array[String]:
	var loaded := literals.duplicate()
	for species in Characters.SETTLER_SPECIES:
		loaded.append(ASSET_DIR + "models/characters/%s.glb" % species)
	for crop: String in Crops.CROPS:
		for stage: String in [GardenPlot.STAGE_SEED, GardenPlot.STAGE_SPROUT, GardenPlot.STAGE_RIPE]:
			loaded.append(GardenPlot.CROP_MODEL % (crop + "_" + stage))
	var props := PropView.new()
	for type: String in Items.DEPOSITS:
		for x in CELL_SAMPLES:
			loaded.append(props._model_path_for(Vector2i(x, 0), type))
	props.free()
	for path in assets:  # folder + name: the code holds the name ("water", "day.ogg") or how it starts ("step_" + ground)
		var folder := path.get_base_dir().trim_prefix(ASSET_DIR) + "/"
		var stem := path.get_file().get_basename()
		if folder in COMPUTED_PATHS and ('"%s"' % stem in code or '"%s"' % path.get_file() in code or '"%s_' % stem.get_slice("_", 0) in code):
			loaded.append(path)
	for path: String in loaded.duplicate():
		loaded.append(LodRule.far_path(path))
	return loaded


## All scripts, scenes and resources of the game as one text, without comment lines.
func _game_code() -> String:
	var lines := PackedStringArray()
	for dir in CODE_DIRS:
		for path in _files_below(dir):
			if path.get_extension() in ["gd", "tscn", "tres"]:
				for line in FileAccess.get_file_as_string(path).split("\n"):
					if not line.strip_edges().begins_with("#"):
						lines.append(line)
	return "\n".join(lines)


func _asset_literals(code: String) -> Array[String]:
	var found: Array[String] = []
	for hit in RegEx.create_from_string('"(%s[^"]*)"' % ASSET_DIR).search_all(code):
		found.append(hit.get_string(1))
	return found


## Same rule as the exporter: patterns are relative to the project and `*` also crosses folders.
func _matches_any(path: String, patterns: Array[String]) -> bool:
	return patterns.any(func(pattern: String) -> bool: return path.trim_prefix("res://").matchn(pattern))


func _files_below(dir: String) -> Array[String]:
	var files: Array[String] = []
	for file in DirAccess.get_files_at(dir):
		files.append(dir.path_join(file))
	for sub in DirAccess.get_directories_at(dir):
		files.append_array(_files_below(dir.path_join(sub)))
	return files
