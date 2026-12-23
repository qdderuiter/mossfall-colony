extends Node
## Puts the game's own icon on the window as early as a script can. Godot applies
## `windows_native_icon` only after the main scene has loaded, so a run from the editor shows the
## Godot logo until then. Autoloaded first, as `WindowIcon`.


func _init() -> void:
	var path: String = ProjectSettings.get_setting("application/config/windows_native_icon")
	# Only Windows reads an .ico, and the headless tests have no window.
	if DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_ICON) and OS.has_feature("windows") and FileAccess.file_exists(path):
		DisplayServer.set_native_icon(path)
