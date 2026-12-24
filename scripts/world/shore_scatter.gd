class_name ShoreScatter
extends Node3D
## Reeds and cattails along the water line and lily pads on the water beside it (#337), from the kit in
## assets/models/meadow. Each cell picks its plant from its own seeded dice, drawn as one MultiMesh per model per
## chunk. Purely visual: no collision, never picked. A chunk is rebuilt when a building, deposit, road, sapling or
## vent changes next to its coast. Unlike MeadowScatter it ignores the scatter density setting: the coast is one cell
## wide, so thinning it would leave it bare.

const KIT_IDS: Array[String] = ["reeds", "cattails", "lily_pads"]
const PADS := "lily_pads"  # rest on water; the other two are rooted on the shore
const CHUNK := 32  # cells per side of the square that shares its MultiMeshes and is rebuilt together
const BANK_CHANCE := 0.75  # share of open shore cells with a clump (#337 asks for 60 % of all shore cells)
const CATTAIL_SHARE := 0.4  # of the clumps; the others are reeds
const PAD_CHANCE := 0.3  # share of the open water cells beside the shore with lily pads
const TOWARD_WATER := Vector2(0.18, 0.4)  # cells from the middle of a shore cell towards its water
const ALONG_SHORE := 0.3  # cells a clump strays sideways, so the clumps do not line up
const PAD_JITTER := 0.1  # cells; more would let pads ride up onto the bank
const SCALE := Vector2(0.85, 1.0)  # of the spec sizes, which the tallest plants keep
const BUILDING_GAP := 1  # cells around a building, point of interest or vent that stay clear
const ROOT_RADIUS_M := {"reeds": 0.17, "cattails": 0.19}  # root collars, half of 0.34 and 0.38 m
const SINK_M := 0.02  # metres a root sits below the lowest ground under it
const PAD_LIFT_M := 0.012  # keeps a pad clear of the drawn water where the bank curves
# The kit's spec colours read nearly black under the game's sun, so instances are lifted, as MeadowScatter does.
const PLANT_LIFT := Color(2.0, 1.8, 1.4)
const SEED_SHORE := 4201  # keeps these dice apart from the other scatters'
const SIDES: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]

var world: World
var terrain: TerrainView
var _meshes := {}  # kit id -> Mesh
var _coast := {}  # chunk -> Array[Vector2i]: its shore cells and the water cells beside them
var _coast_cells := {}  # Vector2i cell -> true, the same cells
var _items := {}  # chunk -> Array[Dictionary] of {id, cell, xform}
var _nodes := {}  # chunk -> Array[MultiMeshInstance3D]
var _vents_shown := false  # did the last build keep clear of the vents?


## With `frames` the plants are placed over several frames, for the loading screen.
func setup(p_world: World, p_terrain: TerrainView, frames: SceneTree = null) -> void:
	world = p_world
	terrain = p_terrain
	name = "ShoreScatter"
	for id in KIT_IDS:
		var model := ModelLoader.instance(MeadowScatter.KIT_DIR + id + ".glb")
		_meshes[id] = ModelLoader.mesh_instances(model)[0].mesh
		model.free()
	_vents_shown = world.vents.enabled
	await FrameBudget.off_main(_find_coast, frames)
	var slice_end := FrameBudget.loading_slice_end()
	for chunk: Vector2i in _coast:
		_build_chunk(chunk)
		if frames != null and FrameBudget.passed(slice_end):
			await frames.process_frame
			slice_end = FrameBudget.loading_slice_end()
	world.building_placed.connect(_on_building_changed)
	world.building_removed.connect(_on_building_changed)
	world.building_upgraded.connect(_on_building_changed)
	world.deposit_depleted.connect(_on_cell_changed)
	world.deposit_restored.connect(_on_cell_changed)
	world.forestry.changed.connect(_on_cell_changed)
	world.roads.changed.connect(_on_cell_changed)
	world.vents.changed.connect(_on_vents_changed)


## Every plant: {id, cell, xform}, chunk by chunk.
func items() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for chunk: Vector2i in _items:
		out.append_array(_items[chunk])
	return out


## Reads the whole map and touches nothing but `_coast` and `_coast_cells`, so `setup` may run it on a worker thread.
func _find_coast() -> void:
	for y in world.gen.grid:
		for x in world.gen.grid:
			var cell := Vector2i(x, y)
			if world.gen.region_at(cell) != WorldGen.Region.SHORE:
				continue
			_add_coast(cell)
			for side in SIDES:
				if world.gen.is_water(cell + side):
					_add_coast(cell + side)


func _add_coast(cell: Vector2i) -> void:
	if _coast_cells.has(cell):
		return
	_coast_cells[cell] = true
	var chunk := cell / CHUNK
	if not _coast.has(chunk):
		_coast[chunk] = [] as Array[Vector2i]
	_coast[chunk].append(cell)


func _on_building_changed(b: Building) -> void:
	_rebuild_around(b.cells())


func _on_cell_changed(cell: Vector2i) -> void:
	_rebuild_around([cell] as Array[Vector2i])


## A load can turn the vents of the map off or on; seeing one changes nothing here.
func _on_vents_changed() -> void:
	if world.vents.enabled != _vents_shown:
		_vents_shown = world.vents.enabled
		_rebuild_around(world.vents.all_cells())


## Rebuilds the chunks whose coast lies within BUILDING_GAP of `cells`; inland changes cost a few lookups.
func _rebuild_around(cells: Array[Vector2i]) -> void:
	var dirty := {}
	for c in cells:
		for dy in range(-BUILDING_GAP, BUILDING_GAP + 1):
			for dx in range(-BUILDING_GAP, BUILDING_GAP + 1):
				var near := c + Vector2i(dx, dy)
				if _coast_cells.has(near):
					dirty[near / CHUNK] = true
	for chunk: Vector2i in dirty:
		_build_chunk(chunk)


## True when nothing on or beside `cell` would be hidden by a plant there.
func _is_open(cell: Vector2i) -> bool:
	if world.gen.deposits.has(cell) or world.roads.has(cell) \
			or world.finds.spots.has(cell) or world.forage.plants.has(cell) \
			or world.forestry.saplings.has(cell) or world.forestry.stumps.has(cell):
		return false
	for dy in range(-BUILDING_GAP, BUILDING_GAP + 1):
		for dx in range(-BUILDING_GAP, BUILDING_GAP + 1):
			var near := cell + Vector2i(dx, dy)
			if world.building_at(near) != null or world.poi.spots.has(near) or world.vents.covers(near):  # hidden like a building
				return false
	return true


func _build_chunk(chunk: Vector2i) -> void:
	var items: Array[Dictionary] = []
	var dice := RandomNumberGenerator.new()
	for cell: Vector2i in _coast[chunk]:
		if not _is_open(cell):
			continue
		dice.seed = hash([world.gen.seed_value, SEED_SHORE, cell])
		if world.gen.is_water(cell):
			if dice.randf() < PAD_CHANCE:
				items.append(_pads(cell, dice))
		elif dice.randf() < BANK_CHANCE:
			items.append(_clump(cell, dice))
	_items[chunk] = items
	_redraw(chunk)


## A reed or cattail clump on a shore cell, near one of its water sides.
func _clump(cell: Vector2i, dice: RandomNumberGenerator) -> Dictionary:
	var wet: Array[Vector2i] = []
	for side in SIDES:
		if world.gen.is_water(cell + side):
			wet.append(side)
	var side := Vector2(wet[dice.randi() % wet.size()])
	var at := Vector2(cell) + Vector2(0.5, 0.5) + side * dice.randf_range(TOWARD_WATER.x, TOWARD_WATER.y) \
			+ side.orthogonal() * dice.randf_range(-ALONG_SHORE, ALONG_SHORE)
	var id := "cattails" if dice.randf() < CATTAIL_SHARE else "reeds"
	var size := dice.randf_range(SCALE.x, SCALE.y)
	# the lowest ground under the collar, so its downhill edge never hangs in the air on a bank
	var reach: float = float(ROOT_RADIUS_M[id]) * size / Space.CELL_M
	var ground := terrain.height_at(at)
	for offset: Vector2i in SIDES:
		ground = minf(ground, terrain.height_at(at + Vector2(offset) * reach))
	var basis := Basis(Vector3.UP, dice.randf() * TAU).scaled(Vector3.ONE * size)
	return {"id": id, "cell": cell, "xform": Transform3D(basis, _to_3d(at, ground - SINK_M))}


## Lily pads on a water cell, tilted to lie flat on the water, which is the sunken terrain mesh.
func _pads(cell: Vector2i, dice: RandomNumberGenerator) -> Dictionary:
	var at := Vector2(cell) + Vector2(0.5, 0.5) \
			+ Vector2(dice.randf_range(-PAD_JITTER, PAD_JITTER), dice.randf_range(-PAD_JITTER, PAD_JITTER))
	var slope_x := terrain.height_at(at + Vector2(0.5, 0.0)) - terrain.height_at(at - Vector2(0.5, 0.0))
	var slope_z := terrain.height_at(at + Vector2(0.0, 0.5)) - terrain.height_at(at - Vector2(0.0, 0.5))
	var normal := Vector3(-slope_x / Space.CELL_M, 1.0, -slope_z / Space.CELL_M).normalized()
	var basis := Basis(Quaternion(Vector3.UP, normal)) * Basis(Vector3.UP, dice.randf() * TAU)
	basis = basis.scaled_local(Vector3.ONE * dice.randf_range(SCALE.x, SCALE.y))
	return {"id": PADS, "cell": cell, "xform": Transform3D(basis, _to_3d(at, terrain.height_at(at) + PAD_LIFT_M))}


func _to_3d(at: Vector2, height: float) -> Vector3:
	return Space.to_3d(at * float(World.TILE), height)


func _redraw(chunk: Vector2i) -> void:
	for node: MultiMeshInstance3D in _nodes.get(chunk, []):
		node.free()
	var made: Array[MultiMeshInstance3D] = []
	for id in KIT_IDS:
		var mine: Array = _items[chunk].filter(func(item: Dictionary) -> bool: return item.id == id)
		if mine.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _meshes[id]
		mm.instance_count = mine.size()
		for i in mine.size():
			mm.set_instance_transform(i, mine[i].xform)
			mm.set_instance_color(i, Color.WHITE if id == PADS else PLANT_LIFT)
		var node := MultiMeshInstance3D.new()
		node.name = "Shore_%d_%d_%s" % [chunk.x, chunk.y, id]
		node.multimesh = mm
		if id == PADS:  # flat on the water: their shadow would not show
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		made.append(node)
	_nodes[chunk] = made
