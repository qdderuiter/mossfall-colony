extends Node
## Prints which scripts Godot has loaded once the seed sweeps are loaded and a world is made the way they make theirs.
## Runs as a process of its own (see test_sweep_scripts.gd), because in the test runner smoke loads the whole game first.

const PREFIX := "loaded: "
const CHECK := "test_sweep_scripts.gd"  # starts this scene, so it is not a sweep


func _ready() -> void:
	var folder := "res://tests/sweeps/"
	for file in DirAccess.get_files_at(folder):
		if file.begins_with("test_") and file.ends_with(".gd") and file != CHECK:
			load(folder + file)
	var gen := WorldGen.new().generate(1)
	Finds.place(gen)
	Vents.place(gen)
	_print_loaded("res://scripts")
	get_tree().quit()


func _print_loaded(folder: String) -> void:
	for file in DirAccess.get_files_at(folder):
		var path := folder.path_join(file)
		if file.ends_with(".gd") and ResourceLoader.has_cached(path):
			print(PREFIX, path.trim_prefix("res://"))
	for child in DirAccess.get_directories_at(folder):
		_print_loaded(folder.path_join(child))
