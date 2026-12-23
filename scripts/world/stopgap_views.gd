class_name StopgapViews
extends Node3D
## The buildings and colonists as glTF models, with the PropView and DroneView of the same world.
## Everything here reads the 2D logic and never changes it. Being split into permanent views piece by piece (#525).

const EFFECT_MARGIN := 200.0  # px past the screen edge where a tall model can still show
const MOVE_SPEED_MIN := 5.0  # px/s above which the colonist plays the walk cycle
const XRAY_SHADER := preload("res://scripts/player/xray_outline.gdshader")
const XRAY_SETTLER_STRENGTH := 0.6  # settlers' see-through silhouette is fainter than the players'
const FACE_TURN := 12.0  # exponential yaw response per second
const CLIP_BLEND := 0.15
## Fallback Skeleton3D pose angles (radians, right-hand X axis: + tilts +Y toward +Z front, - tilts -Y toward +Z front)
## used when colonist.glb has no "sit" animation clip (draft PR #552). Verified against bench.glb and bonfire.gd.
const SIT_CHAIR_CHEST_PITCH := 0.15  # slight forward lean so backpack vents clear backrest (-0.17 m)
const SIT_CHAIR_HEAD_PITCH := -0.10  # counter-tilt so visor faces forward
const SIT_CHAIR_THIGH_PITCH := -PI * 0.5  # thighs horizontal forward (+Z)
const SIT_CHAIR_SHIN_PITCH_REL := PI * 0.5  # shins hang vertically down (-Y)
const SIT_CHAIR_ARM_PITCH := -0.35  # upper arms angled slightly forward
const SIT_CHAIR_ELBOW_PITCH_REL := -1.05  # forearms rest forward over thighs, clear of seat/armrests
const SIT_GROUND_CHEST_PITCH := 0.08  # relaxed forward lean by the campfire
const SIT_GROUND_HEAD_PITCH := -0.04
const SIT_GROUND_THIGH_PITCH := -2.35  # knees raised cleanly in front of chest
const SIT_GROUND_SHIN_PITCH_REL := 1.58  # boots planted flat near y = 0.01 m, clear of fire logs
const SIT_GROUND_ARM_PITCH := -0.55  # upper arms reach toward raised knees
const SIT_GROUND_ELBOW_PITCH_REL := -0.85  # forearms rest across knees, clear of ground
const STOP_HOLD := 0.08  # seconds to carry the stride through a brief input gap
const STOP_BLEND := 0.22  # seconds to transfer weight back to idle
const MIN_CADENCE := 0.3  # keep the last step moving during the blend
const PICK_PREFIX := "pick_"
const CARRY_SUFFIX := "_pick"  # the idle and walk clips with the pick in both hands
const EMIT_PREFIX := "emit_"
const FOG_LAMP_BOOST := 1.5  # extra share of emission lamps get in full fog, so they glow through it
const EFFECT_EASE_SECONDS := 0.5  # machine spin and glow ease in/out duration (#363)
const ANIM_PREFIX := "anim_"
const STEAM_MAX_PER_MACHINE := 6  # max pooled puffs per running smelter (#364)
const STEAM_POOL_MAX := 180  # shared MultiMesh pool (30 machines x 6 puffs)
const STEAM_CHIMNEY_LOCAL := Vector3(0.42, 1.38, -0.07)  # just above smelter.glb chimney_lip
const STEAM_LIFETIME := 1.6  # seconds per puff
const STEAM_RISE_SPEED := 0.9  # metres per second
const STEAM_DRIFT_M := 0.22  # gentle lateral drift over puff lifetime
const STEAM_START_R := 0.08  # initial puff radius (m)
const STEAM_END_R := 0.28  # expanded puff radius (m)
const STEAM_COLOR := Color(0.92, 0.94, 0.96, 0.72)
const FLOAT_R_M := 0.09  # radius (m) of the fishing float
const FLOAT_Y_M := 0.08  # float centre height (m) above the water while it waits
const FLOAT_BOB_M := 0.025  # how far (m) it bobs up and down
const FLOAT_BOB_RATE := 3.0  # bob speed (radians per second)
const FLOAT_DIP_M := 0.09  # how far (m) it drops while a fish bites
const FLOAT_COLOR := Color(0.93, 0.36, 0.24)
const SCANNER_POS := Vector3(-0.26, 0.78, 0.34)  # handheld stopgap scanner offset in colonist local space
const SCANNER_TILT := -0.32  # radians tilted slightly upward so the glowing screen reads from the camera
const SCANNER_BODY_SIZE := Vector3(0.14, 0.055, 0.19)  # housing dimensions (m)
const SCANNER_BODY_ROUGHNESS := 0.45  # housing surface roughness
const SCANNER_SCREEN_SIZE := Vector3(0.10, 0.015, 0.11)  # sonar screen dimensions (m)
const SCANNER_SCREEN_OFFSET := Vector3(0.0, 0.026, -0.01)  # screen offset on top of housing (m)
const SCANNER_LENS_R_M := 0.042  # front sensor / focus lens ring radius (m)
const SCANNER_LENS_H_M := 0.03  # front sensor ring thickness (m)
const SCANNER_LENS_OFFSET := Vector3(0.0, 0.005, 0.105)  # front lens offset (m)
const SCANNER_PRONG_SIZE := Vector3(0.018, 0.018, 0.08)  # twin sensor prong dimensions (m)
const SCANNER_PRONG_OFFSET := Vector3(0.055, 0.01, 0.11)  # prong offset from centreline (m)
const SCANNER_PRONG_YAW := 0.22  # outward prong splay angle (radians)
const SCANNER_EMIT_ACTIVE := 2.6  # screen emission while a pulse ring is sweeping
const SCANNER_EMIT_IDLE := 1.1  # screen emission at rest
const SCANNER_LENS_EMIT_ACTIVE := 2.4  # front lens emission during a sweep
const SCANNER_LENS_EMIT_UPGRADED := 1.5  # front lens emission at rest once upgraded
const SCANNER_LENS_EMIT_BASE := 0.9  # front lens emission at rest before upgrade
const SCANNER_BODY_COLOR := Color(0.18, 0.27, 0.33)
const SCANNER_SCREEN_COLOR := Color(0.28, 0.94, 0.88)
const SCANNER_LENS_COLOR := Color(0.60, 0.90, 1.00)
const TURBINE_HEIGHT_M := 1.6 * Space.CELL_M  # stand-in wind turbine: tower height (m)
const TURBINE_TOWER_R_M := 0.12 * Space.CELL_M  # tower radius at the foot (m)
const TURBINE_BLADES := 3  # blades on the stand-in rotor
const TURBINE_BLADE_M := 0.9 * Space.CELL_M  # blade length from the hub (m)
const TURBINE_BLADE_W_M := 0.22 * Space.CELL_M  # blade width (m)
const TURBINE_BLADE_T_M := 0.04 * Space.CELL_M  # blade thickness (m)
const TURBINE_GREY := Color(0.82, 0.84, 0.86)  # stopgap colour until the model (#238) lands
const BUDDY_ALT_M := 1.1  # height (m) the buddy bot hovers above the ground
const BUDDY_R_M := 0.22  # radius (m) of the stand-in body until the model (#264) lands
const BUDDY_EYE_R_M := 0.08  # radius (m) of its eye
const BUDDY_BOB_M := 0.07  # idle bob height (m)
const BUDDY_BOB_RATE := 3.0  # idle bob speed (radians per second)
const BUDDY_HAPPY_BOB := 3.0  # times bigger and faster while it celebrates a goal
const BUDDY_SHIVER_M := 0.04  # sideways shake (m) in a storm
const BUDDY_SHIVER_RATE := 40.0  # shake speed (radians per second)
const BUDDY_BODY := Color(0.95, 0.60, 0.35)
const BUDDY_EYE := Color(0.3, 0.85, 1.0)

const BANNER_OFFSET_PX := Vector2(88.0, 26.0)  # beside the crash pod, clear of its hull (#245)
const BANNER_POLE_H := 2.35  # height (m) of the colony banner pole
const BANNER_POLE_R := 0.045  # radius (m) of the banner pole
const BANNER_CLOTH_SIZE := Vector2(0.76, 1.12)  # width x height (m) of the hanging banner cloth
const BANNER_BASE_COLOR := Color(0.16, 0.19, 0.23)
const BANNER_METAL_COLOR := Color(0.58, 0.62, 0.66)

var world: World
var terrain: TerrainView
var props: PropView
var drones: DroneView
var _ranges: DroneRangeView  # tints machines inside drone range; told when a model node is replaced
var _view_ppm := 0.0  # screen pixels per metre of ground, 0 until a camera was seen (every model stays near)
var _view_fwd := Vector3.FORWARD  # ground direction the camera looks along
var _building_lods := {}  # Building -> {near_path, far_path, group, size, is_far}: machines that have a far mesh (#351)
var _buildings := {}  # Building -> Node3D
var _glows := {}  # Building -> Array of {mat, base, name, cur, target, span, last}: emit_* materials this building drives
var _spinners := {}  # Building -> Array of {node, name, cur, rate}: anim_* nodes this building turns
var _steams := {}  # Smelter -> Array[Dictionary]: pooled puff states (<= STEAM_MAX_PER_MACHINE each)
var _mailboxes: Array[Building] = []  # their flag shows unread mail
var _steam_mmi: MultiMeshInstance3D = null
var _steam_mm: MultiMesh = null
var _settlers := {}  # Settler -> {model, anim}
var _players := {}  # Player -> {model, picks, anim, motion, ghost}
var _floats := {}  # Player -> MeshInstance3D: the fishing float
var _buddies := {}  # Player -> Node3D: the buddy bot
var yard: ColonyYard  # the shared soil under all buildings
var _banner: Node3D = null  # procedural colony banner beside the crash pod (#245)
var _banner_cloth_mat: StandardMaterial3D = null


## With `frames` the props are made over several frames, for the loading screen.
func setup(p_world: World, p_terrain: TerrainView, frames: SceneTree = null) -> void:
	world = p_world
	terrain = p_terrain
	name = "StopgapViews"
	props = PropView.new()
	add_child(props)
	await props.setup(world, terrain, frames)
	drones = DroneView.new()
	add_child(drones)
	drones.setup(world, terrain)
	yard = ColonyYard.new()
	add_child(yard)
	yard.setup(world, terrain)
	for b: Building in world.buildings.values():
		_on_building_placed(b)
	world.colony.settler_added.connect(add_settler)
	world.colony.visitor_arrived.connect(add_settler)
	world.colony.settler_removed.connect(_remove_settler)
	for s in world.colony.settlers:
		add_settler(s)
	world.building_placed.connect(_on_building_placed)
	world.building_removed.connect(_on_building_removed)
	world.building_upgrading.connect(_on_building_removed)  # drop the old tier's model,
	world.building_upgraded.connect(_on_building_placed)  # then add the new one
	world.building_painted.connect(_on_building_painted)
	world.colony_identity_changed.connect(_refresh_colony_banner)
	_ranges = DroneRangeView.new()  # after the connects above, so it sees each new model
	add_child(_ranges)
	_ranges.setup(world, terrain, _buildings)


## Re-reads the camera scale once a frame. Nothing is re-checked while the zoom and yaw stay put, so a paused
## world keeps its tiers until the player zooms (#343).
func _follow_camera() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam != null and cam.projection == Camera3D.PROJECTION_ORTHOGONAL:
		set_view(Space.px_per_metre(cam), LodRule.view_forward(cam))


## Tells the views how big a metre of ground is on screen (`px_per_m`) and where the camera looks (`forward`),
## then moves every plant, rock and machine to the tier that size asks for. A no-op when the view barely changed.
func set_view(px_per_m: float, forward: Vector3) -> void:
	var turned := _view_fwd.angle_to(forward) > LodRule.MIN_VIEW_CHANGE
	var zoomed := absf(px_per_m - _view_ppm) > _view_ppm * LodRule.MIN_VIEW_CHANGE
	if not turned and not zoomed:
		return
	_view_ppm = px_per_m
	_view_fwd = forward
	props.set_view(px_per_m, forward)
	for b: Building in _building_lods.keys():
		if _buildings.has(b):
			_retier_building(b)


## True if the machine `b` currently shows its far model (for tests).
func is_far_building(b: Building) -> bool:
	return _building_lods.has(b) and _building_lods[b].is_far


## Visual heading can be diagonal even though interaction targets are on the four grid axes.
class PlayerMotion:
	var heading := Vector2.DOWN
	var last_facing := Vector2.ZERO
	var hold_left := 0.0
	var cadence := 1.0
	var swing := PickSwing.new()
	var carrying := false  # the pick is in both hands between swings

	func update(model: Node3D, ap: AnimationPlayer, velocity: Vector2, facing: Vector2, swinging: bool, delta: float, sitting := false) -> void:
		var speed := velocity.length()
		var walking := speed > MOVE_SPEED_MIN and not swinging and not sitting
		if walking:
			heading = velocity
		elif swinging or sitting or facing != last_facing:
			# Only a new interaction direction should override the last heading on release.
			heading = facing
		last_facing = facing
		model.rotation.y = StopgapViews._turn(model.rotation.y, heading, delta)
		if ap == null:
			return
		if swinging or sitting:
			hold_left = 0.0
			cadence = 1.0
		elif walking:
			hold_left = STOP_HOLD
			# The baked foot travels backwards at Player.SPEED. Match ground travel even with boots.
			cadence = maxf(MIN_CADENCE, speed / Player.SPEED)
		elif hold_left > 0.0:
			hold_left = maxf(0.0, hold_left - delta)
			cadence = move_toward(cadence, MIN_CADENCE, delta / STOP_HOLD)
		else:
			# speed_scale affects both clips. Restore breathing gradually as the walk fades.
			cadence = move_toward(cadence, 1.0, delta / STOP_BLEND)
		ap.speed_scale = cadence
		var clip := "mine" if swinging else ("sit" if sitting and ap.has_animation("sit") else ("walk" if walking or hold_left > 0.0 else "idle"))
		if carrying and clip in ["walk", "idle"]:
			clip += CARRY_SUFFIX
		if ap.current_animation != clip:
			var settling := clip.begins_with("idle") and ap.current_animation.begins_with("walk")
			ap.play(clip, STOP_BLEND if settling else CLIP_BLEND)
		if swinging and delta > 0.0:
			# The player advances the clip later this frame. This rate makes it arrive at the swing's phase.
			var length := ap.current_animation_length
			var gap := swing.phase * length - ap.current_animation_position
			ap.speed_scale = wrapf(gap, -length / 2.0, length / 2.0) / delta


static func _turn(yaw: float, heading: Vector2, delta: float) -> float:
	# Local +Z corresponds to logic +Y. Exponential easing keeps the same response across frame rates.
	return lerp_angle(yaw, atan2(heading.x, heading.y), 1.0 - exp(-FACE_TURN * delta))


func add_player(p: Player) -> void:
	var m := ModelLoader.instance("res://assets/models/characters/colonist.glb")
	ModelLoader.tint_colonist(m, p.suit_color, p.accent_color)
	m.name = "Colonist%d" % p.player_index
	var ap := _loop_from_idle(m)
	var skel := ModelLoader.find_skeleton(m)
	var picks: Array[MeshInstance3D] = []
	for mi in ModelLoader.mesh_instances(m):
		if mi.name.begins_with(PICK_PREFIX):
			picks.append(mi)
	add_child(m)
	var tool := _make_scanner_device()
	m.add_child(tool.root)
	add_xray(m, p.accent_color, 1.0)
	_players[p] = {"model": m, "picks": picks, "anim": ap, "skel": skel, "motion": PlayerMotion.new(),
		"scanner_tool": tool, "using_sit_pose": false}
	var ghost := BuildGhost.new()
	add_child(ghost)
	ghost.setup(p, world, terrain)
	_players[p].ghost = ghost
	var paste := PasteGhost.new()
	add_child(paste)
	paste.setup(p, world, terrain)
	_players[p].paste_ghost = paste
	var rover := RoverView.new()
	add_child(rover)
	rover.setup(p, terrain, m)
	_players[p].rover = rover


## Removes the model and build ghost of a player who left the run (local co-op).
func remove_player(p: Player) -> void:
	if not _players.has(p):
		return
	var v: Dictionary = _players[p]
	(v.model as Node).queue_free()
	(v.ghost as Node).queue_free()
	(v.paste_ghost as Node).queue_free()
	(v.rover as Node).queue_free()
	_players.erase(p)
	if _buddies.has(p):
		(_buddies[p] as Node3D).queue_free()
		_buddies.erase(p)


## Visitors keep their species when they move in. Residents are hidden indoors.
func add_settler(s: Settler) -> void:
	if _settlers.has(s):  # a visitor already stands in the yard when it moves in
		return
	var m := ModelLoader.instance(Characters.settler_model(s.settler_name))
	m.name = "Settler_%s" % s.settler_name
	var ap := _loop_from_idle(m)
	add_child(m)
	add_xray(m, s.accent_color, XRAY_SETTLER_STRENGTH)
	_settlers[s] = {"model": m, "anim": ap}


## Loops every clip of a colonist model and starts "idle". Returns its AnimationPlayer, or null.
func _loop_from_idle(model: Node) -> AnimationPlayer:
	var ap := ModelLoader.find_animation_player(model)
	if ap != null:
		for a in ap.get_animation_list():
			ap.get_animation(a).loop_mode = Animation.LOOP_LINEAR
		ap.play("idle")
	return ap


## Keeps a colonist readable behind tall machines: a see-through tinted silhouette drawn over the meshes
## only where something nearer covers them (xray_outline.gdshader). One shared-shader material per colonist.
static func add_xray(model: Node, color: Color, strength: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = XRAY_SHADER
	mat.set_shader_parameter("tint", color.lightened(0.35))
	mat.set_shader_parameter("strength", strength)
	mat.render_priority = 1
	for mi in ModelLoader.mesh_instances(model):
		if not mi.name.begins_with(PICK_PREFIX):
			mi.material_overlay = mat
	# Models only leave the tree to be deleted. Taking the overlay off first keeps the headless renderer from
	# logging 'Parameter "material" is null' for each tinted surface.
	model.tree_exiting.connect(func() -> void:
		for mi in ModelLoader.mesh_instances(model):
			mi.material_overlay = null)
	return mat


func _remove_settler(s: Settler) -> void:
	var v: Dictionary = _settlers.get(s, {})
	if not v.is_empty():
		(v.model as Node3D).queue_free()
	_settlers.erase(s)


func _sync_settlers(delta: float) -> void:
	for s: Settler in _settlers:
		if not is_instance_valid(s):
			continue
		var v: Dictionary = _settlers[s]
		var m: Node3D = v.model
		m.visible = not s.at_home
		if s.at_home:
			continue
		m.position = Space.to_3d(s.global_position, terrain.height_at_px(s.global_position))
		m.rotation.y = _turn(m.rotation.y, s.facing, delta)
		var ap: AnimationPlayer = v.anim
		if ap != null and _run_animation(ap):
			var clip := "walk" if s.moving else "idle"
			if ap.current_animation != clip:
				ap.play(clip, CLIP_BLEND)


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
	_register_building_lod(b, model, m)


## The model node of a building: the glTF at `model` ("" for the stand-ins), tinted and scaled, not yet in the tree.
func _make_building_model(b: Building, model: String) -> Node3D:
	var m: Node3D
	if b is Rover:
		m = RoverModel.new()  # its glTF model plus the headlight beams
	elif model != "":
		m = ModelLoader.instance(model)
	elif b.id == "wind_turbine":
		m = _make_turbine()  # no model yet (#238): a stand-in whose anim_rotor turns with the output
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
				"cur": init_k, "target": init_k, "span": 0.0, "last": -1.0})
	if not glows.is_empty():
		_glows[b] = glows
	var spinners: Array[Dictionary] = []
	for n in m.find_children(ANIM_PREFIX + "*", "Node3D", true, false):
		spinners.append({"node": n, "name": n.name, "cur": 0.0, "rate": 0.0})
	if not spinners.is_empty():
		_spinners[b] = spinners
	if b is Smelter:
		_steams[b] = []
		_ensure_steam_pool()


func _update_effects(delta: float) -> void:
	for b: Building in _mailboxes:
		if is_instance_valid(b):
			(b as Mailbox).sync_flag(_buildings[b] as Node3D)
	var dt := GameClock.scaled(delta)
	var lamp_boost := 1.0 + FOG_LAMP_BOOST * Weather.intensity_now("fog")
	# off screen nothing is animated: with hundreds of machines that was half the frame. They ease in when seen.
	var cam := get_viewport().get_camera_3d()
	var screen := get_viewport().get_visible_rect().grow(EFFECT_MARGIN)
	for b: Building in _glows:
		if not is_instance_valid(b) or not _in_view(b, cam, screen):
			continue
		for g: Dictionary in _glows[b]:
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
	for b: Building in _spinners:
		if not is_instance_valid(b) or not _in_view(b, cam, screen):
			continue
		for sp: Dictionary in _spinners[b]:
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
	_update_steam(dt)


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
	var root := Node3D.new()
	root.name = "ColonyBanner"
	var base_mesh := CylinderMesh.new()
	base_mesh.top_radius = 0.22
	base_mesh.bottom_radius = 0.28
	base_mesh.height = 0.14
	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = BANNER_BASE_COLOR
	base_mat.roughness = 0.72
	var base := MeshInstance3D.new()
	base.mesh = base_mesh
	base.material_override = base_mat
	base.position = Vector3(0.0, 0.07, 0.0)
	root.add_child(base)

	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = BANNER_POLE_R * 0.85
	pole_mesh.bottom_radius = BANNER_POLE_R
	pole_mesh.height = BANNER_POLE_H
	var metal_mat := StandardMaterial3D.new()
	metal_mat.albedo_color = BANNER_METAL_COLOR
	metal_mat.metallic = 0.65
	metal_mat.roughness = 0.35
	var pole := MeshInstance3D.new()
	pole.mesh = pole_mesh
	pole.material_override = metal_mat
	pole.position = Vector3(0.0, BANNER_POLE_H * 0.5, 0.0)
	root.add_child(pole)

	var bar_mesh := CylinderMesh.new()
	bar_mesh.top_radius = BANNER_POLE_R * 0.65
	bar_mesh.bottom_radius = BANNER_POLE_R * 0.65
	bar_mesh.height = BANNER_CLOTH_SIZE.x + 0.18
	var bar := MeshInstance3D.new()
	bar.mesh = bar_mesh
	bar.material_override = metal_mat
	bar.position = Vector3(0.0, BANNER_POLE_H - 0.12, 0.0)
	bar.rotation.z = PI * 0.5
	root.add_child(bar)

	var finial_mesh := SphereMesh.new()
	finial_mesh.radius = BANNER_POLE_R * 1.5
	finial_mesh.height = BANNER_POLE_R * 3.0
	var finial := MeshInstance3D.new()
	finial.mesh = finial_mesh
	finial.material_override = metal_mat
	finial.position = Vector3(0.0, BANNER_POLE_H + BANNER_POLE_R, 0.0)
	root.add_child(finial)

	var cloth_mesh := QuadMesh.new()
	cloth_mesh.size = BANNER_CLOTH_SIZE
	var cloth_mat := StandardMaterial3D.new()
	cloth_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	cloth_mat.roughness = 0.82
	var flag_tex := ColonyIdentity.make_flag_texture(world.colony_emblem, world.colony_palette)
	cloth_mat.albedo_texture = flag_tex
	cloth_mat.emission_enabled = true
	cloth_mat.emission_texture = flag_tex
	cloth_mat.emission_energy_multiplier = 0.35
	var cloth := MeshInstance3D.new()
	cloth.name = "FlagCloth"
	cloth.mesh = cloth_mesh
	cloth.material_override = cloth_mat
	cloth.position = Vector3(0.0, BANNER_POLE_H - 0.12 - BANNER_CLOTH_SIZE.y * 0.5, 0.06)
	root.add_child(cloth)

	var pos_px := pod.global_position + BANNER_OFFSET_PX
	var ground_y := terrain.height_at_px(pos_px)
	root.position = Space.to_3d(pos_px, ground_y)
	add_child(root)
	_banner = root
	_banner_cloth_mat = cloth_mat


func _refresh_colony_banner() -> void:
	if _banner_cloth_mat != null and world != null:
		var flag_tex := ColonyIdentity.make_flag_texture(world.colony_emblem, world.colony_palette)
		_banner_cloth_mat.albedo_texture = flag_tex
		_banner_cloth_mat.emission_texture = flag_tex


func _remove_colony_banner() -> void:
	if _banner != null and is_instance_valid(_banner):
		_banner.queue_free()
	_banner = null
	_banner_cloth_mat = null


func _process(delta: float) -> void:
	_follow_camera()
	var turn_delta := 0.0 if GameClock.is_paused() else delta  # models stop turning mid-way on pause
	_sync_players(turn_delta)
	_sync_settlers(turn_delta)
	_update_effects(delta)


## Applies a procedural seated pose directly onto `skel` when no "sit" clip is present on colonist.glb.
## `pose_kind` is "chair" (bench) or "ground" (bonfire); `pelvis_y` is height (m) above the ground pivot.
static func apply_sit_pose(skel: Skeleton3D, pose_kind: String, pelvis_y: float) -> void:
	if skel == null:
		return
	var is_ground := pose_kind == "ground"
	var chest_pitch := SIT_GROUND_CHEST_PITCH if is_ground else SIT_CHAIR_CHEST_PITCH
	var head_pitch := SIT_GROUND_HEAD_PITCH if is_ground else SIT_CHAIR_HEAD_PITCH
	var thigh_pitch := SIT_GROUND_THIGH_PITCH if is_ground else SIT_CHAIR_THIGH_PITCH
	var shin_pitch_rel := SIT_GROUND_SHIN_PITCH_REL if is_ground else SIT_CHAIR_SHIN_PITCH_REL
	var boot_pitch_rel := -(thigh_pitch + shin_pitch_rel)  # keep boot soles horizontal
	var arm_pitch := SIT_GROUND_ARM_PITCH if is_ground else SIT_CHAIR_ARM_PITCH
	var elbow_pitch_rel := SIT_GROUND_ELBOW_PITCH_REL if is_ground else SIT_CHAIR_ELBOW_PITCH_REL
	var pelvis_idx := skel.find_bone("anim_pelvis")
	if pelvis_idx >= 0:
		skel.set_bone_pose_position(pelvis_idx, Vector3(0.0, pelvis_y - Decor.COLONIST_PELVIS_REST_Y, 0.0))
		skel.set_bone_pose_rotation(pelvis_idx, skel.get_bone_rest(pelvis_idx).basis.get_rotation_quaternion())
	var rots := {
		"anim_chest": Quaternion(Vector3.RIGHT, chest_pitch),
		"anim_head": Quaternion(Vector3.RIGHT, head_pitch),
		"anim_thigh_l": Quaternion(Vector3.RIGHT, thigh_pitch),
		"anim_thigh_r": Quaternion(Vector3.RIGHT, thigh_pitch),
		"anim_shin_l": Quaternion(Vector3.RIGHT, shin_pitch_rel),
		"anim_shin_r": Quaternion(Vector3.RIGHT, shin_pitch_rel),
		"anim_boot_l": Quaternion(Vector3.RIGHT, boot_pitch_rel),
		"anim_boot_r": Quaternion(Vector3.RIGHT, boot_pitch_rel),
		"anim_arm_l": Quaternion(Vector3.RIGHT, arm_pitch),
		"anim_arm_r": Quaternion(Vector3.RIGHT, arm_pitch),
		"anim_sleeve_l": Quaternion(Vector3.RIGHT, elbow_pitch_rel),
		"anim_sleeve_r": Quaternion(Vector3.RIGHT, elbow_pitch_rel),
		"anim_glove_l": Quaternion.IDENTITY,
		"anim_glove_r": Quaternion.IDENTITY,
	}
	for bone_name: String in rots:
		var idx := skel.find_bone(bone_name)
		if idx >= 0:
			skel.set_bone_pose_rotation(idx, rots[bone_name] as Quaternion)


func _sync_players(delta: float) -> void:
	for p: Player in _players:
		if not is_instance_valid(p):
			continue
		var v: Dictionary = _players[p]
		_sync_float(p)
		_sync_buddy(p)
		var m: Node3D = v.model
		var ap: AnimationPlayer = v.anim
		var skel: Skeleton3D = v.skel
		var motion: PlayerMotion = v.motion
		var sitting := p.is_sitting()
		var seat_b: Building = p.sitting_on if sitting else null
		var seat: Dictionary = {}
		if seat_b != null and Decor.is_seat_id(seat_b.id):
			seat = Decor.seat_world_transform(seat_b.id, Space.to_3d(seat_b.global_position, 0.0), seat_b.rot, 0.0)
		var has_sit_clip := ap != null and ap.has_animation("sit")
		var use_sit_clip := has_sit_clip and not seat.is_empty() and bool(seat.get("use_sit_clip", false))
		if sitting and not seat.is_empty():
			var seat_pos: Vector3 = seat["clip_position"] if use_sit_clip else seat["position"]
			var ground_y := terrain.height_at_px(Space.to_2d(seat_pos)) if bool(seat["ground_at_seat"]) \
				else terrain.height_at_px(seat_b.global_position)
			var seat_yaw: float = float(seat["yaw"])
			var seat_facing: Vector2 = seat["facing_2d"]
			motion.heading = seat_facing
			motion.last_facing = p.facing
			m.rotation.y = seat_yaw
			if not use_sit_clip:
				m.position = Vector3(seat_pos.x, ground_y, seat_pos.z)
				if ap != null:
					ap.active = false
				v["using_sit_pose"] = true
				for mi: MeshInstance3D in v.picks:
					mi.visible = false
				_sync_scanner_tool(p, v.scanner_tool, false)
				apply_sit_pose(skel, str(seat["pose"]), float(seat["pelvis_y"]))
				continue
			m.position = Vector3(seat_pos.x, ground_y + float(seat["clip_height_offset"]), seat_pos.z)
			if bool(v["using_sit_pose"]):
				v["using_sit_pose"] = false
				if ap != null:
					ap.active = true
		else:
			if bool(v["using_sit_pose"]):
				v["using_sit_pose"] = false
				if skel != null:
					var pelvis_idx := skel.find_bone("anim_pelvis")
					if pelvis_idx >= 0:
						skel.set_bone_pose_position(pelvis_idx, skel.get_bone_rest(pelvis_idx).origin)
				if ap != null:
					ap.active = true
					ap.play("idle", CLIP_BLEND)
			m.position = Space.to_3d(p.global_position, terrain.height_at_px(p.global_position))
		if ap != null and not _run_animation(ap):
			continue  # paused: the pose and the pick stay as they are
		_sync_swing(p, motion.swing, delta)
		var swinging := motion.swing.is_active()
		motion.carrying = _carries_pick(p)
		for mi: MeshInstance3D in v.picks:
			mi.visible = swinging or motion.carrying
		_sync_scanner_tool(p, v.scanner_tool, swinging)
		motion.update(m, ap, p.velocity, p.facing, swinging, delta, sitting)


## Keeps the pick in step with the hit under way, or lets the last one play out.
func _sync_swing(p: Player, swing: PickSwing, delta: float) -> void:
	if p.is_swinging():
		var hit_seconds := p.hit_time(world.deposit_at(p.target_cell).type) / GameClock.speed()
		swing.follow(swing.predict(delta / hit_seconds) if world.mirror_mode else p.mine_progress, hit_seconds)
	elif p.velocity.length() > MOVE_SPEED_MIN or p.is_sitting():
		swing.stop()
	else:
		swing.release(delta)


## True when the pick is in the hands between swings: nothing else needs them.
static func _carries_pick(p: Player) -> bool:
	return p.gear.has(Player.CHOP_TOOL) and p.inventory.count(Scanner.ITEM) == 0 \
		and not p.is_sitting() and not p.is_sleeping() and not p.fishing.is_active()


## Freezes `ap` while the game is paused. True while it runs, so the caller may switch clips.
func _run_animation(ap: AnimationPlayer) -> bool:
	var paused := GameClock.is_paused()
	ap.speed_scale = 0.0 if paused else 1.0
	return not paused


## A hovering stand-in for the player's buddy bot: it bobs, bounces for a goal and shivers in a storm.
func _sync_buddy(p: Player) -> void:
	if p.buddy == null:
		if _buddies.has(p):
			(_buddies[p] as Node3D).queue_free()
			_buddies.erase(p)
		return
	if not _buddies.has(p):
		_buddies[p] = _make_buddy()
	var node: Node3D = _buddies[p]
	var bot := p.buddy
	var seconds := GameClock.anim_time  # holds still on pause, like the fishing float
	var excite := BUDDY_HAPPY_BOB if bot.reaction() == "goal" else 1.0
	var bob := sin(seconds * BUDDY_BOB_RATE * excite) * BUDDY_BOB_M * excite
	var shake := sin(seconds * BUDDY_SHIVER_RATE) * BUDDY_SHIVER_M if bot.reaction() == "storm" else 0.0
	var px := bot.global_position
	node.position = Space.to_3d(px, terrain.height_at_px(px) + BUDDY_ALT_M + bob) + Vector3(shake, 0, 0)
	if bot.velocity.length() > MOVE_SPEED_MIN:
		node.rotation.y = atan2(bot.velocity.x, bot.velocity.y)


## A round body with one eye on its +Z face (the front).
func _make_buddy() -> Node3D:
	var root := Node3D.new()
	root.name = "BuddyBot"
	root.add_child(ModelLoader.ball(BUDDY_R_M, BUDDY_BODY))
	var eye := ModelLoader.ball(BUDDY_EYE_R_M, BUDDY_EYE)
	eye.position.z = BUDDY_R_M
	root.add_child(eye)
	add_child(root)
	return root


## The float of a player's fishing line: it bobs on the water, and dips under on a bite.
func _sync_float(p: Player) -> void:
	if not _floats.has(p):
		_floats[p] = _make_float()
	var node: MeshInstance3D = _floats[p]
	node.visible = p.fishing.is_active()
	if not node.visible:
		return
	var px := world.center_of(p.fishing.cell)
	var bob := sin(GameClock.anim_time * FLOAT_BOB_RATE) * FLOAT_BOB_M
	var offset := -FLOAT_DIP_M if p.fishing.has_bite() else bob
	node.position = Space.to_3d(px, maxf(terrain.height_at_px(px), 0.0) + FLOAT_Y_M + offset)


func _make_float() -> MeshInstance3D:
	var node := ModelLoader.ball(FLOAT_R_M, FLOAT_COLOR)
	node.name = "FishingFloat"
	add_child(node)
	return node


## Stand-in wind turbine: a grey tower with a three-blade rotor on an `anim_rotor` node, so `_collect_effects`
## finds it and `spin_speed` turns it like any model.
func _make_turbine() -> Node3D:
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


## Stopgap handheld scanner device until the Codex set A model lands: slate housing, glowing sonar screen,
## twin sensor prongs and a front lens ring that shifts to crystal blue once upgraded with a focus lens.
func _make_scanner_device() -> Dictionary:
	var root := Node3D.new()
	root.name = "StopgapScanner"
	root.position = SCANNER_POS
	root.rotation.x = SCANNER_TILT
	root.visible = false
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = SCANNER_BODY_COLOR
	body_mat.roughness = SCANNER_BODY_ROUGHNESS
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = SCANNER_BODY_SIZE
	body.mesh = bm
	body.material_override = body_mat
	root.add_child(body)

	var screen_mat := StandardMaterial3D.new()
	screen_mat.albedo_color = SCANNER_SCREEN_COLOR
	screen_mat.emission_enabled = true
	screen_mat.emission = SCANNER_SCREEN_COLOR
	screen_mat.emission_energy_multiplier = SCANNER_EMIT_IDLE
	var screen := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = SCANNER_SCREEN_SIZE
	screen.mesh = sm
	screen.position = SCANNER_SCREEN_OFFSET
	screen.material_override = screen_mat
	root.add_child(screen)

	var lens_mat := StandardMaterial3D.new()
	lens_mat.albedo_color = SCANNER_SCREEN_COLOR
	lens_mat.emission_enabled = true
	lens_mat.emission = SCANNER_SCREEN_COLOR
	lens_mat.emission_energy_multiplier = SCANNER_LENS_EMIT_BASE
	var lens := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = SCANNER_LENS_R_M
	cm.bottom_radius = SCANNER_LENS_R_M
	cm.height = SCANNER_LENS_H_M
	lens.mesh = cm
	lens.rotation.x = PI * 0.5
	lens.position = SCANNER_LENS_OFFSET
	lens.material_override = lens_mat
	root.add_child(lens)

	for side in [-1.0, 1.0]:
		var prong := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = SCANNER_PRONG_SIZE
		prong.mesh = pm
		prong.position = Vector3(side * SCANNER_PRONG_OFFSET.x, SCANNER_PRONG_OFFSET.y, SCANNER_PRONG_OFFSET.z)
		prong.rotation.y = -side * SCANNER_PRONG_YAW
		prong.material_override = body_mat
		root.add_child(prong)
	return {"root": root, "screen_mat": screen_mat, "lens_mat": lens_mat}


func _sync_scanner_tool(p: Player, tool: Dictionary, swinging: bool) -> void:
	var root: Node3D = tool.root
	var held := p.inventory.count(Scanner.ITEM) > 0 and not swinging and not p.fishing.is_active()
	root.visible = held
	if not held:
		return
	var active := p.scanner.is_ring_active()
	var screen_mat: StandardMaterial3D = tool.screen_mat
	screen_mat.emission_energy_multiplier = SCANNER_EMIT_ACTIVE if active else SCANNER_EMIT_IDLE
	var lens_col := SCANNER_LENS_COLOR if p.scanner.upgraded else SCANNER_SCREEN_COLOR
	var lens_mat: StandardMaterial3D = tool.lens_mat
	lens_mat.albedo_color = lens_col
	lens_mat.emission = lens_col
	lens_mat.emission_energy_multiplier = SCANNER_LENS_EMIT_ACTIVE if active else (SCANNER_LENS_EMIT_UPGRADED if p.scanner.upgraded else SCANNER_LENS_EMIT_BASE)
