extends Node
## Saves a screenshot of a menu screen. Needs a display (not --headless):
##   godot --path . res://tests/menu_screenshot.tscn -- scene=menu out=/tmp/menu.png
## scene: menu | settings | multi | characters

func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	var which: String = args.get("scene", "menu")
	var path := "res://scenes/menu/character_select.tscn" if which == "characters" else "res://scenes/menu/main_menu.tscn"
	var screen: Node = load(path).instantiate()
	add_child(screen)
	for i in 70:
		await get_tree().process_frame
	match which:
		"settings":
			screen._on_settings()
		"multi":
			screen._on_multi()
		"characters":
			screen.cards[1].grab_focus()
		"menu":
			screen.buttons.single.grab_focus()
	for i in 50:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(args.get("out", "/tmp/menu.png"))
	get_tree().quit()
