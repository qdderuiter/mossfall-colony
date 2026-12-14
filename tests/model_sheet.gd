extends Node3D
## Contact sheet of the exported models for art review (needs a display, so use xvfb, not --headless).
## `godot --rendering-driver opengl3 --path . res://tests/model_sheet.tscn -- out=/tmp/s.png group=deposits|trees|buildings|colonist|all [time=day|dusk] [labels=1]`

const GROUPS := {
	"deposits": ["rock", "iron", "copper", "coal", "bauxite", "sulfur", "crystal", "gold", "titanium", "salt", "lithium", "uranium", "plant_0", "plant_1", "plant_2"],
	"trees": ["tree_jungle", "tree_palm", "tree_golden", "tree_jungle_lod", "tree_palm_lod", "tree_golden_lod"],
	"buildings": ["crate", "smelter", "drill", "drone_hub", "solar", "battery", "crash_pod", "drone", "refinery", "fabricator", "shore_pump", "silo", "burner_gen", "vein_extractor", "grow_dome", "habitat", "signal_spire"],
}
const SPACING := 3.2  # metres between models
const PITCH := 48.0  # degrees below the horizon, the game camera
const WARMUP_FRAMES := 20

var args := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var group: String = args.get("group", "deposits")
	var names: Array = []
	if args.has("names"):
		names = Array((args.names as String).split(","))
	elif group == "all":
		for g: String in GROUPS:
			names.append_array(GROUPS[g])
	elif group == "colonist":
		names = ["colonist"]
	else:
		names = GROUPS[group]
	_build_environment(args.get("time", "day") == "dusk")
	var cols := mini(names.size(), 5)
	var rows := ceili(names.size() / float(cols))
	var models: Array[Node3D] = []
	for i in names.size():
		var path := _path_for(names[i])
		var m := ModelLoader.instance(path)
		m.position = Vector3((i % cols - (cols - 1) / 2.0) * SPACING, 0, (i / cols - (rows - 1) / 2.0) * SPACING)
		add_child(m)
		models.append(m)
		_post(m, names[i])
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.34, 0.5, 0.3)
	gm.roughness = 1.0
	ground.material_override = gm
	add_child(ground)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = maxf(cols * SPACING * 9.0 / 16.0 * 1.0, rows * SPACING * 0.75 + 1.5)  # fits the 16:9 frame
	cam.size /= float(args.get("zoom", "1.0"))
	cam.near = 0.5
	cam.far = 200.0
	cam.rotation_degrees = Vector3(-PITCH, 0, 0)
	cam.position = Vector3(0, 0.5, 0) + Vector3(0, sin(deg_to_rad(PITCH)), cos(deg_to_rad(PITCH))) * 40.0
	add_child(cam)
	cam.current = true
	DisplayServer.window_set_size(Vector2i(1600, 900))
	if args.get("labels", "0") == "1":
		await get_tree().process_frame
		for i in names.size():
			var label := Label.new()
			label.text = names[i]
			label.add_theme_font_size_override("font_size", 22)
			label.add_theme_constant_override("outline_size", 5)
			add_child(label)
			label.position = cam.unproject_position(models[i].global_position) + Vector2(-label.size.x / 2.0, 62)
	for i in WARMUP_FRAMES:
		await get_tree().process_frame
	if args.has("out"):
		get_viewport().get_texture().get_image().save_png(args.out)
		get_tree().quit()


func _path_for(n: String) -> String:
	if n.begins_with("tree_") or n.begins_with("palm_"):
		return "res://assets/models/trees/%s.glb" % n
	if n == "colonist":
		return "res://assets/models/characters/colonist.glb"
	if n.trim_suffix("_lod") in (GROUPS.buildings as Array):
		return "res://assets/models/buildings/%s.glb" % n
	return "res://assets/models/deposits/%s.glb" % n


func _post(m: Node3D, n: String) -> void:
	if n == "colonist":
		var p: String = args.get("char", "kael")
		var c := Characters.by_id(p)
		ModelLoader.tint_colonist(m, c.suit, c.accent)
		var ap := ModelLoader.find_animation_player(m)
		if ap != null:
			ap.play(args.get("anim", "idle"))
			ap.advance(float(args.get("t", "0.2")))
	if n.begins_with("tree_") and n.ends_with("_lod"):
		m.position.y = 0.0


func _build_environment(dusk: bool) -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-14.0 if dusk else -52.0, -135.0, 0.0)
	sun.light_color = Color(1.0, 0.62, 0.4) if dusk else Color(1.0, 0.95, 0.85)
	sun.light_energy = 1.3 if dusk else 1.1
	sun.shadow_enabled = true
	add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.45, 0.62, 0.72)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.58, 0.72, 0.85)
	env.ambient_light_energy = 0.6 if dusk else 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
