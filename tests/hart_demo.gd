extends Node3D
## Standalone Luminant Hart turntable. 1–7 select a loop, arrows orbit, N toggles night.
## res://tests/hart_demo.tscn -- clip=grazing time=day yaw=35 pitch=14 t=0 out=path.png

const MODEL := "res://assets/models/characters/luminant_hart.glb"
const CLIPS := ["idle", "curious", "grazing", "walk", "alert", "gallop", "rest"]
const WARMUP_FRAMES := 12
const ORBIT_STEP := 15.0

var camera := Camera3D.new()
var sun := DirectionalLight3D.new()
var sky := Environment.new()
var floor_material := StandardMaterial3D.new()
var player: AnimationPlayer
var night := false


func _ready() -> void:
	var args := {}
	for arg in OS.get_cmdline_user_args():
		var pair := arg.split("=", true, 1)
		if pair.size() == 2:
			args[pair[0]] = pair[1]
	var model := ModelLoader.instance(MODEL)
	add_child(model)
	player = ModelLoader.find_animation_player(model)
	player.play(args.get("clip", "grazing"))
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(100, 100)
	var ground := MeshInstance3D.new()
	ground.mesh = floor_mesh
	ground.material_override = floor_material
	add_child(ground)
	sun.rotation_degrees = Vector3(-48, -22, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-27, 154, 0)
	rim.light_color = Color(0.61, 0.81, 1.0)
	rim.light_energy = 0.63
	add_child(rim)
	camera.environment = sky
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = float(args.get("size", 6.2))
	camera.rotation_degrees = Vector3(-float(args.get("pitch", 14)), float(args.get("yaw", 35)), 0)
	add_child(camera)
	_frame()
	_light(args.get("time") == "night")
	get_viewport().msaa_3d = Viewport.MSAA_4X
	if args.has("out"):
		player.advance(float(args.get("t", 0)))
		player.pause()
		for i in WARMUP_FRAMES:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(args.out)
		get_tree().quit()


func _light(dark: bool) -> void:
	night = dark
	floor_material.albedo_color = Color("111934") if night else Color("bab6c0")
	sky.tonemap_mode = Environment.TONE_MAPPER_ACES
	sky.tonemap_exposure = 0.75
	sky.background_mode = Environment.BG_COLOR
	sky.background_color = floor_material.albedo_color
	sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color = Color("96abdd") if night else Color("e1eaff")
	sky.ambient_light_energy = 0.36 if night else 0.55
	sun.light_energy = 0.24 if night else 0.83
	sun.light_color = Color("9cb5ff") if night else Color("fff0da")
	sky.glow_enabled = true
	sky.glow_intensity = 1.4 if night else 0.55


func _frame() -> void:
	camera.position = Vector3(0, 2.45, 0.35) + camera.basis.z * 16


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode >= KEY_1 and event.keycode <= KEY_7:
		player.play(CLIPS[event.keycode - KEY_1])
	elif event.keycode == KEY_N:
		_light(not night)
	elif event.keycode in [KEY_LEFT, KEY_RIGHT]:
		camera.rotation_degrees.y += ORBIT_STEP if event.keycode == KEY_RIGHT else -ORBIT_STEP
		_frame()
