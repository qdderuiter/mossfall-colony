extends Node
## Saves a screenshot of the game after a few seconds. Needs a display (not --headless):
##   godot --path . res://tests/screenshot.tscn -- out=/tmp/shot.png seed=42 zoom=1.25

func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.world_seed = int(args.get("seed", "42"))
	add_child(main)
	await get_tree().process_frame
	var cam: Camera2D = main.get_node("Objects/Player1").get_child(-1)
	var z := float(args.get("zoom", "1.25"))
	cam.zoom = Vector2(z, z)
	cam.position_smoothing_enabled = false
	Input.action_press("p1_use")
	for i in 90:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(args.get("out", "/tmp/shot.png"))
	get_tree().quit()
