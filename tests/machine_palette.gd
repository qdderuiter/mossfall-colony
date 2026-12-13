extends "res://tests/model_sheet.gd"
## Unit-scale machine review. Swatches use the actual imported materials and drill motor bevel.

const WIDTH_M := 13.5
const MODELS := ["silo", "burner_gen", "smelter", "drill", "crash_pod"]
# Label, source model, part name.
const SAMPLES := [
	["Hull", "smelter", "furnace"],
	["Enamel", "drill", "stripe"],
	["Trim", "burner_gen", "grate_frame"],
	["Metal", "drill", "gear_housing"],
	["Indicator", "silo", "pad_ring"],
]


func _ready() -> void:
	_build_environment(false)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(30, 30)
	ground.mesh = plane
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color("495964")
	floor_mat.roughness = 1.0
	ground.material_override = floor_mat
	add_child(ground)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = WIDTH_M * 9.0 / 16.0
	camera.rotation_degrees.x = -PITCH
	camera.position = Vector3.UP * 0.55 + camera.basis.z * 16.0
	camera.far = 32.0
	add_child(camera)
	camera.current = true
	_caption("MACHINE FINISHES    /    DAYLIGHT    /    UNIT SCALE", 800, 35, 26)
	var models := {}
	for i in MODELS.size():
		var id: String = MODELS[i]
		var model := ModelLoader.instance(_path_for(id))
		model.position = Vector3((i - 2) * WIDTH_M / 5.0, 0, -1.15)
		add_child(model)
		models[id] = model
		_caption(id.capitalize(), 160 + 320 * i, 490, 23)
	var motor := models.drill.find_child("motor", true, false) as MeshInstance3D
	for i in SAMPLES.size():
		var sample: Array = SAMPLES[i]
		var part := models[sample[1]].find_child(sample[2], true, false) as MeshInstance3D
		var material := part.mesh.surface_get_material(0) as StandardMaterial3D
		var x := (i - 2) * WIDTH_M / 5.0
		var sphere := SphereMesh.new()
		sphere.radius = 0.43
		sphere.height = 0.86
		_sample(sphere, material, Vector3(x - 0.48, 0.43, 2.45))
		_sample(motor.mesh, material, Vector3(x + 0.43, 0.2, 2.45))
		var centre := 160 + 320 * i
		_caption(sample[0], centre, 750, 24)
		var hex := material.albedo_color.to_html(false).to_upper()
		_caption("#%s   /   R %.2f   M %.2f" % [hex, material.roughness, material.metallic], centre, 791, 18)
	for frame in WARMUP_FRAMES:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			get_viewport().get_texture().get_image().save_png(arg.trim_prefix("out="))
			get_tree().quit()


func _sample(mesh: Mesh, material: Material, pos: Vector3) -> void:
	var shape := MeshInstance3D.new()
	shape.mesh = mesh
	shape.material_override = material
	shape.position = pos
	add_child(shape)


func _caption(text: String, x: int, y: int, size: int) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	add_child(label)
	label.position = Vector2(x - label.size.x * 0.5, y)
