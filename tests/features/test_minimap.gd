extends "res://tests/test_base.gd"
## World map texture built off the main thread (#370).


func run() -> bool:
	await _test_map_texture_async()
	return true


## Builds the 256x256 map texture from WorldGen in under 1 s with no frame over 33 ms.
func _test_map_texture_async() -> void:
	print("Minimap texture")
	var gen := WorldGen.new().generate(42)
	var minimap := Minimap.new()
	add_child(minimap)

	var got_signal: Array[bool] = [false]
	minimap.map_ready.connect(func(_tex: ImageTexture) -> void: got_signal[0] = true)

	var t_start := Time.get_ticks_usec()
	var max_frame_ms := 0.0
	var last_tick := t_start
	minimap.start_build(gen)
	check(minimap.is_building, "start_build launches background work without blocking")
	while not minimap.is_ready():
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var frame_ms := float(now - last_tick) / 1000.0
		if frame_ms > max_frame_ms:
			max_frame_ms = frame_ms
		last_tick = now
		if float(now - t_start) / 1000.0 > 2000.0:
			break
	var total_ms := float(Time.get_ticks_usec() - t_start) / 1000.0

	check(minimap.is_ready() and got_signal[0], "map_ready fires once the texture is ready")
	check(minimap.texture != null and minimap.texture.get_width() == WorldGen.SIZE and minimap.texture.get_height() == WorldGen.SIZE,
		"map texture matches WorldGen.SIZE (%dx%d)" % [WorldGen.SIZE, WorldGen.SIZE])
	check(total_ms < 1000.0, "map texture built in under 1 s (total %.2f ms, build %.2f ms)" % [total_ms, minimap.build_ms])
	check(max_frame_ms <= 33.0, "no frame over 33 ms while building (max %.2f ms)" % max_frame_ms)

	# Verify pixel colours match WorldGen regions at ocean corner (0,0) and spawn_cell.
	var img := minimap.texture.get_image()
	var corner_reg: int = gen.regions[0]
	var corner_want: Color = Minimap.REGION_COLORS.get(corner_reg, Minimap.FALLBACK_COLOR)
	var corner_got := img.get_pixel(0, 0)
	check(corner_got.is_equal_approx(corner_want), "corner pixel matches WorldGen region colour")
	var sc := gen.spawn_cell
	var spawn_reg: int = gen.regions[sc.y * WorldGen.SIZE + sc.x]
	var spawn_want: Color = Minimap.REGION_COLORS.get(spawn_reg, Minimap.FALLBACK_COLOR)
	var spawn_got := img.get_pixel(sc.x, sc.y)
	check(spawn_got.is_equal_approx(spawn_want), "spawn pixel matches WorldGen region colour")

	minimap.queue_free()
	await get_tree().process_frame
