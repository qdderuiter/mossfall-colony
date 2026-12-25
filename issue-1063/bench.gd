extends Node
## Times two boots of the main scene in one process: the first scans, the second finds the scan kept.


func _ready() -> void:
	get_window().set_flag(Window.FLAG_NO_FOCUS, true)
	if OS.has_feature("template"):
		load("res://scenes/menu/main_menu.tscn")  # a player's game has the menu's scripts loaded before a boot
	for i in 2:
		var start := Time.get_ticks_usec()
		var main: Node = load("res://scenes/main.tscn").instantiate()
		var made := Time.get_ticks_usec()
		main.world_seed = 42
		var hud: Node = main.get_node("HUD")
		if "panel_roots" in hud:  # the HUD's own call then finds this result kept
			var scan := Time.get_ticks_usec()
			var found := DeclaredScripts.with_constant(&"HUD_PANEL", hud.panel_roots)
			print("BENCH scan %d: %.2f ms, %d panels" % [i + 1, (Time.get_ticks_usec() - scan) / 1e3, found.size()])
		add_child(main)
		await get_tree().process_frame
		var up := Time.get_ticks_usec()
		print("BENCH boot %d: scene %.1f ms, until the first frame %.1f ms, total %.1f ms" % [i + 1, (made - start) / 1e3, (up - made) / 1e3, (up - start) / 1e3])
		main.queue_free()
		await get_tree().process_frame
	get_tree().quit()
