extends Node3D
## Throwaway spike: the game's look in Godot 3D (orthographic camera at the game's 42 degree
## pitch, spatial terrain shader, baked glTF assets, one sun with shadows).
## Run: godot --path . res://spike3d/spike.tscn -- out=/tmp/s.png region=shore time=day|dusk cam=ortho|persp|low zoom=1.25 frames=90
## Add stress=1 for the MultiMesh test (prints frame times) and shadows=0 to switch shadows off.

const CELL_M := 1.47  # metres per grid cell (64 px at the 0.4x deposit scale, 43.6 px/m)
const PIXELS_PER_M := 43.6
const WINDOW := Vector2i(44, 36)  # terrain patch in cells
const SPIKE_SEED := 42
const TREE_GLB := "res://spike3d/assets/tree_jungle_cards.glb"
const ROCK_GLB := "res://spike3d/assets/copper.glb"
const COLONIST_GLB := "res://spike3d/assets/colonist.glb"
const HABITAT_GLB := "res://spike3d/assets/habitat.glb"
const TERRAIN_SHADER := preload("res://spike3d/terrain3d.gdshader")
const DAY_SUN := Color(1.0, 0.96, 0.86)
const DUSK_SUN := Color(1.0, 0.55, 0.28)
const STRESS_COUNT := 5000

var args := {}
var gen: WorldGen
var centre := Vector2i.ZERO  # patch centre, in cells
var sun: DirectionalLight3D
var env: Environment
var colonist: Node3D
var colonist_t := 0.0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	gen = WorldGen.new().generate(SPIKE_SEED)
	centre = _pick_centre(args.get("region", "shore"))
	_build_terrain()
	_build_light(args.get("time", "day") == "dusk")
	_place_props()
	_build_camera()
	if args.get("stress", "0") == "1":
		_stress()
	await _run()


func _run() -> void:
	var frames := int(args.get("frames", "90"))
	var times := PackedFloat32Array()
	var viewport_rid := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport_rid, true)
	var cpu := 0.0
	var gpu := 0.0
	var n := 0
	for i in frames:
		await get_tree().process_frame
		if i > frames / 3:
			cpu += RenderingServer.viewport_get_measured_render_time_cpu(viewport_rid)
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(viewport_rid)
			times.append(get_process_delta_time() * 1000.0)
			n += 1
	await RenderingServer.frame_post_draw
	if args.has("out"):
		get_viewport().get_texture().get_image().save_png(args.out)
	times.sort()
	if n > 0:
		print("PERF frame_ms mean=%.2f p95=%.2f render_cpu_ms=%.2f render_gpu_ms=%.2f frames=%d" % [
			_mean(times), times[int(n * 0.95) - 1], cpu / n, gpu / n, n])
	get_tree().quit()


func _mean(a: PackedFloat32Array) -> float:
	var s := 0.0
	for v in a:
		s += v
	return s / maxf(a.size(), 1)


func _process(delta: float) -> void:
	if colonist == null:
		return
	colonist_t += delta * 0.25
	var radius := 2.5
	var p := Vector3(sin(colonist_t) * radius, 0.0, cos(colonist_t) * radius * 0.7)
	colonist.position = p + _anchor
	colonist.rotation.y = colonist_t + PI  # face along the loop


var _anchor := Vector3.ZERO


## Open cell of the region with the most deposits around it (same rule as tests/screenshot.gd).
func _pick_centre(region_name: String) -> Vector2i:
	var regions := {"plains": WorldGen.Region.RED_PLAINS, "jungle": WorldGen.Region.JUNGLE,
		"highlands": WorldGen.Region.HIGHLANDS, "shore": WorldGen.Region.SHORE}
	var want: int = regions.get(region_name, WorldGen.Region.SHORE)
	var best := gen.spawn_cell
	var best_score := -1
	for y in range(8, WorldGen.SIZE - 8, 3):
		for x in range(8, WorldGen.SIZE - 8, 3):
			var c := Vector2i(x, y)
			if gen.region_at(c) != want or not gen.is_walkable(c):
				continue
			var kinds := {}
			var n := 0
			for dy in range(-5, 6):
				for dx in range(-7, 8):
					var d: Dictionary = gen.deposits.get(c + Vector2i(dx, dy), {})
					if not d.is_empty():
						n += 1
						kinds[d.type] = true
			var score := n + kinds.size() * 6
			if score > best_score:
				best_score = score
				best = c
	return best


func _cell_pos(c: Vector2) -> Vector3:
	return Vector3((c.x - centre.x) * CELL_M, 0.0, (c.y - centre.y) * CELL_M)


func _build_terrain() -> void:
	var tv := TerrainView.new()
	var land := ImageTexture.create_from_image(tv._land_weights(gen))
	var water := ImageTexture.create_from_image(tv._water_data(gen))
	var dep := Image.create(WorldGen.SIZE, WorldGen.SIZE, false, Image.FORMAT_RGBA8)
	for c in gen.deposits:
		var col: Color = Items.DEPOSITS[gen.deposits[c].type].color
		var kind := 1.0
		if Items.is_tree(gen.deposits[c].type):
			kind = 0.33
		elif gen.deposits[c].type == "plant":
			kind = 0.66
		dep.set_pixelv(c, Color(col.r, col.g, col.b, kind))
	tv.free()
	var mat := ShaderMaterial.new()
	mat.shader = TERRAIN_SHADER
	mat.set_shader_parameter("land_tex", land)
	mat.set_shader_parameter("water_tex", water)
	mat.set_shader_parameter("deposit_tex", ImageTexture.create_from_image(dep))
	mat.set_shader_parameter("map_cells", float(WorldGen.SIZE))
	mat.set_shader_parameter("cell_m", CELL_M)
	var sub := 4  # vertices per cell
	var x0 := centre.x - WINDOW.x / 2
	var y0 := centre.y - WINDOW.y / 2
	var nx := WINDOW.x * sub
	var ny := WINDOW.y * sub
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	for j in ny + 1:
		for i in nx + 1:
			var cell := Vector2(x0 + float(i) / sub, y0 + float(j) / sub)
			verts.append(_cell_pos(cell))
			uvs.append(cell / float(WorldGen.SIZE))
	for j in ny:
		for i in nx:
			var a := j * (nx + 1) + i
			idx.append_array([a, a + 1, a + nx + 1, a + 1, a + nx + 2, a + nx + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.custom_aabb = AABB(Vector3(-60, -3, -60), Vector3(120, 8, 120))
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.name = "Terrain"
	add_child(mi)


func _build_light(dusk: bool) -> void:
	sun = DirectionalLight3D.new()
	# Light travels toward the lower right of the screen, like the 2D terrain light.
	sun.rotation_degrees = Vector3(-14.0 if dusk else -52.0, -135.0, 0.0)
	sun.light_color = DUSK_SUN if dusk else DAY_SUN
	sun.light_energy = 1.3 if dusk else 1.1
	sun.shadow_enabled = args.get("shadows", "1") == "1"
	sun.directional_shadow_max_distance = 45.0
	sun.shadow_blur = 1.5
	sun.shadow_opacity = 0.65
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(sun)
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.45, 0.62, 0.72) if not dusk else Color(0.30, 0.22, 0.38)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.58, 0.72, 0.85) if not dusk else Color(0.32, 0.30, 0.55)
	env.ambient_light_energy = 1.0 if not dusk else 0.4
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 1.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.7
	env.adjustment_contrast = 1.0
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.ssao_enabled = true  # Forward+ only; ignored by the Compatibility renderer
	env.ssao_radius = 1.2
	env.fog_enabled = false
	env.fog_light_color = Color(0.7, 0.8, 0.85) if not dusk else Color(0.55, 0.4, 0.5)
	env.fog_density = 0.004
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	if dusk:  # something that casts light at night: a lamp by the habitat door
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(1.0, 0.8, 0.5)
		lamp.light_energy = 2.5
		lamp.omni_range = 6.0
		lamp.shadow_enabled = true
		lamp.position = _cell_pos(Vector2(centre) + Vector2(3.0, -1.0)) + Vector3(0.0, 1.6, -1.7)
		add_child(lamp)


func _load_glb(path: String) -> Node3D:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(ProjectSettings.globalize_path(path), state) != OK:
		push_error("cannot load " + path)
		return Node3D.new()
	return doc.generate_scene(state) as Node3D


func _height_at(cell: Vector2) -> float:
	return 0.0  # props are snapped by raycast in _snap()


func _place_props() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var tree_src := _load_glb(TREE_GLB)
	_fix_foliage(tree_src)
	var dep_src := {}  # deposit type -> loaded glb, falls back to copper
	var rock_src := _load_glb(ROCK_GLB)
	if args.get("sheet", "0") == "1":  # contact sheet: every deposit type in a grid, for art review
		_anchor = _cell_pos(Vector2(centre) + Vector2(0.5, 0.5))
		var kinds := ["rock", "iron", "copper", "coal", "bauxite", "sulfur", "crystal", "gold", "titanium", "salt", "lithium", "uranium", "plant"]
		for i in kinds.size():
			var inst: Node3D = _load_glb("res://spike3d/assets/%s.glb" % kinds[i])
			inst.position = _anchor + Vector3((i % 5 - 2) * 2.4, 0.0, (i / 5 - 1) * 2.4)
			add_child(inst)
		colonist = null
		return
	var x0 := centre.x - WINDOW.x / 2 + 3
	var y0 := centre.y - WINDOW.y / 2 + 3
	var n_trees := 0
	var n_rocks := 0
	for y in range(y0, y0 + WINDOW.y - 6):
		for x in range(x0, x0 + WINDOW.x - 6):
			var c := Vector2i(x, y)
			var d: Dictionary = gen.deposits.get(c, {})
			if d.is_empty() or gen.is_water(c):
				continue
			var tree := Items.is_tree(d.type)
			if not tree and not dep_src.has(d.type):
				var path := "res://spike3d/assets/%s.glb" % d.type
				dep_src[d.type] = _load_glb(path) if FileAccess.file_exists(path) else rock_src
			var inst: Node3D = (tree_src if tree else dep_src[d.type]).duplicate()
			var jitter := Vector2(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.3, 0.3))
			inst.position = _cell_pos(Vector2(c) + Vector2(0.5, 0.5) + jitter)
			inst.rotation.y = rng.randf() * TAU
			inst.scale = Vector3.ONE * rng.randf_range(0.85, 1.15)
			add_child(inst)
			if tree:
				n_trees += 1
			else:
				n_rocks += 1
	print("props trees=%d rocks=%d" % [n_trees, n_rocks])
	# Habitat module next to the centre, colonist loops in front of it.
	var hab := _load_glb(HABITAT_GLB)
	hab.position = _cell_pos(Vector2(centre) + Vector2(4.5, -2.5))
	add_child(hab)
	colonist = _load_glb(COLONIST_GLB)
	_tint_colonist(colonist, Characters.by_id(args.get("char", "nova")))
	_anchor = _cell_pos(Vector2(centre) + Vector2(0.5, 0.5))
	add_child(colonist)
	var ap := _find_player(colonist)
	if ap:
		var clip := ap.get_animation_list()[0]
		ap.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
		ap.play(clip)
	else:
		push_warning("colonist has no AnimationPlayer")


## Leaf cards need alpha cut-out, both sides, and shadows that follow the leaf shape.
func _fix_foliage(n: Node) -> void:
	for mi in _mesh_instances(n):
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if m != null and m.resource_name.begins_with("foliage"):
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				m.alpha_scissor_threshold = 0.5
				m.cull_mode = BaseMaterial3D.CULL_DISABLED
				m.vertex_color_use_as_albedo = true
				m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
				m.roughness = 0.75
				m.albedo_color = Color(1.0, 1.05, 0.95)
				m.backlight_enabled = true
				m.backlight = Color(0.25, 0.4, 0.15)


## Multiplies the exported grey shading of each recolour slot by the preset colour.
func _tint_colonist(n: Node, preset: Dictionary) -> void:
	var slots := {"tint_suit": preset.suit, "tint_visor": Color(0.35, 0.8, 0.95), "tint_accent": preset.accent}
	for mi in _mesh_instances(n):
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if m == null:
				continue
			for k in slots:
				if m.resource_name.begins_with(k) and not m.has_meta("tinted"):
					m.albedo_color = m.albedo_color * slots[k]
					m.set_meta("tinted", true)


func _find_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var r := _find_player(c)
		if r:
			return r
	return null


func _build_camera() -> void:
	var cam := Camera3D.new()
	var mode: String = args.get("cam", "ortho")
	var zoom := float(args.get("zoom", "1.25"))
	var target := _anchor + Vector3(0.0, 0.8, 0.0)
	var pitch := 48.0  # degrees below the horizon: the game's 42 degrees from straight down
	var dist := 40.0
	match mode:
		"persp":  # narrow-FOV perspective at the same angle
			cam.projection = Camera3D.PROJECTION_PERSPECTIVE
			cam.fov = 25.0
			dist = 16.5 * 1.25 / zoom / (2.0 * tan(deg_to_rad(12.5))) * 1.0
		"low":  # third-person: close and low, behind the colonist
			cam.projection = Camera3D.PROJECTION_PERSPECTIVE
			cam.fov = 55.0
			pitch = 22.0
			dist = 9.0 / zoom * 1.25
		_:
			cam.projection = Camera3D.PROJECTION_ORTHOGONAL
			cam.keep_aspect = Camera3D.KEEP_HEIGHT
			cam.size = 720.0 * 1.25 / zoom / PIXELS_PER_M * (1.0 / 1.25)
	cam.near = 0.5
	cam.far = 200.0
	cam.rotation_degrees = Vector3(-pitch, 0.0, 0.0)
	var back := Vector3(0.0, sin(deg_to_rad(pitch)), cos(deg_to_rad(pitch)))
	cam.position = target + back * dist
	add_child(cam)
	cam.current = true


## 5000 more instances through MultiMesh, to measure what a full map costs.
func _stress() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var sources := [_load_glb("res://spike3d/assets/tree_jungle_lod.glb"), _load_glb(ROCK_GLB)]
	var shares := [0.8, 0.2]
	for s in 2:
		var count: int = int(STRESS_COUNT * shares[s])
		for mi in _mesh_instances(sources[s]):
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mi.mesh
			mm.instance_count = count
			for i in count:
				var p := Vector3(rng.randf_range(-14.0, 14.0), 0.0, rng.randf_range(-12.0, 12.0)) + _anchor
				var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.2))
				mm.set_instance_transform(i, Transform3D(b, p) * mi.transform)
			var node := MultiMeshInstance3D.new()
			node.multimesh = mm
			add_child(node)
		sources[s].free()


func _mesh_instances(n: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		out.append_array(_mesh_instances(c))
	return out
