extends Node
## Spike: frame-time baseline of the current 2D game, measured the same way as spike.gd.
## godot --rendering-driver opengl3 --path . res://spike3d/perf2d.tscn

func _ready() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.world_seed = 42
	add_child(main)
	var times := PackedFloat32Array()
	for i in 90:
		await get_tree().process_frame
		if i > 30:
			times.append(get_process_delta_time() * 1000.0)
	times.sort()
	var s := 0.0
	for t in times:
		s += t
	print("PERF2D frame_ms mean=%.2f p95=%.2f" % [s / times.size(), times[int(times.size() * 0.95) - 1]])
	get_tree().quit()
