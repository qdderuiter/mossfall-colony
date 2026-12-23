extends "res://tests/test_base.gd"
## The intro cinematic: what the game flow hooks into (#311).

const INTRO := preload("res://scenes/intro/intro_cinematic.tscn")
const SHOT_STARTS := {"shot_01": 0.0, "shot_02": 6.0, "shot_03": 12.0, "shot_04": 20.0}  # docs/art-direction/intro-cinematic.md
const FAST := 40.0  # times normal speed, so the whole Timeline runs in under a second

var _finished := 0
var _skipped := 0


func run() -> bool:
	var intro: IntroCinematic = INTRO.instantiate()
	add_child(intro)
	intro.finished.connect(func() -> void: _finished += 1)
	intro.skipped.connect(func() -> void: _skipped += 1)
	_test_shots(intro)
	await _test_play_and_skip(intro)
	_test_materials(intro)
	intro.free()
	return true


func _test_shots(intro: IntroCinematic) -> void:
	var timeline := intro.get_node("Timeline") as AnimationPlayer
	var animation := timeline.get_animation(IntroCinematic.ANIMATION)
	timeline.play(IntroCinematic.ANIMATION)
	timeline.pause()
	var on_time := true
	var on_camera := true
	for marker: String in SHOT_STARTS:
		var start: float = SHOT_STARTS[marker]
		on_time = on_time and animation.has_marker(marker) and is_equal_approx(animation.get_marker_time(marker), start)
		timeline.seek(start, true, true)
		var camera := get_viewport().get_camera_3d()
		on_camera = on_camera and camera != null and String(camera.get_parent().name).begins_with(marker)
	check(on_time, "intro: Timeline has a marker for shots 1 to 4 at the cue sheet's times (#311)")
	check(on_camera, "intro: each shot marker switches to that shot's own camera (#311)")


func _test_play_and_skip(intro: IntroCinematic) -> void:
	var timeline := intro.get_node("Timeline") as AnimationPlayer
	var length := timeline.get_animation(IntroCinematic.ANIMATION).length
	var flight := intro.get_node("Sound/Flight") as AudioStreamPlayer

	intro.skip()
	check(_skipped == 0, "intro: skip() does nothing before play() (#311)")

	intro.play()
	await get_tree().process_frame
	await get_tree().process_frame
	check(flight.playing and intro.clock < 1.0, "intro: play() starts from the first frame with the flight sound (#311)")
	intro.skip()
	intro.skip()
	await get_tree().process_frame
	check(_skipped == 1 and _finished == 0 and is_equal_approx(intro.clock, length),
		"intro: skip() holds the last frame and emits skipped once (#311)")

	intro.play()
	timeline.speed_scale = FAST
	await intro.finished
	await get_tree().process_frame
	check(_finished == 1 and _skipped == 1 and is_equal_approx(intro.clock, length),
		"intro: playing again after a skip runs to the last frame and emits finished once (#311)")


## A missing shader or texture draws magenta.
func _test_materials(intro: IntroCinematic) -> void:
	var bare: Array[String] = []
	for node: GeometryInstance3D in intro.find_children("*", "GeometryInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		var materials: Array[Material] = [node.material_override]
		if node.material_override == null and mesh_node != null:
			materials.clear()
			for i in mesh_node.get_surface_override_material_count():
				materials.append(mesh_node.get_active_material(i))
		for material in materials:
			var shaded := material as ShaderMaterial
			if material == null or (shaded != null and shaded.shader == null):
				bare.append(String(node.name))
	check(bare.is_empty(), "intro: every surface has a material and shader (#311) %s" % [bare if not bare.is_empty() else ""])
