extends "res://tests/test_base.gd"
## Footprints, dust and grass bending (#256).

const WALKERS := 10  # more than the six that may bend grass
const COST_LIMIT_MS := 0.3
const COST_SAMPLES := 101
const USEC_PER_MS := 1000.0


func run() -> bool:
	await _test_footprints()
	return true


## One check per acceptance box of #256.
func _test_footprints() -> void:
	print("Footprints, dust trails and flattened grass (#256)")
	var tag := "footprints: "
	var was_on := GameSettings.footprints
	GameSettings.footprints = true
	var main := await _fresh_run(["world", "views", "map_views", "players", "goals"])
	var view: FootprintView = main.footprints
	view.set_process(false)  # the test steps it by hand
	var origin: Vector2 = main.world.center_of(main.world.gen.spawn_cell)
	var now := GameClock.elapsed

	for i in FootprintView.MAX_PRINTS + 50:
		view.add_print(origin, Vector2.RIGHT, 1, now)
	check(view.alive_count(now) == 200 and view.prints.multimesh.instance_count == 200
		and view.prints.multimesh.visible_instance_count == 200, tag + "at most 200 decals alive after 250 prints")

	var shader_fade: float = (view.prints.material_override as ShaderMaterial).get_shader_parameter("fade_seconds")
	check(absf(shader_fade - 90.0) <= 5.0 and view.alive_count(now + 85.0) == 200 and view.alive_count(now + 95.0) == 0,
		tag + "prints fade out after 90 s +/- 5 (%.0f s)" % shader_fade)

	var walkers: Array[Node2D] = []
	var feet := PackedVector2Array()
	for i in WALKERS:
		var walker := Node2D.new()
		add_child(walker)
		walker.global_position = origin + Vector2(i * World.TILE * 2.0, 0.0)
		walkers.append(walker)
		feet.append(walker.global_position)
	view.step(walkers)
	var meadow := FootprintView.MEADOW_MATERIAL
	var benders: PackedVector2Array = meadow.get_shader_parameter("benders")
	var radius: float = meadow.get_shader_parameter("bend_radius_m")
	var count: int = meadow.get_shader_parameter("bender_count")
	var last := Space.to_3d(feet[5])
	check(count == 6 and benders.size() == 6 and benders[5].is_equal_approx(Vector2(last.x, last.z))
		and is_equal_approx(radius, Space.CELL_M), tag + "grass bends within 1 cell of 6 of the 10 walkers")

	var times := PackedFloat32Array()
	for i in COST_SAMPLES:
		for walker in walkers:
			walker.global_position += Vector2(0.0, FootprintView.SETTLER_STRIDE_PX)  # a print from every walker
		var start := Time.get_ticks_usec()
		view.step(walkers)
		times.append((Time.get_ticks_usec() - start) / USEC_PER_MS)
	times.sort()
	var median := times[COST_SAMPLES / 2]
	check(median < COST_LIMIT_MS, tag + "a frame with 10 walkers printing costs %.3f ms CPU (< 0.3)" % median)

	GameSettings.footprints = false
	view._process(0.0)
	view.step(walkers)
	check(not view.prints.visible and not view.puffs.visible and view.alive_count(GameClock.elapsed) == 0
		and int(meadow.get_shader_parameter("bender_count")) == 0, tag + "the Footprints setting turns it off")

	GameSettings.footprints = was_on
	for walker in walkers:
		walker.free()
	main.free()
