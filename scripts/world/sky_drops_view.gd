class_name SkyDropsView
extends Node3D
## Draws what SkyDrops holds: a supply crate sinking on its parachute, star shards streaking down and lying there, each
## under a beam of light that shows from afar and blinks when its time is nearly up. A meteor deposit is drawn by
## StopgapViews and WeatherFx. Stop-gap art built from plain meshes until there are models.

const CRATE_SIZE_M := Vector3(0.86, 0.56, 0.86)
const LID_M := 0.12
const LID_RIM_M := 0.06  # how much wider the lid is than the hull
const BAND_M := 0.14  # width of the orange straps, which stand BAND_PROUD_M off the hull
const BAND_PROUD_M := 0.02
const HULL_COLOR := Color(0.83, 0.79, 0.70)
const TRIM_COLOR := Color(0.95, 0.46, 0.16)
const LAMP_COLOR := Color(0.36, 0.92, 1.0)
const CHUTE_RADIUS_M := 1.05
const CHUTE_LIFT_M := 1.5  # from the crate's lid to the rim of the parachute
const CORD_RADIUS_M := 0.012
const DROP_HEIGHT_M := 12.0  # where a crate comes into view
const SWAY_RAD := 0.12
const SWAY_RATE := 1.8  # radians per second
const SHARD_SIZES_M: Array[float] = [0.62, 0.42, 0.34]  # heights of the three crystals of a shard
const SHARD_SPREAD_M := 0.2
const SHARD_LEAN_RAD := 0.45
const SHARD_STREAK_SCALE := 0.6  # of the big meteor's streak
const BEAM_HEIGHT_M := 5.0
const BEAM_RADIUS_M := 0.22
const BEAM_ALPHA := 0.5
const BLINK_HOURS := 1.5  # game hours before its end at which a beam starts to blink
const BLINK_SECONDS := 0.5
const OPEN_SECONDS := 0.45
const FADE_SECONDS := 0.8

var world: World
var terrain: TerrainView
var nodes := {}  # Vector2i cell -> {kind, root, body, falling, beam}: Node3D parts of each drop on the map


func setup(p_world: World, p_terrain: TerrainView) -> void:
	world = p_world
	terrain = p_terrain
	name = "SkyDropsView"
	world.sky_drops.changed.connect(_sync)
	world.sky_drops.landed.connect(_on_landed)
	world.sky_drops.gone.connect(_on_gone)
	_sync()  # a loaded save restored its drops before this view existed


func _process(_delta: float) -> void:
	for cell: Vector2i in nodes:
		if world.sky_drops.drops.has(cell):
			_pose(nodes[cell], world.sky_drops.drops[cell])


func _sync() -> void:
	var drops := world.sky_drops.drops
	for cell: Vector2i in nodes.keys():
		if not drops.has(cell) or drops[cell].kind != nodes[cell].kind:
			(nodes[cell].root as Node3D).queue_free()
			nodes.erase(cell)
	for cell: Vector2i in drops:
		var kind: String = drops[cell].kind
		if nodes.has(cell) or kind == SkyEvents.METEOR:
			continue
		nodes[cell] = _build_shard(cell) if kind == SkyEvents.SHARD else _build_crate()
		var root: Node3D = nodes[cell].root
		var px := world.center_of(cell)
		root.position = Space.to_3d(px, terrain.height_at_px(px))
		add_child(root)
		_pose(nodes[cell], drops[cell])


func _pose(parts: Dictionary, drop: Dictionary) -> void:
	var left: float = drop.left
	var fall: float = SkyEvents.KINDS[drop.kind].fall
	var body: Node3D = parts.body
	var falling: Node3D = parts.falling
	var hours_left := float(drop.until) - GameClock.absolute_hours()
	var blink_off := hours_left < BLINK_HOURS and fmod(GameClock.anim_time, BLINK_SECONDS * 2.0) > BLINK_SECONDS
	(parts.beam as Node3D).visible = not blink_off and (left <= 0.0 or parts.kind == SkyEvents.CRATE)
	if left <= 0.0:
		body.visible = true
		body.transform = Transform3D.IDENTITY
		return
	var height_share := left / fall  # 1 where it comes into view, 0 on the ground; more while it waits its turn
	falling.visible = height_share <= 1.0
	if parts.kind == SkyEvents.CRATE:
		body.position.y = DROP_HEIGHT_M * height_share
		body.rotation.z = sin(GameClock.anim_time * SWAY_RATE) * SWAY_RAD * minf(height_share * 4.0, 1.0)  # steadies at the end
	else:
		body.visible = false
		falling.position = WeatherFx.METEOR_FROM_M * height_share


func _on_landed(_kind: String, cell: Vector2i) -> void:
	if not nodes.has(cell):
		return
	var falling: Node3D = nodes[cell].falling
	if nodes[cell].kind == SkyEvents.SHARD:
		falling.visible = false
		return
	var collapse := falling.create_tween().set_parallel()
	collapse.tween_property(falling, "scale", Vector3(1.4, 0.05, 1.4), FADE_SECONDS).set_ease(Tween.EASE_IN)
	collapse.chain().tween_callback(falling.hide)


## An opened one bursts, one that ran out of time sinks away.
func _on_gone(kind: String, cell: Vector2i, opened: bool) -> void:
	if not nodes.has(cell):
		return
	var parts: Dictionary = nodes[cell]
	nodes.erase(cell)
	(parts.beam as Node3D).hide()
	var root: Node3D = parts.root
	var leave := root.create_tween()
	if opened:
		if kind == SkyEvents.CRATE:  # a shard has the chime of its two pickups
			Sfx.trigger("goal_chime")
		leave.tween_property(root, "scale", Vector3.ONE * 1.3, OPEN_SECONDS * 0.4).set_ease(Tween.EASE_OUT)
		leave.tween_property(root, "scale", Vector3.ONE * 0.01, OPEN_SECONDS * 0.6).set_ease(Tween.EASE_IN)
	else:
		leave.tween_property(root, "scale", Vector3.ONE * 0.01, FADE_SECONDS).set_ease(Tween.EASE_IN)
	leave.tween_callback(root.queue_free)


func _build_crate() -> Dictionary:
	var root := Node3D.new()
	var body := Node3D.new()
	root.add_child(body)
	var hull := _box(CRATE_SIZE_M, HULL_COLOR)
	hull.position.y = CRATE_SIZE_M.y * 0.5
	body.add_child(hull)
	var top := CRATE_SIZE_M.y + LID_M
	var lid := _box(Vector3(CRATE_SIZE_M.x + LID_RIM_M, LID_M, CRATE_SIZE_M.z + LID_RIM_M), HULL_COLOR)
	lid.position.y = CRATE_SIZE_M.y + LID_M * 0.5
	body.add_child(lid)
	var strap := top + BAND_PROUD_M  # the straps run over the lid, which is wider than the hull
	for size: Vector3 in [Vector3(BAND_M, strap, CRATE_SIZE_M.z + LID_RIM_M + BAND_PROUD_M * 2.0),
			Vector3(CRATE_SIZE_M.x + LID_RIM_M + BAND_PROUD_M * 2.0, strap, BAND_M)]:
		var band := _box(size, TRIM_COLOR)
		band.position.y = strap * 0.5
		body.add_child(band)
	var lamp := SphereMesh.new()
	lamp.radius = 0.09
	lamp.height = 0.18
	lamp.material = _glowing(LAMP_COLOR)
	var lamp_node := _mesh(lamp)
	lamp_node.position.y = top
	body.add_child(lamp_node)
	var chute := _build_chute()
	chute.position.y = top
	body.add_child(chute)
	var beam := _build_beam(LAMP_COLOR)
	root.add_child(beam)
	return {"kind": SkyEvents.CRATE, "root": root, "body": body, "falling": chute, "beam": beam}


func _build_chute() -> Node3D:
	var chute := Node3D.new()
	var canopy := SphereMesh.new()
	canopy.radius = CHUTE_RADIUS_M
	canopy.height = CHUTE_RADIUS_M
	canopy.is_hemisphere = true
	canopy.material = _solid(TRIM_COLOR)
	var canopy_node := _mesh(canopy)
	canopy_node.position.y = CHUTE_LIFT_M
	chute.add_child(canopy_node)
	var crown := SphereMesh.new()  # a pale cap, so the canopy reads as cloth panels from above
	crown.radius = CHUTE_RADIUS_M * 0.55
	crown.height = CHUTE_RADIUS_M * 0.55
	crown.is_hemisphere = true
	crown.material = _solid(HULL_COLOR)
	var crown_node := _mesh(crown)
	crown_node.position.y = CHUTE_LIFT_M + CHUTE_RADIUS_M * 0.5
	chute.add_child(crown_node)
	for i in 4:
		var rim := Vector3(CHUTE_RADIUS_M * 0.95, CHUTE_LIFT_M, 0.0).rotated(Vector3.UP, i * TAU / 4.0)
		var cord := CylinderMesh.new()
		cord.top_radius = CORD_RADIUS_M
		cord.bottom_radius = CORD_RADIUS_M
		cord.height = rim.length()
		cord.material = _solid(HULL_COLOR)
		var cord_node := _mesh(cord)
		cord_node.quaternion = Quaternion(Vector3.UP, rim.normalized())
		cord_node.position = rim * 0.5
		chute.add_child(cord_node)
	return chute


## Three leaning crystals in the colour of what the shard at `cell` gives.
func _build_shard(cell: Vector2i) -> Dictionary:
	var root := Node3D.new()
	var body := Node3D.new()
	root.add_child(body)
	var color := Items.item_color(world.sky_drops.gift_at(cell)[0])
	for i in SHARD_SIZES_M.size():
		var crystal := PrismMesh.new()
		crystal.size = Vector3(SHARD_SIZES_M[i] * 0.45, SHARD_SIZES_M[i], SHARD_SIZES_M[i] * 0.45)
		crystal.material = _glowing(color)
		var node := _mesh(crystal)
		var out := Vector3.RIGHT.rotated(Vector3.UP, i * TAU / SHARD_SIZES_M.size())
		node.position = out * SHARD_SPREAD_M + Vector3.UP * SHARD_SIZES_M[i] * 0.4
		node.rotate(out.cross(Vector3.DOWN).normalized(), SHARD_LEAN_RAD)
		body.add_child(node)
	var streak := WeatherFx.meteor_streak()
	streak.scale = Vector3.ONE * SHARD_STREAK_SCALE
	root.add_child(streak)
	streak.visible = false
	var beam := _build_beam(color)
	root.add_child(beam)
	return {"kind": SkyEvents.SHARD, "root": root, "body": body, "falling": streak, "beam": beam}


## A column of light that fades out towards the top.
func _build_beam(color: Color) -> MeshInstance3D:
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE])
	var texture := GradientTexture2D.new()
	texture.gradient = fade
	texture.fill_from = Vector2.ZERO
	texture.fill_to = Vector2(0.0, 0.5)  # a cylinder's side uses the upper half of its texture, top edge first
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.albedo_color = Color(color, BEAM_ALPHA)
	material.albedo_texture = texture
	var column := CylinderMesh.new()
	column.top_radius = BEAM_RADIUS_M
	column.bottom_radius = BEAM_RADIUS_M
	column.height = BEAM_HEIGHT_M
	column.cap_top = false
	column.cap_bottom = false
	column.material = material
	var beam := _mesh(column)
	beam.position.y = BEAM_HEIGHT_M * 0.5
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return beam


func _box(size: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _solid(color)
	return _mesh(mesh)


func _solid(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.7
	return material


func _glowing(color: Color) -> StandardMaterial3D:
	var material := _solid(color)
	material.emission_enabled = true
	material.emission = color
	return material


func _mesh(mesh: Mesh) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	return node
