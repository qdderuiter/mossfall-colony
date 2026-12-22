class_name FootprintView
extends Node3D
## The world remembers who walked there (#256): footprints in one ring buffer of MAX_PRINTS quads that fade in
## FADE_SECONDS, dust puffs on dry ground, and the meadow plants bending round up to MAX_BENDERS walkers (the
## bending itself is in assets/models/meadow/wind.gdshader). Purely visual. Off with the Footprints setting: both
## MultiMeshes are hidden, nothing bends and a frame costs one flag check. Cost: under 0.3 ms per frame.

const PRINT_SHADER := preload("res://scripts/world/footprint.gdshader")
const DUST_SHADER := preload("res://scripts/world/footstep_dust.gdshader")
const MEADOW_MATERIAL := preload("res://assets/models/meadow/meadow.tres")  # shared by every meadow kit mesh

const MAX_PRINTS := 200  # the oldest print is overwritten, so long walks lose prints before they fade
const FADE_SECONDS := 90.0  # game seconds from a print to nothing
const FADE_HOLD := 0.5  # share of FADE_SECONDS at full strength before the fade starts
const PLAYER_STRIDE_PX := 32.0  # logic px between a player's prints
const SETTLER_STRIDE_PX := 80.0  # settlers leave fewer
const TELEPORT_PX := 128.0  # a longer step is beacon travel or a load, not walking
const PRINT_SIZE_M := Vector2(0.15, 0.3)  # width, length
const FOOT_SPACING_M := 0.11  # left and right of the walking line
const PRINT_LIFT_M := 0.04  # above the ground mesh, which is coarser than the sampled height
const MAX_BENDERS := 6  # the array size in wind.gdshader
const BEND_RADIUS_M := Space.CELL_M  # one cell
const MAX_PUFFS := 48
const PUFF_SECONDS := 0.8
const PUFF_SIZE_M := 0.65
const SOIL_OPAQUE := 0.5  # yard opacity from which the ground counts as soil
## Multiplied over the ground, so a print takes the surface's own colour and light.
const REGION_TINT := {
	WorldGen.Region.RED_PLAINS: Color(0.45, 0.55, 0.3),
	WorldGen.Region.JUNGLE: Color(0.4, 0.5, 0.35),
	WorldGen.Region.HIGHLANDS: Color(0.55, 0.52, 0.5),
	WorldGen.Region.SHORE: Color(0.62, 0.52, 0.36),
}
const SOIL_TINT := Color(0.52, 0.4, 0.3)
## Regions dry enough to raise dust; yard soil does too.
const DUSTY_REGIONS: Array[int] = [WorldGen.Region.HIGHLANDS, WorldGen.Region.SHORE]
const DUST_COLOR := Color(0.95, 0.88, 0.74)

var world: World
var terrain: TerrainView
var yard: ColonyYard
var prints: MultiMeshInstance3D
var puffs: MultiMeshInstance3D
var _births := PackedFloat64Array()  # GameClock.elapsed of each print slot in use
var _next_print := 0
var _next_puff := 0
var _last_puff := -INF
var _walkers := {}  # node instance id -> {px: Vector2 of the last print, side: int}
var _on := false


func setup(p_world: World, p_terrain: TerrainView, p_yard: ColonyYard = null) -> void:
	world = p_world
	terrain = p_terrain
	yard = p_yard
	name = "FootprintView"
	prints = _ring(MAX_PRINTS, PRINT_SIZE_M, PRINT_SHADER)
	(prints.material_override as ShaderMaterial).set_shader_parameter("fade_seconds", FADE_SECONDS)
	(prints.material_override as ShaderMaterial).set_shader_parameter("fade_hold", FADE_HOLD)
	puffs = _ring(MAX_PUFFS, Vector2.ONE * PUFF_SIZE_M, DUST_SHADER)
	(puffs.material_override as ShaderMaterial).set_shader_parameter("life_seconds", PUFF_SECONDS)
	MEADOW_MATERIAL.set_shader_parameter("bend_radius_m", BEND_RADIUS_M)
	_set_on(GameSettings.footprints)


func _exit_tree() -> void:
	MEADOW_MATERIAL.set_shader_parameter("bender_count", 0)  # the material outlives the run


func _process(_delta: float) -> void:
	if GameSettings.footprints != _on:
		_set_on(GameSettings.footprints)
	if not _on:
		return
	step(_walking_nodes())


## Prints, puffs and grass bending for this frame's walkers: players first, then settlers.
func step(walkers: Array[Node2D]) -> void:
	if not _on:
		return
	var now := GameClock.elapsed
	var feet := PackedVector2Array()
	for node in walkers:
		feet.append(node.global_position)
		_track(node, now)
	set_benders(feet)
	for ring: MultiMeshInstance3D in [prints, puffs]:
		(ring.material_override as ShaderMaterial).set_shader_parameter("now", now)
	prints.visible = not _births.is_empty() and now - _births[posmod(_next_print - 1, MAX_PRINTS)] < FADE_SECONDS
	puffs.visible = now - _last_puff < PUFF_SECONDS


## Bends the meadow round the first MAX_BENDERS of `feet` (logic px).
func set_benders(feet: PackedVector2Array) -> void:
	var count := mini(feet.size(), MAX_BENDERS)
	var benders := PackedVector2Array()
	benders.resize(MAX_BENDERS)
	for i in count:
		var at := Space.to_3d(feet[i])
		benders[i] = Vector2(at.x, at.z)
	MEADOW_MATERIAL.set_shader_parameter("benders", benders)
	MEADOW_MATERIAL.set_shader_parameter("bender_count", count)


## Puts one print at `px`, pointing along `heading`; `side` is -1 (left foot) or 1 (right).
func add_print(px: Vector2, heading: Vector2, side: int, now: float) -> void:
	var dir := heading.normalized()
	var at := px + dir.orthogonal() * -side * FOOT_SPACING_M / Space.PX_TO_M
	var half := dir * PRINT_SIZE_M.y * 0.5 / Space.PX_TO_M
	var rise := terrain.height_at_px(at + half) - terrain.height_at_px(at - half)
	var forward := Vector3(dir.x * PRINT_SIZE_M.y, rise, dir.y * PRINT_SIZE_M.y).normalized()  # follows the slope
	var right := Vector3.UP.cross(forward).normalized()
	var spot := Transform3D(Basis(right, forward.cross(right), forward),
		Space.to_3d(at, terrain.height_at_px(at) + PRINT_LIFT_M))
	_write(prints.multimesh, _next_print, spot, _tint_at(px), now)
	if _next_print == _births.size():
		_births.append(now)
	else:
		_births[_next_print] = now
	_next_print = (_next_print + 1) % MAX_PRINTS


## Prints that have not faded out yet at `now`.
func alive_count(now: float) -> int:
	var alive := 0
	for birth in _births:
		if now - birth < FADE_SECONDS:
			alive += 1
	return alive


func _set_on(on: bool) -> void:
	_on = on
	prints.visible = false
	puffs.visible = false
	if on:
		return
	_births.clear()
	_walkers.clear()
	_next_print = 0
	_last_puff = -INF
	prints.multimesh.visible_instance_count = 0
	puffs.multimesh.visible_instance_count = 0
	MEADOW_MATERIAL.set_shader_parameter("bender_count", 0)


## Everyone who is out walking: every player, then the settlers nearest to the first one.
func _walking_nodes() -> Array[Node2D]:
	var out: Array[Node2D] = []
	for node in get_tree().get_nodes_in_group("players"):
		if (node as Node2D).visible:
			out.append(node as Node2D)
	var settlers: Array[Node2D] = []
	for s: Settler in world.colony.settlers:
		if not s.at_home and s.visible:
			settlers.append(s)
	if not out.is_empty():
		var focus := out[0].global_position
		settlers.sort_custom(func(a: Node2D, b: Node2D) -> bool:
			return a.global_position.distance_squared_to(focus) < b.global_position.distance_squared_to(focus))
	out.append_array(settlers)
	return out


func _track(node: Node2D, now: float) -> void:
	var px := node.global_position
	var id := node.get_instance_id()
	if not _walkers.has(id):
		_walkers[id] = {"px": px, "side": 1}
		return
	var walker: Dictionary = _walkers[id]
	var last: Vector2 = walker.px
	var moved := px - last
	var stride := PLAYER_STRIDE_PX if node is Player else SETTLER_STRIDE_PX
	if moved.length() < stride:
		return
	walker.px = px
	if moved.length() > TELEPORT_PX or world.gen.is_water(world.cell_of(px)):
		return
	walker.side = -int(walker.side)
	add_print(px, moved, walker.side, now)
	if _is_dusty(world.cell_of(px)):
		_add_puff(px, now)


func _add_puff(px: Vector2, now: float) -> void:
	var spot := Transform3D(Basis.IDENTITY, Space.to_3d(px, terrain.height_at_px(px) + PRINT_LIFT_M))
	_write(puffs.multimesh, _next_puff, spot, DUST_COLOR, now)
	_next_puff = (_next_puff + 1) % MAX_PUFFS
	_last_puff = now


func _is_soil(cell: Vector2i) -> bool:
	return yard != null and yard.soil_at(cell) >= SOIL_OPAQUE


func _is_dusty(cell: Vector2i) -> bool:
	return _is_soil(cell) or world.gen.region_at(cell) in DUSTY_REGIONS


func _tint_at(px: Vector2) -> Color:
	var cell := world.cell_of(px)
	if _is_soil(cell):
		return SOIL_TINT
	return REGION_TINT.get(world.gen.region_at(cell), SOIL_TINT)


func _write(mm: MultiMesh, slot: int, spot: Transform3D, tint: Color, now: float) -> void:
	mm.set_instance_transform(slot, spot)
	mm.set_instance_color(slot, tint)
	mm.set_instance_custom_data(slot, Color(now, 0.0, 0.0, 0.0))  # the shader ages the instance from this
	mm.visible_instance_count = maxi(mm.visible_instance_count, slot + 1)


## A hidden MultiMesh of `count` flat quads of `size` (m), drawn by `shader`.
func _ring(count: int, size: Vector2, shader: Shader) -> MultiMeshInstance3D:
	var quad := PlaneMesh.new()
	quad.size = size
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = count
	mm.visible_instance_count = 0
	var mat := ShaderMaterial.new()
	mat.shader = shader
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node
