class_name StopgapViews
extends Node3D
## The colonists as glTF models, with the PropView, DroneView and BuildingView of the same world.
## Everything here reads the 2D logic and never changes it. Being split into permanent views piece by piece (#525).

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

var world: World
var terrain: TerrainView
var props: PropView
var drones: DroneView
var buildings: BuildingView
var _view_ppm := 0.0  # screen pixels per metre of ground, 0 until a camera was seen (every model stays near)
var _view_fwd := Vector3.FORWARD  # ground direction the camera looks along
var _settlers := {}  # Settler -> {model, anim}
var _players := {}  # Player -> {model, picks, anim, motion, ghost}
var _floats := {}  # Player -> MeshInstance3D: the fishing float
var _buddies := {}  # Player -> Node3D: the buddy bot
var yard: ColonyYard  # the shared soil under all buildings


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
	buildings = BuildingView.new()
	add_child(buildings)
	buildings.setup(world, terrain)
	world.colony.settler_added.connect(add_settler)
	world.colony.visitor_arrived.connect(add_settler)
	world.colony.settler_removed.connect(_remove_settler)
	for s in world.colony.settlers:
		add_settler(s)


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
	buildings.set_view(px_per_m, forward)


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
			cadence = maxf(MIN_CADENCE, speed / Tuning.SETTINGS.walk_speed.default)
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
	ghost.models = buildings
	_players[p].ghost = ghost
	var paste := PasteGhost.new()
	add_child(paste)
	paste.setup(p, world, terrain)
	_players[p].paste_ghost = paste
	var rover := RoverView.new()
	add_child(rover)
	rover.setup(p, terrain, m)
	_players[p].rover = rover


## Removes the model and build ghost of a player who left the run.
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


func _process(delta: float) -> void:
	_follow_camera()
	var turn_delta := 0.0 if GameClock.is_paused() else delta  # models stop turning mid-way on pause
	_sync_players(turn_delta)
	_sync_settlers(turn_delta)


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
