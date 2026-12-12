class_name StopgapViews
extends Node3D
## Temporary 3D stand-ins so the game is playable while the real views are ported (phases D to F):
## deposits and trees as upright sprites, buildings and colonists as their glTF models.
## Everything here reads the 2D logic and never changes it. Deleted piece by piece.

const SPRITE_SHADE := Color(0.18, 0.2, 0.34)  # sprite tint at night (they are pre-lit, so we dim them by hand)
const TINT_STEP := 0.02  # daylight change that triggers a sprite re-tint
const MOVE_SPEED_MIN := 5.0  # px/s above which the colonist plays the walk cycle
const FACE_TURN := 14.0  # how fast the colonist model turns toward its facing
const PICK_PREFIX := "pick_"
const EMIT_PREFIX := "emit_"
const ANIM_PREFIX := "anim_"
const DRONE_ALT_M := 2.4  # height (m) drones fly above the ground
const CARGO_R_M := 0.12  # radius (m) of the cargo ball under a drone
const RING_Y_M := 0.15  # height (m) of the hub range outline above the ground
const RING_W_M := 0.1  # line width (m) of the range outline
const ALPHA_CUT := 0.4  # sprite pixels more transparent than this are cut away
const CLUMP_TYPE := "rock"  # the only deposit that gets a grass clump beside it
const CLUMP_REGION := WorldGen.Region.RED_PLAINS  # and only in the meadow
const CLUMP_LEAVES := 10  # leaves in the shared clump mesh
const CLUMP_LEAF_LEN_M := Vector2(0.35, 0.55)  # leaf length range (m)
const CLUMP_LEAF_HALF_W_M := 0.06  # half the leaf width at its widest (m)
const CLUMP_LEAF_RISE := 0.5  # first half of a leaf climbs this fraction of its length
const CLUMP_LEAF_REACH := Vector2(0.4, 0.4)  # horizontal reach of the first and second half, as a fraction of length
const CLUMP_LEAF_FOLD_M := 0.04  # how far (m) the leaf edges sit below the centre vein
const CLUMP_ROOT_M := 0.03  # distance (m) of the leaf roots from the clump centre
const CLUMP_SEED := 81  # fixed seed so the shared mesh is always the same
const CLUMP_BASE := Color(0.2, 0.5, 0.32)  # leaf root colour (deep teal green)
const CLUMP_TIP := Color(0.5, 0.76, 0.32)  # leaf tip colour (fresh green)
const CLUMP_TEAL_BASE := Color(0.14, 0.46, 0.33)  # root colour of the blue-green leaves
const CLUMP_TEAL_TIP := Color(0.34, 0.7, 0.48)  # tip colour of the blue-green leaves
const CLUMP_TEAL_SHARE := 0.25  # share of leaves that are blue-green
const CLUMP_TINT_VAR := 0.18  # per-leaf brightness variation (+/-)
const CLUMP_SIDES: Array[Vector2] = [Vector2(-1, 0), Vector2(1, 0), Vector2(-0.7, 0.7), Vector2(0.7, 0.7)]  # left, right, front-left, front-right
const CLUMP_ROCK_R := 0.3  # rock silhouette half width, as a fraction of its sprite width
const CLUMP_GAP_PX := 20.0  # px between the rock silhouette and the clump centre (leaves reach about 17 px)
const CLUMP_JITTER_PX := 6.0  # extra random distance (px) so clumps are not on a ring
const CLUMP_SCALE := Vector2(0.85, 1.1)  # clump size variation
const HASH_X := 73856093  # large primes for the cell hash
const HASH_Y := 19349663
const HASH_MASK := 0xFFFFFF  # keeps the hash small and positive

var world: World
var terrain: TerrainView
var _props := {}  # Vector2i -> Sprite3D
var _clumps := {}  # Vector2i -> MeshInstance3D: grass clump beside a plains rock
var _clump_mesh: ArrayMesh  # shared by every clump, built on first use
var _clump_mat: StandardMaterial3D
var _buildings := {}  # Building -> Node3D
var _glows := {}  # Building -> Array of {mat, base, name, last}: emit_* materials this building drives
var _spinners := {}  # Building -> Array of {node, name}: anim_* nodes this building turns
var _settlers := {}  # Settler -> {model, anim}
var _players := {}  # Player -> {model, picks, anim}
var _tint := -1.0
var _drones := {}  # Drone -> {node, cargo, cargo_id}
var _rings := {}  # hub Building -> Node3D (range outline)


func setup(p_world: World, p_terrain: TerrainView) -> void:
	world = p_world
	terrain = p_terrain
	name = "StopgapViews"
	for c: Vector2i in world.gen.deposits:
		refresh_prop(c)
	for b: Building in world.buildings.values():
		_on_building_placed(b)
	world.colony.settler_added.connect(add_settler)
	world.colony.settler_removed.connect(_remove_settler)
	for s in world.colony.settlers:
		add_settler(s)
	world.deposit_depleted.connect(refresh_prop)
	world.deposit_restored.connect(refresh_prop)
	world.building_placed.connect(_on_building_placed)
	world.building_removed.connect(_on_building_removed)


## Creates, moves or removes the sprite for one cell to match the logic.
func refresh_prop(cell: Vector2i) -> void:
	var info := world.sprite_info(cell)
	_refresh_clump(cell, info)
	if info.is_empty():
		if _props.has(cell):
			(_props[cell] as Sprite3D).queue_free()
			_props.erase(cell)
		return
	var s: Sprite3D = _props.get(cell)
	if s == null:
		s = Sprite3D.new()
		s.name = "Prop_%d_%d" % [cell.x, cell.y]
		s.billboard = BaseMaterial3D.BILLBOARD_ENABLED  # faces the camera, so it keeps its drawn proportions
		s.shaded = false
		s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD  # the baked soft shadows would show as boxes where the sprite meets the ground
		s.alpha_scissor_threshold = ALPHA_CUT
		s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		s.centered = false
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(s)
		_props[cell] = s
	var scale_px: float = info.scale
	var region: Rect2 = info.region
	s.texture = info.texture
	s.region_enabled = true
	s.region_rect = region
	s.pixel_size = scale_px * Space.PX_TO_M
	var anchor: Vector2 = info.anchor
	# A non-centred Sprite3D has its bottom-left corner at `offset` (y up): put the ground point on the node.
	s.offset = Vector2(-anchor.x, anchor.y - region.size.y)
	var px := (Vector2(cell) + Vector2(0.5, 0.5)) * float(World.TILE) + (info.jitter as Vector2) \
		+ Vector2(0.0, float(info.drop) * scale_px)
	s.position = Space.to_3d(px, terrain.height_at_px(px))
	s.modulate = SPRITE_SHADE.lerp(Color.WHITE, maxf(_tint, 0.0))


## Shows one grass clump beside the rock in `cell` while it is an exposed plains rock, otherwise frees it.
func _refresh_clump(cell: Vector2i, info: Dictionary) -> void:
	var wanted: bool = not info.is_empty() and world.building_at(cell) == null \
		and world.gen.deposits[cell].type == CLUMP_TYPE and world.gen.region_at(cell) == CLUMP_REGION
	if not wanted:
		if _clumps.has(cell):
			(_clumps[cell] as MeshInstance3D).queue_free()
			_clumps.erase(cell)
		return
	var mi: MeshInstance3D = _clumps.get(cell)
	if mi == null:
		if _clump_mesh == null:
			_build_clump()
		mi = MeshInstance3D.new()
		mi.name = "Clump_%d_%d" % [cell.x, cell.y]
		mi.mesh = _clump_mesh
		mi.material_override = _clump_mat
		add_child(mi)
		_clumps[cell] = mi
	var h := ((cell.x * HASH_X) ^ (cell.y * HASH_Y)) & HASH_MASK
	var side: Vector2 = (CLUMP_SIDES[h % CLUMP_SIDES.size()] as Vector2).normalized()
	var region: Rect2 = info.region
	var rock_r: float = region.size.x * float(info.scale) * CLUMP_ROCK_R
	var dist := rock_r + CLUMP_GAP_PX + float((h >> 4) % 5) / 4.0 * CLUMP_JITTER_PX
	var px := (Vector2(cell) + Vector2(0.5, 0.5)) * float(World.TILE) + (info.jitter as Vector2) \
		+ Vector2(0.0, float(info.drop) * float(info.scale)) + side * dist
	mi.position = Space.to_3d(px, terrain.height_at_px(px))
	mi.rotation.y = float((h >> 8) % 360) * TAU / 360.0
	mi.scale = Vector3.ONE * lerpf(CLUMP_SCALE.x, CLUMP_SCALE.y, float((h >> 12) % 8) / 7.0)


## Builds the one clump mesh (low-poly folded leaves fanned out radially, flat shaded) and its matte material.
func _build_clump() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = CLUMP_SEED
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var norms := PackedVector3Array()
	for i in CLUMP_LEAVES:
		var yaw := TAU * (float(i) + rng.randf_range(-0.25, 0.25)) / CLUMP_LEAVES
		var dir := Vector3(sin(yaw), 0.0, cos(yaw))
		var across := Vector3(dir.z, 0.0, -dir.x)
		var len := rng.randf_range(CLUMP_LEAF_LEN_M.x, CLUMP_LEAF_LEN_M.y)
		var tint := 1.0 + rng.randf_range(-CLUMP_TINT_VAR, CLUMP_TINT_VAR)
		var base := dir * CLUMP_ROOT_M
		var mid := base + dir * len * CLUMP_LEAF_REACH.x + Vector3.UP * len * CLUMP_LEAF_RISE
		var tip := mid + dir * len * CLUMP_LEAF_REACH.y + Vector3.UP * len * rng.randf_range(-0.05, 0.12)
		var left := mid - across * CLUMP_LEAF_HALF_W_M - Vector3.UP * CLUMP_LEAF_FOLD_M
		var right := mid + across * CLUMP_LEAF_HALF_W_M - Vector3.UP * CLUMP_LEAF_FOLD_M
		var teal := rng.randf() < CLUMP_TEAL_SHARE
		var from := CLUMP_TEAL_BASE if teal else CLUMP_BASE
		var to := CLUMP_TEAL_TIP if teal else CLUMP_TIP
		var c_base := from * tint
		var c_mid := from.lerp(to, 0.5) * tint
		var c_tip := to * tint
		# Four facets per leaf, each with its own vertices so the normals stay flat.
		var tris: Array = [
			[base, left, mid, c_base, c_mid, c_mid], [base, mid, right, c_base, c_mid, c_mid],
			[left, tip, mid, c_mid, c_tip, c_mid], [mid, tip, right, c_mid, c_tip, c_mid]]
		for t: Array in tris:
			var a: Vector3 = t[0]
			var b: Vector3 = t[1]
			var c: Vector3 = t[2]
			var n := (b - a).cross(c - a).normalized()
			if n.y < 0.0:
				n = -n
			for k in 3:
				verts.append(t[k])
				cols.append(t[k + 3])
				norms.append(n)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_NORMAL] = norms
	_clump_mesh = ArrayMesh.new()
	_clump_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_clump_mat = StandardMaterial3D.new()
	_clump_mat.vertex_color_use_as_albedo = true
	_clump_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_clump_mat.roughness = 0.85
	_clump_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED


func add_player(p: Player) -> void:
	var m := ModelLoader.instance("res://assets/models/characters/colonist.glb")
	ModelLoader.tint_colonist(m, p.suit_color, p.accent_color)
	m.name = "Colonist%d" % p.player_index
	var ap := ModelLoader.find_animation_player(m)
	if ap != null:
		for a in ap.get_animation_list():
			ap.get_animation(a).loop_mode = Animation.LOOP_LINEAR
		ap.play("idle")
	var picks: Array[MeshInstance3D] = []
	for mi in ModelLoader.mesh_instances(m):
		if mi.name.begins_with(PICK_PREFIX):
			picks.append(mi)
	add_child(m)
	_players[p] = {"model": m, "picks": picks, "anim": ap}
	var ghost := BuildGhost.new()
	add_child(ghost)
	ghost.setup(p, world, terrain)


## A settler is the colonist model in its own tint, hidden while indoors.
func add_settler(s: Settler) -> void:
	var m := ModelLoader.instance(Characters.MODEL)
	ModelLoader.tint_colonist(m, s.suit_color, s.accent_color)
	m.name = "Settler_%s" % s.settler_name
	var ap := ModelLoader.find_animation_player(m)
	if ap != null:
		for a in ap.get_animation_list():
			ap.get_animation(a).loop_mode = Animation.LOOP_LINEAR
		ap.play("idle")
	add_child(m)
	_settlers[s] = {"model": m, "anim": ap}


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
		m.rotation.y = lerp_angle(m.rotation.y, atan2(s.facing.x, s.facing.y), clampf(delta * FACE_TURN, 0.0, 1.0))
		var ap: AnimationPlayer = v.anim
		if ap != null:
			var clip := "walk" if s.moving else "idle"
			if ap.current_animation != clip:
				ap.play(clip, 0.15)


func _on_building_placed(b: Building) -> void:
	refresh_prop(b.cell)
	var model: String = Buildings.def(b.id).get("model", "")
	if model == "":
		return
	var m := ModelLoader.instance(model)
	m.name = "Building_%s_%d_%d" % [b.id, b.cell.x, b.cell.y]
	add_child(m)
	m.position = Space.to_3d(b.global_position, terrain.height_at_px(b.global_position))  # the footprint centre
	m.rotation.y = b.rot * -PI / 2.0  # a quarter turn takes the model's long X axis onto map y
	_buildings[b] = m
	_collect_effects(b, m)


## Finds the emit_* materials (copied, so each building has its own) and anim_* nodes of a model.
func _collect_effects(b: Building, m: Node3D) -> void:
	var glows: Array[Dictionary] = []
	for mi in ModelLoader.mesh_instances(m):
		for i in mi.mesh.get_surface_count():
			var sm := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if sm == null or not sm.resource_name.begins_with(EMIT_PREFIX):
				continue
			var copy := sm.duplicate() as StandardMaterial3D
			mi.set_surface_override_material(i, copy)
			glows.append({"mat": copy, "base": copy.emission_energy_multiplier, "name": sm.resource_name, "last": 1.0})
	if not glows.is_empty():
		_glows[b] = glows
	var spinners: Array[Dictionary] = []
	for n in m.find_children(ANIM_PREFIX + "*", "Node3D", true, false):
		spinners.append({"node": n, "name": n.name})
	if not spinners.is_empty():
		_spinners[b] = spinners


func _update_effects(delta: float) -> void:
	for b: Building in _glows:
		if not is_instance_valid(b):
			continue
		for g: Dictionary in _glows[b]:
			var k := b.emission_scale(g.name)
			if absf(k - g.last) > 0.01:
				g.last = k
				(g.mat as StandardMaterial3D).emission_energy_multiplier = g.base * k
	for b: Building in _spinners:
		if not is_instance_valid(b):
			continue
		for sp: Dictionary in _spinners[b]:
			var speed := b.spin_speed(sp.name)
			if speed != 0.0:
				(sp.node as Node3D).rotate_y(speed * GameClock.scaled(delta))


func _on_building_removed(b: Building) -> void:
	_glows.erase(b)
	_spinners.erase(b)
	refresh_prop(b.cell)
	if _rings.has(b):
		(_rings[b] as Node3D).queue_free()
		_rings.erase(b)
	var m: Node3D = _buildings.get(b)
	if m != null:
		m.queue_free()
	_buildings.erase(b)


func _process(delta: float) -> void:
	_sync_players(delta)
	_sync_settlers(delta)
	_update_effects(delta)
	_sync_drones()
	_sync_rings()
	var light := GameClock.daylight()
	if absf(light - _tint) > TINT_STEP:
		_tint = light
		for s: Sprite3D in _props.values():
			s.modulate = SPRITE_SHADE.lerp(Color.WHITE, light)


func _sync_players(delta: float) -> void:
	for p: Player in _players:
		if not is_instance_valid(p):
			continue
		var v: Dictionary = _players[p]
		var m: Node3D = v.model
		m.position = Space.to_3d(p.global_position, terrain.height_at_px(p.global_position))
		# The model looks down its local +Z; the logic facing (px, +y down) maps onto world +Z.
		var want := atan2(p.facing.x, p.facing.y)
		m.rotation.y = lerp_angle(m.rotation.y, want, clampf(delta * FACE_TURN, 0.0, 1.0))
		var swinging := p.is_swinging()
		for mi: MeshInstance3D in v.picks:
			mi.visible = swinging
		var ap: AnimationPlayer = v.anim
		if ap != null:
			var clip := "mine" if swinging else ("walk" if p.velocity.length() > MOVE_SPEED_MIN else "idle")
			if ap.current_animation != clip:
				ap.play(clip, 0.15)


## One flying model per drone, with a coloured ball for what it carries.
func _sync_drones() -> void:
	for d in _drones.keys():  # untyped: a freed drone can't be assigned to a typed variable
		if not is_instance_valid(d):
			(_drones[d].node as Node3D).queue_free()
			_drones.erase(d)
	for b: Building in world.buildings.values():
		if not "drones" in b:
			continue
		for d: Drone in b.drones:
			if not _drones.has(d):
				var m := ModelLoader.instance(Buildings.DRONE_MODEL)
				m.name = "Drone"
				add_child(m)
				var ball := MeshInstance3D.new()
				var sm := SphereMesh.new()
				sm.radius = CARGO_R_M
				sm.height = CARGO_R_M * 2.0
				ball.mesh = sm
				ball.position = Vector3(0, -0.3, 0)
				m.add_child(ball)
				_drones[d] = {"node": m, "ball": ball, "cargo_id": "-"}
			var v: Dictionary = _drones[d]
			var n: Node3D = v.node
			n.position = Space.to_3d(d.global_position, terrain.height_at_px(d.global_position) + DRONE_ALT_M)
			var ball: MeshInstance3D = v.ball
			ball.visible = d.cargo > 0
			if d.cargo > 0 and v.cargo_id != d.cargo_id:
				v.cargo_id = d.cargo_id
				var mat := StandardMaterial3D.new()
				mat.albedo_color = Items.item_color(d.cargo_id)
				ball.material_override = mat


## A square outline on the ground while a player targets a drone hub, showing how far its drones reach.
func _sync_rings() -> void:
	var targeted := {}
	for p: Player in _players:
		if is_instance_valid(p):
			var b := world.building_at(p.target_cell)
			if b != null and "drones" in b:
				targeted[b] = true
	for b: Building in targeted:
		if not _rings.has(b):
			_rings[b] = _make_ring(b)
	for b: Building in _rings:
		(_rings[b] as Node3D).visible = targeted.has(b)


func _make_ring(hub: Building) -> Node3D:
	var root := Node3D.new()
	root.name = "HubRange"
	add_child(root)
	var half: float = (hub.RADIUS + 0.5) * World.TILE * Space.PX_TO_M
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.45, 0.9, 1.0, 0.6)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var centre := Space.to_3d(hub.global_position, terrain.height_at_px(hub.global_position) + RING_Y_M)
	for side in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		var strip := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var along: bool = side.x == 0.0
		bm.size = Vector3(half * 2.0 if along else RING_W_M, RING_W_M, RING_W_M if along else half * 2.0)
		strip.mesh = bm
		strip.material_override = mat
		strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		strip.position = centre + side * half
		root.add_child(strip)
	return root
