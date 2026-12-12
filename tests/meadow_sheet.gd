extends "res://tests/model_sheet.gd"
## Unit-scale meadow contact sheet with a colonist, a boulder and a mixed planting.

const PLANTS := ["grass", "tuft", "rosette", "lime", "blossom"]
const WIDTH_M := 6.4


func _ready() -> void:
	_build_environment(false)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(12, 12)
	ground.mesh = plane
	var soil := StandardMaterial3D.new()
	soil.albedo_color = Color("849669")
	ground.material_override = soil
	add_child(ground)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = WIDTH_M * 9.0 / 16.0
	camera.rotation_degrees.x = -PITCH
	camera.position = Vector3.UP * 0.32 + camera.basis.z * 12.0
	add_child(camera)
	camera.far = 24.0
	camera.current = true
	_place("rock", -1.9, -0.5)
	_place("colonist", 1.8, -0.4)
	_place("rosette", -0.62, -0.27)
	_place("tuft", -0.28, -0.71)
	_place("blossom", 0.1, -0.45)
	_place("lime", 0.52, -0.26)
	_place("grass", -0.14, 0.02)
	for i in PLANTS.size():
		var x := (i - 2) * 1.22
		_place(PLANTS[i], x, 1.22)
		var label := Label.new()
		label.text = PLANTS[i]
		label.add_theme_font_size_override("font_size", 25)
		label.add_theme_constant_override("outline_size", 6)
		add_child(label)
		label.position = camera.unproject_position(Vector3(x, 0, 1.72)) - Vector2(label.size.x / 2, 0)
	for frame in WARMUP_FRAMES:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			get_viewport().get_texture().get_image().save_png(arg.trim_prefix("out="))
			get_tree().quit()


func _place(id: String, x: float, z: float) -> void:
	var path := "res://assets/models/meadow/%s.glb" % id if id in PLANTS else _path_for(id)
	var model := ModelLoader.instance(path)
	model.position = Vector3(x, 0, z)
	add_child(model)
	_post(model, id)
