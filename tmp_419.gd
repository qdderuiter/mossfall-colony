extends "res://tests/screenshot.gd"

func _ready() -> void:
	var dest := OS.get_cmdline_user_args()[0]
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.world_seed = 42
	add_child(main)
	await get_tree().process_frame
	GameClock.elapsed = NOON_ELAPSED
	var cam: CameraRig = main.camera
	var p: Player = cam.player
	var start := p.global_position
	var model: Node3D = main.views.get_node("Colonist1")
	var ap := ModelLoader.find_animation_player(model)
	for z in ["1.25", "2.0"]:
		cam.base_zoom = float(z)
		for mode in ["hud","clean"]:
			if mode == "clean":
				var hidden := _hide_overlays(main)
				set_meta("hidden",hidden)
			p.global_position = start
			p.facing = Vector2.DOWN
			cam.snap_to_target()
			for i in 45:
				await get_tree().process_frame
			var path := "%s/%s_%s" % [dest,z,mode]
			for i in 96:
				if i == 0: Input.action_press("p1_right")
				if i == 32: Input.action_press("p1_down")
				if i == 60:
					Input.action_release("p1_right")
					Input.action_release("p1_down")
				await get_tree().process_frame
				await RenderingServer.frame_post_draw
				if i in [12,16,20,24,28,31,34,38,42,48,54,59,62,65,68,71,74,78,83,90,95]:
					var pos := cam.unproject_position(model.global_position + Vector3.UP)
					print(path," ",i," ",p.velocity," ",model.rotation_degrees.y," ",ap.current_animation," ",ap.speed_scale," ",ap.current_animation_position)
					var img := get_viewport().get_texture().get_image()
					img.get_region(Rect2i(Vector2i(pos)-Vector2i(105,100),Vector2i(210,200))).save_png(path+"_"+str(i)+".png")
					if i == 59: img.save_png(path+".png")
			if mode == "clean":
				for n in get_meta("hidden"): n.visible = true
	get_tree().quit()
