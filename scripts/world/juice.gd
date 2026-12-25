class_name Juice
extends Node3D
## Mining and pickup feedback: a hit sound and a camera nudge for hits by this screen's player, one
## pooled MultiMesh of deposit-tinted 3D chunks with a 0.8 s gravity arc, batched 3D pickup
## nuggets with soft ground shadows, a rising pickup chime, and "+N Item" floating numbers that merge within 0.5 s and fade in 1.0 s. Respects pause.

const CHUNK_MIN := 6  # minimum chunks emitted per mining hit
const CHUNK_MAX := 10  # maximum chunks emitted per mining hit
const CHUNK_LIFETIME := 0.8  # game seconds before a thrown chunk disappears
const CHUNK_POOL := 160  # fixed MultiMesh capacity for active chunks (zero per-chunk nodes)
const CHUNK_GRAVITY_M := 12.5  # m/s^2 downward gravity on thrown chunks
const CHUNK_SPEED_H := Vector2(1.2, 2.5)  # horizontal launch speed range (m/s)
const CHUNK_SPEED_Y := Vector2(2.8, 4.4)  # upward launch speed range (m/s)
const CHUNK_SPAWN_Y := 0.38  # spawn height (m) above terrain where chunks burst from a deposit
const CHUNK_SCATTER_M := 0.14  # horizontal scatter radius (m) at spawn
const CHUNK_SIZE_M := Vector2(0.09, 0.15)  # chunk radius range (m)
const CHUNK_SHRINK_START := 0.68  # fraction of CHUNK_LIFETIME where smooth shrink-out begins
const CHUNK_SPIN_MAX := 10.0  # maximum tumble speed (rad/s)
const CHUNK_BOUNCE := 0.28  # vertical bounce factor when a chunk hits the ground
const CHUNK_MIN_CHANNEL := 0.07  # floor per RGB channel so dark coal chunks never look pure black

const PICKUP_POOL_INIT := 128  # initial MultiMesh capacity for 3D pickups (grows only if exceeded)
const PICKUP_RADIUS_M := 0.17  # 3D nugget radius (m)
const PICKUP_BASE_Y := 0.15  # ground clearance (m) to the nugget centre when resting
const PICKUP_BOB_AMP := 0.035  # gentle idle bob amplitude (m)
const PICKUP_BOB_HZ := 3.8  # idle bob frequency (rad/s)
const PICKUP_SPIN_RAD := 1.8  # slow rotation speed (rad/s)
const PICKUP_MAGNET_LIFT_M := 0.24  # extra height (m) as a magnetised item zips to the colonist
const SHADOW_RADIUS_M := 0.18  # contact shadow disc radius (m) on the terrain
const SHADOW_LIFT_M := 0.02  # height (m) above terrain to prevent z-fighting
const SHADOW_ALPHA := 0.30  # base opacity of a grounded pickup shadow

const MERGE_WINDOW := 0.5  # game seconds within which same-item pickups merge into one label
const FLOAT_LIFETIME := 1.0  # game seconds for a floating "+N Item" label to rise and fade
const FLOAT_FADE_START := 0.52  # fraction of FLOAT_LIFETIME after which alpha fades to 0
const FLOAT_HEAD_M := 2.2  # world height (m) above terrain where floating numbers start
const FLOAT_RISE_PX := 34.0  # upward screen drift (px) over FLOAT_LIFETIME
const FLOAT_STACK_PX := 32.0  # vertical spacing (px) between simultaneous distinct item labels
const FLOAT_FONT := 16  # label font size (px)
const FLOAT_PAD := Vector2(10.0, 4.0)  # horizontal/vertical pill padding (px)
const FLOAT_ICON_PX := 22.0  # material icon side inside the floating pill (px)
const FLOAT_ICON_GAP := 5.0  # px between the amount, the icon and the name
const TIME_EPS := 1.0e-5  # tolerance so exact 0.8 s / 1.0 s steps finish cleanly

var world: World
var terrain: TerrainView
var chime: PickupChime
var hit_sound: HitSound
var camera: CameraRig  # set by main.gd; knows this screen's player

var _chunk_mmi: MultiMeshInstance3D
var _chunk_mm: MultiMesh
var _chunk_active := 0
var _chunk_pos := PackedVector3Array()
var _chunk_vel := PackedVector3Array()
var _chunk_axis := PackedVector3Array()
var _chunk_age := PackedFloat32Array()
var _chunk_size := PackedFloat32Array()
var _chunk_angle := PackedFloat32Array()
var _chunk_spin := PackedFloat32Array()
var _chunk_ground := PackedFloat32Array()
var _chunk_color := PackedColorArray()

var _pickup_mmi: MultiMeshInstance3D
var _pickup_mm: MultiMesh
var _shadow_mmi: MultiMeshInstance3D
var _shadow_mm: MultiMesh

var _floats: Array[Dictionary] = []  # {player, item_id, count, text, age, since_merge, pos_px, pop}
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	name = "Juice"
	_rng.randomize()
	_alloc_chunk_buffers()
	_build_chunk_multimesh()
	_build_pickup_multimeshes()
	chime = PickupChime.new()
	chime.name = "PickupChime"
	add_child(chime)
	hit_sound = HitSound.new()
	hit_sound.name = "HitSound"
	add_child(hit_sound)


## Connects mining and pickup signals from `p_world` and uses `p_terrain` for 3D ground heights.
func setup(p_world: World, p_terrain: TerrainView) -> void:
	world = p_world
	terrain = p_terrain
	if world != null:
		world.deposit_struck.connect(_on_deposit_struck)
		world.item_picked_up.connect(_on_item_picked_up)


func _process(delta: float) -> void:
	if not GameClock.menu_freezes_world():
		step(GameClock.scaled(delta))
	_sync_pickups()


## Advances active chunks and floating labels by `dt` game seconds.
func step(dt: float) -> void:
	if dt <= 0.0:
		return
	_step_chunks(dt)
	_step_floats(dt)


## Number of mining chunks currently flying in the pooled MultiMesh.
func active_chunk_count() -> int:
	return _chunk_active


## Position (3D metres) of active chunk `index` (for tests).
func chunk_position_at(index: int) -> Vector3:
	return _chunk_pos[index] if index >= 0 and index < _chunk_active else Vector3.ZERO


## Number of active floating "+N Item" labels currently visible.
func floating_count() -> int:
	return _floats.size()


## Text of active floating label `index` (for tests).
func floating_text(index: int) -> String:
	return str(_floats[index].text) if index >= 0 and index < _floats.size() else ""


## Snapshot of active floating label dictionaries (for tests and HUD).
func floating_labels() -> Array[Dictionary]:
	return _floats


## Emits 6..10 (or `forced_count` when >= 0) deposit-coloured 3D chunks from `pos_px`. Returns count emitted.
func emit_chunks(pos_px: Vector2, deposit_color: Color, forced_count := -1) -> int:
	var n := _rng.randi_range(CHUNK_MIN, CHUNK_MAX) if forced_count < 0 else forced_count
	if n <= 0:
		return 0
	var ground_y := terrain.height_at_px(pos_px) if terrain != null else 0.0
	var origin := Space.to_3d(pos_px, ground_y + CHUNK_SPAWN_Y)
	var yaw0 := _rng.randf() * TAU
	for i in n:
		var slot: int
		if _chunk_active < CHUNK_POOL:
			slot = _chunk_active
			_chunk_active += 1
		else:
			slot = _oldest_chunk_slot()
		var yaw := yaw0 + TAU * (float(i) + _rng.randf_range(-0.35, 0.35)) / float(maxi(n, 1))
		var h_speed := _rng.randf_range(CHUNK_SPEED_H.x, CHUNK_SPEED_H.y)
		var v_speed := _rng.randf_range(CHUNK_SPEED_Y.x, CHUNK_SPEED_Y.y)
		var dir := Vector3(cos(yaw), 0.0, sin(yaw))
		_chunk_pos[slot] = origin + dir * _rng.randf_range(0.03, CHUNK_SCATTER_M)
		_chunk_vel[slot] = dir * h_speed + Vector3(0.0, v_speed, 0.0)
		var axis := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0))
		_chunk_axis[slot] = axis.normalized() if axis.length_squared() > 0.001 else Vector3.UP
		_chunk_age[slot] = 0.0
		_chunk_size[slot] = _rng.randf_range(CHUNK_SIZE_M.x, CHUNK_SIZE_M.y)
		_chunk_angle[slot] = _rng.randf() * TAU
		_chunk_spin[slot] = _rng.randf_range(-CHUNK_SPIN_MAX, CHUNK_SPIN_MAX)
		_chunk_ground[slot] = ground_y
		_chunk_color[slot] = _tint_chunk(deposit_color)
	_upload_chunks()
	return n


## Records an item pickup: plays the rising chime and adds or merges a "+N Item" floating label.
func record_pickup(item_id: String, count := 1, player: Player = null, play_sound := true) -> void:
	if play_sound and chime != null:
		for i in maxi(count, 1):
			chime.play_pickup()
	if not GameSettings.floating_numbers:
		return
	var anchor_px := player.global_position if player != null else Vector2.ZERO
	for i in range(_floats.size() - 1, -1, -1):
		var f: Dictionary = _floats[i]
		if f.player == player and str(f.item_id) == item_id and float(f.since_merge) <= MERGE_WINDOW + TIME_EPS:
			var merged := int(f.count) + count
			f.count = merged
			f.text = "+%d %s" % [merged, Items.item_name(item_id)]
			f.since_merge = 0.0
			f.age = 0.0
			f.pop = 1.0
			if player != null:
				f.pos_px = anchor_px
			return
	_floats.append({
		"player": player,
		"item_id": item_id,
		"count": count,
		"text": "+%d %s" % [count, Items.item_name(item_id)],
		"age": 0.0,
		"since_merge": 0.0,
		"pos_px": anchor_px,
		"pop": 1.0,
	})


## A floating label's pieces: the icon sits between the amount and the name, "+4 [icon] Iron plate".
static func label_parts(item_id: String, count: int) -> Dictionary:
	return {"lead": "+%d" % count, "icon": item_id, "text": Items.item_name(item_id)}


## Draws all active "+N Item" floating labels onto the HUD overlay canvas.
func draw_floating(canvas: Control, cam: Camera3D, icons: ModelIcons) -> void:
	if not GameSettings.floating_numbers or _floats.is_empty() or cam == null:
		return
	var font := MenuTheme.font(2, 0.25)
	var per_player := {}
	for i in range(_floats.size() - 1, -1, -1):
		var f: Dictionary = _floats[i]
		var px: Vector2 = f.pos_px
		var p: Variant = f.player
		if p != null and is_instance_valid(p):
			px = (p as Player).global_position
		var key: Variant = p if (p != null and is_instance_valid(p)) else "world"
		var stack_idx: int = int(per_player.get(key, 0))
		per_player[key] = stack_idx + 1
		var ground_y := terrain.height_at_px(px) if terrain != null else 0.0
		var world_pt := Space.to_3d(px, ground_y + FLOAT_HEAD_M)
		if cam.is_position_behind(world_pt):
			continue
		var t := clampf(float(f.age) / FLOAT_LIFETIME, 0.0, 1.0)
		var alpha := 1.0
		if t > FLOAT_FADE_START:
			alpha = clampf((1.0 - t) / (1.0 - FLOAT_FADE_START), 0.0, 1.0)
		var ease_rise := 1.0 - pow(1.0 - t, 2.0)
		var scale_pop := 1.0 + 0.16 * float(f.pop)
		var font_sz := roundi(float(FLOAT_FONT) * scale_pop)
		var parts := label_parts(str(f.item_id), int(f.count))
		var text: String = parts.text
		var item_col := Items.item_color(str(f.item_id)).lightened(0.12)
		var text_sz := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz)
		var lead_w := font.get_string_size(parts.lead, HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz).x + FLOAT_ICON_GAP
		var icon_space := FLOAT_ICON_PX + FLOAT_ICON_GAP
		var box_w := lead_w + icon_space + text_sz.x + FLOAT_PAD.x * 2.0
		var box_h := maxf(maxf(text_sz.y, float(font_sz)), FLOAT_ICON_PX) + FLOAT_PAD.y * 2.0
		var screen_pt := cam.unproject_position(world_pt)
		screen_pt.y -= ease_rise * FLOAT_RISE_PX + float(stack_idx) * FLOAT_STACK_PX
		var rect := Rect2(Vector2(screen_pt.x - box_w * 0.5, screen_pt.y - box_h), Vector2(box_w, box_h))
		var radius := box_h * 0.5
		MenuTheme.draw_gradient_box(canvas, rect, radius,
			Color(0.04, 0.07, 0.10, 0.62 * alpha), Color(0.07, 0.11, 0.15, 0.68 * alpha))
		MenuTheme.draw_rounded_outline(canvas, rect, radius, Color(item_col, 0.55 * alpha), 1.0)
		var text_col := Color(1.0, 0.96, 0.82, alpha) if int(f.count) > 1 else Color(0.96, 0.99, 1.0, alpha)
		var baseline := rect.get_center().y + float(font_sz) * 0.35
		var lead_at := Vector2(rect.position.x + FLOAT_PAD.x, baseline)
		var icon_at := Vector2(lead_at.x + lead_w, rect.get_center().y - FLOAT_ICON_PX * 0.5)
		canvas.draw_texture_rect(icons.icon_for(parts.icon), Rect2(icon_at, Vector2.ONE * FLOAT_ICON_PX), false, Color(1.0, 1.0, 1.0, alpha))
		for piece: Array in [[parts.lead, lead_at], [text, Vector2(icon_at.x + icon_space, baseline)]]:
			canvas.draw_string_outline(font, piece[1], piece[0], HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz, 4, Color(0.02, 0.04, 0.06, 0.85 * alpha))
			canvas.draw_string(font, piece[1], piece[0], HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz, text_col)


func _on_deposit_struck(cell: Vector2i, item_id: String) -> void:
	if world == null:
		return
	var dep := world.deposit_at(cell)
	var col := Items.item_color(item_id)
	var dep_type := ""
	if not dep.is_empty():
		dep_type = dep.type
		if Items.DEPOSITS.has(dep_type):
			col = Items.DEPOSITS[dep_type].color
	var info := world.sprite_info(cell)
	var jitter: Vector2 = info.get("jitter", Vector2.ZERO)
	emit_chunks(world.center_of(cell) + jitter, col)
	var miner := _screen_player_facing(cell)
	if miner != null:
		hit_sound.play_hit(dep_type, miner.hit_time(dep_type) if Items.DEPOSITS.has(dep_type) else 0.0)
		camera.nudge(world.center_of(cell) - miner.global_position)


## This screen's player if they face `cell`, else null: hits by a friend elsewhere on the map are not felt here.
func _screen_player_facing(cell: Vector2i) -> Player:
	if camera != null and is_instance_valid(camera.player) and camera.player.target_cell == cell:
		return camera.player
	return null


func _on_item_picked_up(player: Player, item_id: String, count: int) -> void:
	record_pickup(item_id, count, player, true)


func _tint_chunk(base: Color) -> Color:
	var shift := _rng.randf_range(-0.08, 0.18)
	var c := base.lightened(shift) if shift >= 0.0 else base.darkened(-shift)
	return Color(maxf(c.r, CHUNK_MIN_CHANNEL), maxf(c.g, CHUNK_MIN_CHANNEL), maxf(c.b, CHUNK_MIN_CHANNEL), 1.0)


func _oldest_chunk_slot() -> int:
	var best := 0
	var best_age := -1.0
	for i in _chunk_active:
		if _chunk_age[i] > best_age:
			best_age = _chunk_age[i]
			best = i
	return best


func _step_chunks(dt: float) -> void:
	if _chunk_active == 0:
		return
	var i := 0
	while i < _chunk_active:
		var next_age := _chunk_age[i] + dt
		if next_age >= CHUNK_LIFETIME - TIME_EPS:
			var last := _chunk_active - 1
			if i != last:
				_chunk_pos[i] = _chunk_pos[last]
				_chunk_vel[i] = _chunk_vel[last]
				_chunk_axis[i] = _chunk_axis[last]
				_chunk_age[i] = _chunk_age[last]
				_chunk_size[i] = _chunk_size[last]
				_chunk_angle[i] = _chunk_angle[last]
				_chunk_spin[i] = _chunk_spin[last]
				_chunk_ground[i] = _chunk_ground[last]
				_chunk_color[i] = _chunk_color[last]
			_chunk_active -= 1
			continue
		_chunk_age[i] = next_age
		var vel := _chunk_vel[i]
		vel.y -= CHUNK_GRAVITY_M * dt
		var pos := _chunk_pos[i] + vel * dt
		var floor_y := _chunk_ground[i] + _chunk_size[i] * 0.45
		if pos.y < floor_y:
			pos.y = floor_y
			vel.y = absf(vel.y) * CHUNK_BOUNCE
			vel.x *= 0.72
			vel.z *= 0.72
		_chunk_pos[i] = pos
		_chunk_vel[i] = vel
		_chunk_angle[i] += _chunk_spin[i] * dt
		i += 1
	_upload_chunks()


func _upload_chunks() -> void:
	_chunk_mm.visible_instance_count = _chunk_active
	_chunk_mmi.visible = _chunk_active > 0
	for i in _chunk_active:
		var t := _chunk_age[i] / CHUNK_LIFETIME
		var shrink := 1.0 if t < CHUNK_SHRINK_START else maxf(0.02, 1.0 - (t - CHUNK_SHRINK_START) / (1.0 - CHUNK_SHRINK_START))
		var s := _chunk_size[i] * shrink
		var basis := Basis(_chunk_axis[i], _chunk_angle[i]).scaled(Vector3(s, s * 0.78, s * 0.92))
		_chunk_mm.set_instance_transform(i, Transform3D(basis, _chunk_pos[i]))
		_chunk_mm.set_instance_color(i, _chunk_color[i])


func _step_floats(dt: float) -> void:
	if _floats.is_empty():
		return
	var i := 0
	while i < _floats.size():
		var f: Dictionary = _floats[i]
		var next_age := float(f.age) + dt
		if next_age >= FLOAT_LIFETIME - TIME_EPS:
			_floats.remove_at(i)
			continue
		f.age = next_age
		f.since_merge = float(f.since_merge) + dt
		f.pop = maxf(0.0, float(f.pop) - dt * 7.0)
		var p: Variant = f.player
		if p != null and is_instance_valid(p):
			f.pos_px = (p as Player).global_position
		i += 1


func _sync_pickups() -> void:
	if not is_inside_tree():
		return
	var list := get_tree().get_nodes_in_group("pickups")
	var n := list.size()
	if n == 0:
		_pickup_mm.visible_instance_count = 0
		_shadow_mm.visible_instance_count = 0
		_pickup_mmi.visible = false
		_shadow_mmi.visible = false
		return
	if n > _pickup_mm.instance_count:
		var cap := maxi(n, _pickup_mm.instance_count * 2)
		_pickup_mm.instance_count = cap
		_shadow_mm.instance_count = cap
	_pickup_mm.visible_instance_count = n
	_shadow_mm.visible_instance_count = n
	_pickup_mmi.visible = true
	_shadow_mmi.visible = true
	var t := GameClock.elapsed
	for i in n:
		var p := list[i] as Pickup
		if p == null:
			continue
		var px := p.global_position
		var ground_y := terrain.height_at_px(px) if terrain != null else 0.0
		var arc_m := p.height * Space.PX_TO_M
		var phase := float(p.get_instance_id() & 1023) * 0.17
		var bob_m := 0.0
		if not p.is_in_arc():
			bob_m = PICKUP_MAGNET_LIFT_M if p.magnet_target != null else PICKUP_BOB_AMP * (0.5 + 0.5 * sin(t * PICKUP_BOB_HZ + phase))
		var y := ground_y + PICKUP_BASE_Y + arc_m + bob_m
		var yaw := t * PICKUP_SPIN_RAD + phase
		var basis := Basis(Vector3.UP, yaw).scaled(Vector3(PICKUP_RADIUS_M, PICKUP_RADIUS_M * 0.84, PICKUP_RADIUS_M))
		_pickup_mm.set_instance_transform(i, Transform3D(basis, Space.to_3d(px, y)))
		_pickup_mm.set_instance_color(i, Items.item_color(p.item_id).lightened(0.08))
		var sh_scale := SHADOW_RADIUS_M / (1.0 + (arc_m + bob_m) * 1.4)
		var sh_alpha := SHADOW_ALPHA / (1.0 + (arc_m + bob_m) * 1.6)
		var sh_basis := Basis.IDENTITY.scaled(Vector3(sh_scale, 1.0, sh_scale))
		_shadow_mm.set_instance_transform(i, Transform3D(sh_basis, Space.to_3d(px, ground_y + SHADOW_LIFT_M)))
		_shadow_mm.set_instance_color(i, Color(0.03, 0.06, 0.05, sh_alpha))


func _alloc_chunk_buffers() -> void:
	_chunk_pos.resize(CHUNK_POOL)
	_chunk_vel.resize(CHUNK_POOL)
	_chunk_axis.resize(CHUNK_POOL)
	_chunk_age.resize(CHUNK_POOL)
	_chunk_size.resize(CHUNK_POOL)
	_chunk_angle.resize(CHUNK_POOL)
	_chunk_spin.resize(CHUNK_POOL)
	_chunk_ground.resize(CHUNK_POOL)
	_chunk_color.resize(CHUNK_POOL)


func _build_chunk_multimesh() -> void:
	_chunk_mm = MultiMesh.new()
	_chunk_mm.transform_format = MultiMesh.TRANSFORM_3D
	_chunk_mm.use_colors = true
	_chunk_mm.mesh = _make_faceted_rock_mesh()
	_chunk_mm.instance_count = CHUNK_POOL
	_chunk_mm.visible_instance_count = 0
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.82
	_chunk_mmi = MultiMeshInstance3D.new()
	_chunk_mmi.name = "MiningChunks"
	_chunk_mmi.multimesh = _chunk_mm
	_chunk_mmi.material_override = mat
	_chunk_mmi.visible = false
	add_child(_chunk_mmi)


func _build_pickup_multimeshes() -> void:
	_pickup_mm = MultiMesh.new()
	_pickup_mm.transform_format = MultiMesh.TRANSFORM_3D
	_pickup_mm.use_colors = true
	_pickup_mm.mesh = _make_pickup_nugget_mesh()
	_pickup_mm.instance_count = PICKUP_POOL_INIT
	_pickup_mm.visible_instance_count = 0
	var p_mat := StandardMaterial3D.new()
	p_mat.vertex_color_use_as_albedo = true
	p_mat.roughness = 0.52
	_pickup_mmi = MultiMeshInstance3D.new()
	_pickup_mmi.name = "PickupMeshes"
	_pickup_mmi.multimesh = _pickup_mm
	_pickup_mmi.material_override = p_mat
	_pickup_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pickup_mmi.visible = false
	add_child(_pickup_mmi)

	_shadow_mm = MultiMesh.new()
	_shadow_mm.transform_format = MultiMesh.TRANSFORM_3D
	_shadow_mm.use_colors = true
	_shadow_mm.mesh = _make_disc_mesh(12)
	_shadow_mm.instance_count = PICKUP_POOL_INIT
	_shadow_mm.visible_instance_count = 0
	var s_mat := StandardMaterial3D.new()
	s_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	s_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	s_mat.vertex_color_use_as_albedo = true
	_shadow_mmi = MultiMeshInstance3D.new()
	_shadow_mmi.name = "PickupShadows"
	_shadow_mmi.multimesh = _shadow_mm
	_shadow_mmi.material_override = s_mat
	_shadow_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shadow_mmi.visible = false
	add_child(_shadow_mmi)


## Irregular 8-face low-poly shard with flat normals so each facet catches directional sunlight.
static func _make_faceted_rock_mesh() -> ArrayMesh:
	var pts: Array[Vector3] = [
		Vector3(0.05, 0.95, -0.04),   # top
		Vector3(-0.04, -0.88, 0.06),  # bottom
		Vector3(1.0, 0.08, 0.12),     # +X
		Vector3(-0.92, -0.06, -0.1),  # -X
		Vector3(-0.1, 0.05, 0.96),    # +Z
		Vector3(0.12, -0.04, -0.94),  # -Z
	]
	var faces: Array = [
		[0, 4, 2], [0, 2, 5], [0, 5, 3], [0, 3, 4],
		[1, 2, 4], [1, 5, 2], [1, 3, 5], [1, 4, 3],
	]
	return _flat_mesh(pts, faces)


## Cozy 16-face bevelled mineral nugget mesh for ground pickups.
static func _make_pickup_nugget_mesh() -> ArrayMesh:
	var pts: Array[Vector3] = [Vector3(0.0, 0.92, 0.0), Vector3(0.0, -0.82, 0.0)]
	var sides := 8
	for k in sides:
		var a := float(k) * TAU / float(sides)
		var r := 1.0 if k % 2 == 0 else 0.92
		pts.append(Vector3(cos(a) * r, 0.12 * (1 if k % 2 == 0 else -1), sin(a) * r))
	var faces: Array = []
	for k in sides:
		var cur := 2 + k
		var nxt := 2 + ((k + 1) % sides)
		faces.append([0, nxt, cur])
		faces.append([1, cur, nxt])
	return _flat_mesh(pts, faces)


static func _flat_mesh(pts: Array[Vector3], faces: Array) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	for f: Array in faces:
		var a: Vector3 = pts[int(f[0])]
		var b: Vector3 = pts[int(f[1])]
		var c: Vector3 = pts[int(f[2])]
		var n := (c - a).cross(b - a).normalized()
		if n.dot((a + b + c) / 3.0) < 0.0:
			n = -n
			var tmp := b
			b = c
			c = tmp
		verts.append(a)
		verts.append(b)
		verts.append(c)
		norms.append(n)
		norms.append(n)
		norms.append(n)
	return _triangle_mesh(verts, norms)


static func _triangle_mesh(verts: PackedVector3Array, norms: PackedVector3Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _make_disc_mesh(segments: int) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	for k in segments:
		var a0 := float(k) * TAU / float(segments)
		var a1 := float(k + 1) * TAU / float(segments)
		verts.append(Vector3.ZERO)
		verts.append(Vector3(cos(a1), 0.0, sin(a1)))
		verts.append(Vector3(cos(a0), 0.0, sin(a0)))
		for j in 3:
			norms.append(Vector3.UP)
	return _triangle_mesh(verts, norms)
