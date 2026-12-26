class_name BuildingView
extends Node3D
## Every building as a model: near and far tier, paint, the glow of its lamps, its turning parts and the smelters'
## steam. Reads the 2D logic and never changes it.

const EFFECT_MARGIN := 200.0  # px past the screen edge where a tall model can still show
const SEEN_STEP := 100.0  # px the view may slide before the buildings on screen are looked up again
const EMIT_PREFIX := "emit_"
const FOG_LAMP_BOOST := 1.5  # extra share of emission lamps get in full fog, so they glow through it
const EFFECT_EASE_SECONDS := 0.5  # machine spin and glow ease in/out duration (#363)
const ANIM_PREFIX := "anim_"
const LAMP_NODES := "lamp_*"
const STEAM_NODE := "emit_steam"  # empty node where a building's steam starts
const LAMP_RANGE_M := 2.0  # reach of a lamp's light, about one and a half cells
const LAMP_ENERGY := 0.6  # light energy at a glow of 1
const STEAM_MAX_PER_MACHINE := 6  # max pooled puffs per running smelter (#364)
const STEAM_POOL_MAX := 180  # shared MultiMesh pool (30 machines x 6 puffs)
const STEAM_CHIMNEY_LOCAL := Vector3(0.42, 1.38, -0.07)  # just above smelter.glb chimney_lip
const STEAM_LIFETIME := 1.6  # seconds per puff
const STEAM_RISE_SPEED := 0.9  # metres per second
const STEAM_DRIFT_M := 0.22  # gentle lateral drift over puff lifetime
const STEAM_START_R := 0.08  # initial puff radius (m)
const STEAM_END_R := 0.28  # expanded puff radius (m)
const STEAM_COLOR := Color(0.92, 0.94, 0.96, 0.72)
const TURBINE_HEIGHT_M := 1.6 * Space.CELL_M  # stand-in wind turbine: tower height (m)
const TURBINE_TOWER_R_M := 0.12 * Space.CELL_M  # tower radius at the foot (m)
const TURBINE_BLADES := 3  # blades on the stand-in rotor
const TURBINE_BLADE_M := 0.9 * Space.CELL_M  # blade length from the hub (m)
const TURBINE_BLADE_W_M := 0.22 * Space.CELL_M  # blade width (m)
const TURBINE_BLADE_T_M := 0.04 * Space.CELL_M  # blade thickness (m)
const TURBINE_GREY := Color(0.82, 0.84, 0.86)  # stopgap colour until the model (#238) lands

var world: World
var terrain: TerrainView
var _view_ppm := 0.0  # screen pixels per metre of ground, 0 until a camera was seen (every model stays near)
var _view_fwd := Vector3.FORWARD  # ground direction the camera looks along
var _ranges: DroneRangeView  # tints machines inside drone range; told when a model node is replaced
var _building_lods := {}  # Building -> {near_path, far_path, group, size, is_far}: machines that have a far mesh (#351)
var _buildings := {}  # Building -> Node3D
var _glows := {}  # Building -> Array of {mat, base, name, cur, target, span, last, light}: emit_* materials this building drives
var _spinners := {}  # Building -> Array of {node, name, cur, rate}: anim_* nodes this building turns
var _steams := {}  # Smelter -> Array[Dictionary]: pooled puff states (<= STEAM_MAX_PER_MACHINE each)
var _seen: Array[Building] = []  # the buildings on screen that have lamps or turning parts
var _seen_view: Array = []  # camera, screen, basis and size `_seen` was made for; empty to look again
var _seen_from := Vector3.ZERO  # where that camera stood
var _mailboxes: Array[Building] = []  # their flag shows unread mail
var _steam_mmi: MultiMeshInstance3D = null
var _steam_mm: MultiMesh = null
var _banner: ColonyBanner


func setup(p_world: World, p_terrain: TerrainView) -> void:
	world = p_world
	terrain = p_terrain
	name = "BuildingView"
	for b: Building in world.buildings.values():
		_on_building_placed(b)
	world.building_placed.connect(_on_building_placed)
	world.building_removed.connect(_on_building_removed)
	world.building_upgrading.connect(_on_building_removed)  # drop the old tier's model,
	world.building_upgraded.connect(_on_building_placed)  # then add the new one
	world.building_painted.connect(_on_building_painted)
	_ranges = DroneRangeView.new()  # after the connects above, so it sees each new model
	add_child(_ranges)
	_ranges.setup(world, terrain, _buildings)


func _process(delta: float) -> void:
	_update_effects(delta)


## Moves every machine to the tier its size on screen asks for: `px_per_m` is how big a metre of ground is, and
## `forward` is where the camera looks.
func set_view(px_per_m: float, forward: Vector3) -> void:
	_view_ppm = px_per_m
	_view_fwd = forward
	for b: Building in _building_lods.keys():
		if _buildings.has(b):
			_retier_building(b)


## True if the machine `b` currently shows its far model (for tests).
func is_far_building(b: Building) -> bool:
	return _building_lods.has(b) and _building_lods[b].is_far


func _on_building_placed(b: Building) -> void:
	if b.id == Buildings.CABLE:
		return  # CableView draws the whole route
	var model: String = Buildings.def(b.id).get("model", "")
	var m := _make_building_model(b, model)
	if m == null:
		return
	add_child(m)
	m.position = Space.to_3d(b.global_position, terrain.height_at_px(b.global_position))  # the footprint centre
	m.rotation.y = b.rot * -PI / 2.0  # a quarter turn takes the model's long X axis onto map y
	_buildings[b] = m
	_collect_effects(b, m)
	if b.id == "crash_pod":
		_place_colony_banner(b)
	if b is Mailbox:
		_mailboxes.append(b)
		(b as Mailbox).sync_flag(m)
	if b is SignalSpire:
		(b as SignalSpire).parts_changed.connect(_show_spire_stage.bind(b))
		_show_spire_stage(b)
	if b is GardenPlot:
		(b as GardenPlot).attach_plants(m)
	_register_building_lod(b, model, m)


func _show_spire_stage(spire: SignalSpire) -> void:
	SpireModel.show_stage(_buildings[spire], spire)


## The model node of a building: the glTF at `model` ("" for the stand-ins), tinted and scaled, not yet in the tree.
func _make_building_model(b: Building, model: String) -> Node3D:
	var m: Node3D
	if b is Rover:
		m = RoverModel.new()  # its glTF model plus the headlight beams
	elif model != "":
		m = ModelLoader.instance(model)
	elif b.id == "wind_turbine":
		m = make_turbine()  # no model yet (#238): a stand-in whose anim_rotor turns with the output
	else:
		m = b.stopgap_model()
	if m == null:
		return null
	m.name = "Building_%s_%d_%d" % [b.id, b.cell.x, b.cell.y]
	var def := Buildings.def(b.id)
	if def.has("tint"):
		tint_model(m, def.tint)
	m.scale = def.get("model_scale", Vector3.ONE)
	return m


## Remembers a machine that has a far mesh, so `set_view` / `_retier_building` can switch it. The near model gives the bounding box.
func _register_building_lod(b: Building, model: String, near: Node3D) -> void:
	var far := LodRule.far_path(model)
	if far == "":
		return
	_building_lods[b] = {"near_path": model, "far_path": far, "group": LodRule.group_of(model),
		"size": LodRule.model_size(near), "is_far": false}
	_retier_building(b)


## Switches a machine to the tier its current on-screen height asks for.
func _retier_building(b: Building) -> void:
	var lod: Dictionary = _building_lods[b]
	var m: Node3D = _buildings[b]
	var px := Space.screen_px(lod.size, m.basis, _view_ppm, _view_fwd)
	var far := _view_ppm > 0.0 and LodRule.next_far(lod.group, px, lod.is_far)
	if far != lod.is_far:
		_swap_building_model(b, far)


## Replaces a machine's model by its near or far version. Lamp glow and spinner state carry over, so nothing jumps.
func _swap_building_model(b: Building, far: bool) -> void:
	var lod: Dictionary = _building_lods[b]
	var m := _make_building_model(b, lod.far_path if far else lod.near_path)
	if m == null:
		return
	var old: Node3D = _buildings[b]
	var glows_before: Array = _glows.get(b, [])
	var spinners_before: Array = _spinners.get(b, [])
	var steam_before: Array = _steams.get(b, [])
	remove_child(old)
	add_child(m)
	m.transform = old.transform
	_buildings[b] = m
	_glows.erase(b)
	_spinners.erase(b)
	_collect_effects(b, m)
	if b.has_paint():
		_on_building_painted(b)
	if b.id == "crash_pod":
		_place_colony_banner(b)
	_carry_effect_state(_glows.get(b, []), glows_before, ["cur", "target", "span"])
	for g: Dictionary in _glows.get(b, []):
		g.last = -1.0  # the new material copy has not been given the carried glow yet
	_carry_effect_state(_spinners.get(b, []), spinners_before, ["cur", "rate"])
	for sp: Dictionary in _spinners.get(b, []):
		for old_sp: Dictionary in spinners_before:
			if old_sp.name == sp.name:
				(sp.node as Node3D).rotation = (old_sp.node as Node3D).rotation  # keep the blade angle
	if _steams.has(b):
		_steams[b] = steam_before
	old.queue_free()
	lod.is_far = far
	if _ranges != null:
		_ranges.refresh()  # the overlay sat on the old node


## Copies `keys` from the entries of `before` into the entry with the same name in `after`.
static func _carry_effect_state(after: Array, before: Array, keys: Array[String]) -> void:
	for entry: Dictionary in after:
		for prev: Dictionary in before:
			if prev.name == entry.name:
				for key in keys:
					entry[key] = prev[key]


## The model node standing for `b`, null when it has none (a cable).
func model_of(b: Building) -> Node3D:
	return _buildings.get(b)


## CableView turns each pole to face its line.
func turn_poles(yaws: Dictionary) -> void:
	for b: Building in yaws:
		var m: Node3D = _buildings.get(b)
		if m != null:
			m.rotation.y = yaws[b]


func _on_building_painted(b: Building) -> void:
	var m: Node3D = _buildings.get(b)
	if m == null:
		return
	if b.has_paint():
		ModelLoader.paint_materials(m, b.get_paint_color())
	elif Buildings.def(b.id).has("tint"):
		# Tier colours are overrides too. Rebuild them from the shared base mesh.
		tint_model(m, Buildings.def(b.id).tint)
	else:
		ModelLoader.clear_paint_materials(m)


## Stopgap look of a tier without its own model: every material but the glowing ones takes `tint`.
static func tint_model(m: Node3D, tint: Color) -> void:
	for mi in ModelLoader.mesh_instances(m):
		for i in mi.mesh.get_surface_count():
			var sm := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if sm == null or sm.resource_name.begins_with(EMIT_PREFIX):
				continue
			var copy := sm.duplicate() as StandardMaterial3D
			copy.albedo_color *= tint
			mi.set_surface_override_material(i, copy)


## Finds the emit_* materials (copied, so each building has its own) and anim_* nodes of a model.
func _collect_effects(b: Building, m: Node3D) -> void:
	var lamp_boost := 1.0 + FOG_LAMP_BOOST * Weather.intensity_now("fog")
	var glows: Array[Dictionary] = []
	for mi in ModelLoader.mesh_instances(m):
		for i in mi.mesh.get_surface_count():
			var sm := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if sm == null or not sm.resource_name.begins_with(EMIT_PREFIX):
				continue
			var copy := sm.duplicate() as StandardMaterial3D
			mi.set_surface_override_material(i, copy)
			var init_k := b.emission_scale(sm.resource_name) * lamp_boost
			glows.append({"mat": copy, "base": copy.emission_energy_multiplier, "name": sm.resource_name,
				"cur": init_k, "target": init_k, "span": 0.0, "last": -1.0,
				"light": _make_lamp(m, copy.emission) if sm.resource_name == b.lamp_material() else null})
	_place_steam(b, m)
	if not glows.is_empty():
		_glows[b] = glows
	var spinners: Array[Dictionary] = []
	for n in m.find_children(ANIM_PREFIX + "*", "Node3D", true, false):
		spinners.append({"node": n, "name": n.name, "cur": 0.0, "rate": 0.0})
	if not spinners.is_empty():
		_spinners[b] = spinners
	_seen_view = []
	if b is Smelter:
		_steams[b] = []
		_ensure_steam_pool()


func _update_effects(delta: float) -> void:
	for b: Building in _mailboxes:
		if is_instance_valid(b):
			(b as Mailbox).sync_flag(_buildings[b] as Node3D)
	var dt := GameClock.scaled(delta)
	var lamp_boost := 1.0 + FOG_LAMP_BOOST * Weather.intensity_now("fog")
	_refresh_seen()
	for b in _seen:
		if is_instance_valid(b):
			_ease_glows(b, lamp_boost, dt)
			_turn_spinners(b, dt)
	_update_steam(dt)


## Eases the lamps of `b` to the glow it asks for.
func _ease_glows(b: Building, lamp_boost: float, dt: float) -> void:
	for g: Dictionary in _glows.get(b, []):
		var target := b.emission_scale(g.name) * lamp_boost
		var cur := float(g.cur)
		if dt > 0.0:
			var span := float(g.span)
			if absf(target - cur) > 0.001:
				if span == 0.0 or absf(target - float(g.target)) > 0.001:
					span = maxf(absf(target - cur), 0.01)
					g.span = span
					g.target = target
				cur = move_toward(cur, target, (span / EFFECT_EASE_SECONDS) * dt)
				g.cur = cur
			else:
				cur = target
				g.cur = cur
				g.target = target
				g.span = 0.0
		if absf(cur - float(g.last)) > 0.001:
			g.last = cur
			(g.mat as StandardMaterial3D).emission_energy_multiplier = float(g.base) * cur
			if g.light != null:
				(g.light as OmniLight3D).light_energy = LAMP_ENERGY * cur


## Turns the moving parts of `b`, easing to the speed it asks for.
func _turn_spinners(b: Building, dt: float) -> void:
	for sp: Dictionary in _spinners.get(b, []):
		var target := b.spin_speed(sp.name)
		var cur := float(sp.cur)
		var rate := float(sp.rate)
		if dt > 0.0:
			if target != 0.0:
				rate = maxf(rate, absf(target))
			if rate > 0.0:
				cur = move_toward(cur, target, (rate / EFFECT_EASE_SECONDS) * dt)
				sp.cur = cur
				sp.rate = rate if target != 0.0 or cur != 0.0 else 0.0
			else:
				cur = 0.0
				sp.cur = 0.0
		if cur != 0.0 and dt > 0.0:
			(sp.node as Node3D).rotate_y(cur * dt)


## A shadowless light on the model's lamp node, or null without one. `_ease_glows` sets its energy.
func _make_lamp(m: Node3D, color: Color) -> OmniLight3D:
	var at := m.find_child(LAMP_NODES, true, false) as Node3D
	if at == null:
		return null
	var light := OmniLight3D.new()
	light.light_color = color
	light.omni_range = LAMP_RANGE_M
	light.light_energy = 0.0
	at.add_child(light)
	return light


func _place_steam(b: Building, m: Node3D) -> void:
	var steam := b.make_steam()
	var at := m.find_child(STEAM_NODE, true, false) as Node3D
	if steam != null and at != null:
		at.add_child(steam)


## Looks up which buildings are on screen. Off screen nothing is animated: with hundreds of machines that was half the
## frame, and they ease in when seen. The look itself is skipped until the view turns, zooms or slides SEEN_STEP px, so
## it reaches that much past EFFECT_MARGIN. Without a flat (orthogonal) camera it looks every time.
func _refresh_seen() -> void:
	var cam := get_viewport().get_camera_3d()
	var screen := get_viewport().get_visible_rect()
	var view: Array = []
	if cam != null and cam.projection == Camera3D.PROJECTION_ORTHOGONAL:
		view = [cam, screen, cam.global_basis, cam.size]
		var slid := cam.global_position.distance_to(_seen_from) * Space.px_per_metre(cam)
		if view == _seen_view and slid < SEEN_STEP:
			return
		_seen_from = cam.global_position
	_seen_view = view
	_seen.clear()
	var reach := screen.grow(EFFECT_MARGIN + SEEN_STEP)
	for b: Building in _buildings:
		if (_glows.has(b) or _spinners.has(b)) and _in_view(b, cam, reach):
			_seen.append(b)


## Is `b`'s model on `screen`? Without a camera (a bare test view) everything counts as seen.
func _in_view(b: Building, cam: Camera3D, screen: Rect2) -> bool:
	var model := _buildings.get(b) as Node3D
	return cam == null or model == null or screen.has_point(cam.unproject_position(model.global_position))


func _ensure_steam_pool() -> void:
	if _steam_mmi != null:
		return
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 6
	mesh.rings = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color.WHITE
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	mesh.material = mat
	_steam_mm = MultiMesh.new()
	_steam_mm.transform_format = MultiMesh.TRANSFORM_3D
	_steam_mm.use_colors = true
	_steam_mm.mesh = mesh
	_steam_mm.instance_count = STEAM_POOL_MAX
	_steam_mm.visible_instance_count = 0
	_steam_mmi = MultiMeshInstance3D.new()
	_steam_mmi.name = "SmelterSteamPool"
	_steam_mmi.multimesh = _steam_mm
	_steam_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_steam_mmi)


func _update_steam(dt: float) -> void:
	if _steams.is_empty():
		if _steam_mm != null:
			_steam_mm.visible_instance_count = 0
		return
	_ensure_steam_pool()
	var used := 0
	for b: Building in _steams.keys():
		if used >= STEAM_POOL_MAX:  # nothing left to draw the other machines' puffs with
			break
		if not is_instance_valid(b) or not _buildings.has(b):
			_steams.erase(b)
			continue
		var puffs: Array = _steams[b]
		if b.status_state() != Building.State.RUNNING:
			puffs.clear()
			continue
		var m: Node3D = _buildings[b]
		var origin := m.global_position + m.global_transform.basis * STEAM_CHIMNEY_LOCAL
		if puffs.is_empty():
			# Stagger initial ages so a running smelter immediately shows rising puffs.
			for i in STEAM_MAX_PER_MACHINE:
				puffs.append({
					"age": float(i) * (STEAM_LIFETIME / float(STEAM_MAX_PER_MACHINE)),
					"phase": float(i) * 1.1,
				})
		elif dt > 0.0:
			for p: Dictionary in puffs:
				p.age = fmod(float(p.age) + dt, STEAM_LIFETIME)
		for p: Dictionary in puffs:
			if used >= STEAM_POOL_MAX:
				break
			var t := clampf(float(p.age) / STEAM_LIFETIME, 0.0, 1.0)
			var r := lerpf(STEAM_START_R, STEAM_END_R, t)
			var ph := float(p.phase)
			var off := Vector3(
				sin(ph + t * 2.5) * STEAM_DRIFT_M * t,
				t * STEAM_RISE_SPEED * STEAM_LIFETIME,
				cos(ph + t * 2.1) * STEAM_DRIFT_M * t
			)
			var xf := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * r), origin + off)
			var alpha := STEAM_COLOR.a * sin(t * PI)
			_steam_mm.set_instance_transform(used, xf)
			_steam_mm.set_instance_color(used, Color(STEAM_COLOR.r, STEAM_COLOR.g, STEAM_COLOR.b, alpha))
			used += 1
	_steam_mm.visible_instance_count = used


## Active steam puff count for one building (0 when idle).
func steam_count(b: Building) -> int:
	if not _steams.has(b):
		return 0
	return (_steams[b] as Array).size()


## Total active steam puffs currently drawn in the shared pool.
func total_steam_count() -> int:
	return _steam_mm.visible_instance_count if _steam_mm != null else 0


## Maximum capacity of the shared steam MultiMesh pool.
func steam_pool_capacity() -> int:
	return STEAM_POOL_MAX


func _on_building_removed(b: Building) -> void:
	_glows.erase(b)
	_spinners.erase(b)
	_seen.erase(b)
	_steams.erase(b)
	_mailboxes.erase(b)
	_building_lods.erase(b)
	var m: Node3D = _buildings.get(b)
	if m != null:
		m.queue_free()
	_buildings.erase(b)
	if b.id == "crash_pod":
		_remove_colony_banner()


func _place_colony_banner(pod: Building) -> void:
	_remove_colony_banner()
	_banner = ColonyBanner.new()
	_banner.setup(world, terrain, pod)
	add_child(_banner)


func _remove_colony_banner() -> void:
	if _banner != null and is_instance_valid(_banner):
		_banner.queue_free()
	_banner = null


## Stand-in wind turbine: a grey tower with a three-blade rotor on an `anim_rotor` node, so `_collect_effects`
## finds it and `spin_speed` turns it like any model.
static func make_turbine() -> Node3D:
	var root := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = TURBINE_GREY
	var tower := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = TURBINE_TOWER_R_M * 0.6
	cyl.bottom_radius = TURBINE_TOWER_R_M
	cyl.height = TURBINE_HEIGHT_M
	tower.mesh = cyl
	tower.material_override = mat
	tower.position.y = TURBINE_HEIGHT_M / 2.0
	root.add_child(tower)
	var rotor := Node3D.new()
	rotor.name = ANIM_PREFIX + "rotor"
	rotor.position.y = TURBINE_HEIGHT_M
	root.add_child(rotor)
	for k in TURBINE_BLADES:
		var angle := k * TAU / TURBINE_BLADES
		var blade := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(TURBINE_BLADE_W_M, TURBINE_BLADE_T_M, TURBINE_BLADE_M)
		blade.mesh = bm
		blade.material_override = mat
		blade.rotation.y = angle  # the long side points out from the hub along (sin, cos)
		blade.position = Vector3(sin(angle), 0.0, cos(angle)) * (TURBINE_BLADE_M / 2.0)
		rotor.add_child(blade)
	return root
