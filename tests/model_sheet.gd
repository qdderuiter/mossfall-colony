extends Node3D
## Contact sheet of the exported models for art review (needs a display, so use xvfb, not --headless).
## For group=colonist use presets=1 labels=1 for the lineup or headings=1 for four poses in eight directions.
## group=spire shows the wreck, repaired base, open gantry and finished tower side by side.
## `godot --rendering-driver opengl3 --path . res://tests/model_sheet.tscn -- out=/tmp/s.png group=deposits|trees|buildings|garden|colonist|all [time=day|dusk] [labels=1]`
## Mockup views (docs/art-direction/mockup-flow.md): `names=<asset>[,<asset>] headings=1 [pitch=0|48|90] [ground=0]` puts each asset
## in one row at eight headings; tools/blender/view_sheet.py renders the same frame in Blender for comparison.

const GROUPS := {
	"fauna": ["glimmerstag", "glimmerstag_fawn"],
	"items": ["fishing_rod", "fishing_float", "fish_coral_flounder", "fish_silver_dart", "fish_amber_perch", "fish_reed_minnow", "fish_moon_ray", "fish_lantern_eel", "hand_scanner"],
	"deposits": ["rock", "iron", "copper", "coal", "bauxite", "sulfur", "crystal", "gold", "titanium", "salt", "lithium", "uranium", "plant_0", "plant_1", "plant_2"],
	"trees": ["tree_jungle", "tree_palm", "tree_golden", "tree_jungle_lod", "tree_palm_lod", "tree_golden_lod"],
	"buildings": ["crate", "smelter", "drill", "drone_hub", "solar", "battery", "crash_pod", "drone", "refinery", "fabricator", "shore_pump", "silo", "burner_gen", "vein_extractor", "grow_dome", "habitat", "habitat_cottage", "habitat_lodge", "signal_spire", "bulletin_board", "wind_turbine", "beacon", "power_unlinked", "geothermal_tap", "hot_spring", "observatory", "kitchen"],
	"props": ["bed_small", "table", "shelf", "bench", "planter", "lamp_post"],
	"garden": ["garden_plot", "crop_moss_berry_seed", "crop_moss_berry_sprout", "crop_moss_berry_ripe", "crop_sun_bean_seed", "crop_sun_bean_sprout", "crop_sun_bean_ripe", "crop_glow_root_seed", "crop_glow_root_sprout", "crop_glow_root_ripe"],
}
const HOME_SPACING := 4.6  # allow for the three-cell Lodge
const SPIRE_STAGES := [-1, 0, 16, 33]  # -1 is the unrepaired base, as in screenshot.gd
const SPACING := 3.2  # metres between models
const PITCH := 48.0  # degrees below the horizon, the game camera
const WARMUP_FRAMES := 20
const HEADINGS := 8
const POSES := [["idle", 0.0], ["walk", 0.1], ["mine", 0.34], ["mine", 0.55]]  # clip and seconds
const SUIT_SPACING := 1.65  # metres, close enough to compare trims
const SUIT_PITCH := 16.0  # degrees, show the front of the suit
const SCANNER_YAW := -PI / 5  # Show the grip and emitter together as in the approved three-quarter view.

var args := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var group: String = args.get("group", "deposits")
	var lineup := group == "colonist" and not args.has("names")
	# Named assets get headings too, so a mockup's front, side, back and top views can be checked in the engine.
	var headings: bool = (lineup or args.has("names")) and args.get("headings", "0") == "1"
	var presets: bool = lineup and not headings and args.get("presets", "0") == "1"
	var names: Array = []
	if args.has("names"):
		names = Array((args.names as String).split(","))
		if headings:
			var rows_of: Array = []
			for n: String in names:
				for _heading in HEADINGS:
					rows_of.append(n)
			names = rows_of
	elif group == "spire":
		names.resize(SPIRE_STAGES.size())
		names.fill(SignalSpire.ID)
	elif group == "all":
		for g: String in GROUPS:
			names.append_array(GROUPS[g])
	elif group == "colonist":
		var count := Characters.PRESETS.size() if presets else 1
		names.resize(HEADINGS * POSES.size() if headings else count)
		names.fill("colonist")
	else:
		names = GROUPS[group]
	var cols := HEADINGS if headings else mini(names.size(), 3 if group == "props" else 5)
	var species: bool = not names.is_empty() and names[0] in Characters.SETTLER_SPECIES
	var spacing := SUIT_SPACING if presets or species else SPACING
	_build_environment(args.get("time", "day") == "dusk", species)
	if "habitat_lodge" in names or SignalSpire.ID in names or args.has("homes"):
		spacing = HOME_SPACING
	var rows := ceili(names.size() / float(cols))
	var models: Array[Node3D] = []
	for i in names.size():
		var path := _path_for(names[i])
		var m := ModelLoader.instance(path)
		m.position = Vector3((i % cols - (cols - 1) / 2.0) * spacing, 0, (i / cols - (rows - 1) / 2.0) * spacing)
		add_child(m)
		models.append(m)
		if names[i] == SignalSpire.ID:
			# The raw GLB contains two mutually exclusive stages. Other sheets show the complete spire.
			var spire := SignalSpire.new()
			var parts: int = SPIRE_STAGES[i] if group == "spire" else spire.parts_total()
			spire.repaired = parts >= 0
			for item: String in SignalSpire.NEEDS:
				spire.deliver(item, parts - spire.parts_done())
			SpireModel.show_stage(m, spire)
			spire.free()
		if headings:
			m.rotation.y = TAU * (i % cols) / HEADINGS
			if lineup:
				_pose(m, Characters.PRESETS[0], POSES[i / cols][0], POSES[i / cols][1])
			else:
				_post(m, names[i])
		elif presets:
			m.rotation.y = -PI / 8
			_pose(m, Characters.PRESETS[i], "idle", 0.0)
			names[i] = Characters.PRESETS[i].name
		else:
			_post(m, names[i])
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.34, 0.5, 0.3)
	gm.roughness = 1.0
	ground.material_override = gm
	ground.visible = args.get("ground", "1") != "0"  # off: a plain background, so silhouettes and colours compare cleanly
	add_child(ground)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = maxf(cols * spacing * 9.0 / 16.0, rows * spacing * 0.75 + 1.5)  # fits the 16:9 frame
	cam.size /= float(args.get("zoom", "1.0"))
	cam.near = 0.5
	cam.far = 200.0
	var pitch := float(args.get("pitch", SUIT_PITCH if presets else PITCH))  # 0 = elevations, 90 = top view
	cam.rotation_degrees = Vector3(-pitch, 0, 0)
	cam.position = Vector3(0, 1.1 if species else (0.9 if presets else 0.5), 0) + cam.basis.z * 40.0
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
	if n in GROUPS.fauna:
		return "res://assets/models/fauna/%s.glb" % n
	if n.begins_with("pod_"):
		return "res://assets/models/cinematic/%s.glb" % n
	if n in GROUPS.items:
		return "res://assets/models/items/%s.glb" % n
	if n.begins_with("tree_") or n.begins_with("palm_"):
		return "res://assets/models/trees/%s.glb" % n
	if n in Characters.SETTLER_SPECIES or n in ["colonist", "buddy_bot"]:
		return "res://assets/models/characters/%s.glb" % n
	if n.begins_with("crop_"):
		return "res://assets/models/crops/%s.glb" % n
	if n.begins_with("poi_") or n == "garden_plot" or n in GROUPS.props or n.trim_suffix("_lod") in (GROUPS.buildings as Array):
		return "res://assets/models/buildings/%s.glb" % n
	return "res://assets/models/deposits/%s.glb" % n


func _post(m: Node3D, n: String) -> void:
	if n == "hand_scanner" and args.get("headings", "0") != "1":
		m.rotation.y = SCANNER_YAW
	if n.begins_with("pod_") and args.has("anim"):
		_sample(m, args.anim, float(args.get("t", "0.0")))
	if n == "buddy_bot":
		_sample(m, args.get("anim", "happy"), float(args.get("t", "0.2")))
	if n in Characters.SETTLER_SPECIES:
		_sample(m, args.get("anim", "idle"), float(args.get("t", "0.2")))
	if n == "colonist":
		var p: String = args.get("char", "kael")
		_pose(m, Characters.by_id(p), args.get("anim", "idle"), float(args.get("t", "0.2")))
	if n.begins_with("tree_") and n.ends_with("_lod"):
		m.position.y = 0.0


func _pose(m: Node3D, preset: Dictionary, clip: String, seconds: float) -> void:
	ModelLoader.tint_colonist(m, preset.suit, preset.accent)
	_sample(m, clip, seconds)


func _sample(m: Node3D, clip: String, seconds: float) -> void:
	var ap := ModelLoader.find_animation_player(m)
	if ap != null:
		ap.play(clip)
		ap.advance(seconds)
		ap.pause()  # keep the requested sample through warm-up


func _build_environment(dusk: bool, species: bool) -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-14.0 if dusk else -52.0, 45.0 if species else -135.0, 0.0)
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
