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
const ALPHA_CUT := 0.4  # sprite pixels more transparent than this are cut away

var world: World
var terrain: TerrainView
var _props := {}  # Vector2i -> Sprite3D
var _buildings := {}  # Building -> Node3D
var _glows := {}  # Building -> Array of {mat, base, name, last}: emit_* materials this building drives
var _spinners := {}  # Building -> Array of {node, name}: anim_* nodes this building turns
var _settlers := {}  # Settler -> {model, anim}
var _players := {}  # Player -> {model, picks, anim}
var _tint := -1.0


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
	world.building_placed.connect(_on_building_placed)
	world.building_removed.connect(_on_building_removed)


## Creates, moves or removes the sprite for one cell to match the logic.
func refresh_prop(cell: Vector2i) -> void:
	var info := world.sprite_info(cell)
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
	var m: Node3D = _buildings.get(b)
	if m != null:
		m.queue_free()
	_buildings.erase(b)


func _process(delta: float) -> void:
	_sync_players(delta)
	_sync_settlers(delta)
	_update_effects(delta)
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
