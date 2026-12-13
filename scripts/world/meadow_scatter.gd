class_name MeadowScatter
extends Node3D
## Ground cover for the meadow: grass blades, tufts, rosettes and flowers from the meadow kit
## (assets/models/meadow) in dense and sparse patches with open clearings between them. Positions come
## from world-seeded low-frequency noise and per-cell hashes (no grid), drawn as one MultiMesh per kit
## model per 16-cell chunk. Water, deposits, buildings and a margin around the colony stay clear, and a
## chunk is rebuilt when a building or deposit changes. Purely visual: no collision, never picked.

const CHUNK := 16  # cells per chunk side
const KIT_DIR := "res://assets/models/meadow/"
## The kit models. weight: share among the plain picks; flower: 1 means only inside flower patches;
## scale: random size range (the meshes are 0.3 to 0.8 m wide); shadow: casts a real shadow.
const KIT := {
	"grass": {"weight": 46, "flower": 0, "scale": Vector2(1.3, 2.2), "shadow": false},
	"tuft": {"weight": 30, "flower": 0, "scale": Vector2(1.1, 1.8), "shadow": false},
	"rosette": {"weight": 14, "flower": 0, "scale": Vector2(0.9, 1.5), "shadow": true},
	"lime": {"weight": 20, "flower": 0, "scale": Vector2(1.0, 1.6), "shadow": true},
	"blossom": {"weight": 16, "flower": 1, "scale": Vector2(1.0, 1.6), "shadow": true},
}
## Region -> share of the full density (regions not listed stay bare).
const REGION_DENSITY := {
	WorldGen.Region.RED_PLAINS: 1.0,
	WorldGen.Region.JUNGLE: 0.55,
	WorldGen.Region.SHORE: 0.35,
}
const PATCH_FREQ := 0.055  # patch noise: about 18 cells between dense and sparse
const CLUMP_FREQ := 0.19  # finer noise that breaks patches into clusters
const FLOWER_FREQ := 0.09  # noise that decides where flowers grow
const FLOWER_MIN := 0.25  # flower noise above this lets blossoms grow
const CLEARING := -0.12  # patch noise below this is an open clearing
const FULL_AT := 0.35  # patch noise at which the cover is at full density
const MAX_PER_CELL := 9.0  # plants in a full-density cell
const CLUMP_MIX := 0.85  # how much the fine noise modulates density (0 = none)
const BLOCK_MARGIN := 2  # cells around a building that stay open (colony negative space)
const SPAWN_CLEAR := 3  # cells around the crash site that stay open
const EDGE := 0.04  # fraction of a cell kept clear at its border, so a plant never straddles two cells
const SINK_M := 0.02  # metres the roots sit below the ground
const TINT_SUN := Color(1.0, 0.98, 0.78)  # tint in sunny patches
const TINT_SHADE := Color(0.72, 0.98, 0.9)  # tint in shaded patches
const TINT_VALUE := Vector2(0.78, 1.08)  # random brightness range
const SEED_PATCH := 4101  # noise seed offsets
const SEED_CLUMP := 4102
const SEED_FLOWER := 4103
const SEED_TINT := 4104
const HASH_X := 73856093
const HASH_Y := 19349663
const HASH_K := 83492791
const HASH_MASK := 0xFFFFFF

var world: World
var terrain: TerrainView
var _meshes := {}  # kit id -> Mesh
var _chunks := {}  # Vector2i chunk -> Array of MultiMeshInstance3D
var _planted := {}  # Vector2i chunk -> {cell: true} for the cells that hold plants
var _blocked := {}  # Vector2i cell -> number of buildings keeping it open
var _patch: FastNoiseLite
var _clump: FastNoiseLite
var _flower: FastNoiseLite
var _tint: FastNoiseLite


func setup(p_world: World, p_terrain: TerrainView) -> void:
	world = p_world
	terrain = p_terrain
	name = "MeadowScatter"
	_load_kit()
	var s := world.gen.seed_value
	_patch = _make_noise(s + SEED_PATCH, PATCH_FREQ)
	_clump = _make_noise(s + SEED_CLUMP, CLUMP_FREQ)
	_flower = _make_noise(s + SEED_FLOWER, FLOWER_FREQ)
	_tint = _make_noise(s + SEED_TINT, PATCH_FREQ)
	for b: Building in world.buildings.values():
		_set_block(b, 1)
	world.building_placed.connect(_on_building_placed)
	world.building_removed.connect(_on_building_removed)
	world.deposit_depleted.connect(_refresh_cell)
	world.deposit_restored.connect(_refresh_cell)
	var n := ceili(float(WorldGen.SIZE) / CHUNK)
	for cy in n:
		for cx in n:
			_build_chunk(Vector2i(cx, cy))


## Number of plants drawn in total (for tests and the frame cost check).
func instance_count() -> int:
	var total := 0
	for chunk: Vector2i in _chunks:
		for mmi: MultiMeshInstance3D in _chunks[chunk]:
			total += mmi.multimesh.instance_count
	return total


## True if a plant may stand in `cell`: land in a meadow region, no deposit, not near a building.
func cell_is_open(cell: Vector2i) -> bool:
	if not REGION_DENSITY.has(world.gen.region_at(cell)) or world.gen.deposits.has(cell) or _blocked.has(cell):
		return false
	if maxi(absi(cell.x - world.gen.spawn_cell.x), absi(cell.y - world.gen.spawn_cell.y)) <= SPAWN_CLEAR:
		return false
	for d: Vector2i in World.NEIGHBOURS:  # keep off the water line
		if world.gen.is_water(cell + d):
			return false
	return true


## Cells (not instances) that currently hold plants, for tests.
func planted_cells() -> Dictionary:
	var out := {}
	for chunk: Vector2i in _planted:
		out.merge(_planted[chunk])
	return out


func _make_noise(noise_seed: int, freq: float) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = noise_seed
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_octaves = 2
	return n


func _load_kit() -> void:
	for id: String in KIT:
		var model := ModelLoader.instance(KIT_DIR + id + ".glb")
		var meshes := ModelLoader.mesh_instances(model)
		if not meshes.is_empty():
			_meshes[id] = meshes[0].mesh
		model.free()


func _on_building_placed(b: Building) -> void:
	_set_block(b, 1)
	_refresh_around(b.cells())


func _on_building_removed(b: Building) -> void:
	_set_block(b, -1)
	_refresh_around(b.cells())


func _set_block(b: Building, delta: int) -> void:
	for c in b.cells():
		for dy in range(-BLOCK_MARGIN, BLOCK_MARGIN + 1):
			for dx in range(-BLOCK_MARGIN, BLOCK_MARGIN + 1):
				var k := c + Vector2i(dx, dy)
				var n: int = _blocked.get(k, 0) + delta
				if n > 0:
					_blocked[k] = n
				else:
					_blocked.erase(k)


func _refresh_cell(cell: Vector2i) -> void:
	_refresh_around([cell] as Array[Vector2i])


## Rebuilds every chunk touched by `cells` or the margin around them.
func _refresh_around(cells: Array[Vector2i]) -> void:
	var todo := {}
	for c in cells:
		for dy in [-BLOCK_MARGIN, 0, BLOCK_MARGIN]:
			for dx in [-BLOCK_MARGIN, 0, BLOCK_MARGIN]:
				todo[_chunk_of(c + Vector2i(dx, dy))] = true
	for chunk: Vector2i in todo:
		_build_chunk(chunk)


func _chunk_of(cell: Vector2i) -> Vector2i:
	return Vector2i(floori(float(cell.x) / CHUNK), floori(float(cell.y) / CHUNK))


func _hash(cell: Vector2i, k: int) -> int:
	return ((cell.x * HASH_X) ^ (cell.y * HASH_Y) ^ ((k + world.gen.seed_value) * HASH_K)) & HASH_MASK


func _hash01(cell: Vector2i, k: int) -> float:
	return float(_hash(cell, k) % 1024) / 1024.0


## Rebuilds the MultiMeshes of one chunk from the current state of the world.
func _build_chunk(chunk: Vector2i) -> void:
	for mmi: MultiMeshInstance3D in _chunks.get(chunk, []):
		mmi.queue_free()
	var groups := {}  # kit id -> Array of {t: Transform3D, c: Color}
	var origin := chunk * CHUNK
	var cells := {}
	for y in range(origin.y, mini(origin.y + CHUNK, WorldGen.SIZE)):
		for x in range(origin.x, mini(origin.x + CHUNK, WorldGen.SIZE)):
			var cell := Vector2i(x, y)
			if cell_is_open(cell):
				if _scatter_cell(cell, groups):
					cells[cell] = true
	var made: Array[MultiMeshInstance3D] = []
	for id: String in groups:
		made.append(_make_instance(chunk, id, groups[id]))
	_chunks[chunk] = made
	_planted[chunk] = cells


## Density of the cover in a cell, 0 in clearings and up to 1 in dense patches.
func density_at(cell: Vector2i) -> float:
	var p := Vector2(cell) + Vector2(0.5, 0.5)
	var patch := _patch.get_noise_2d(p.x, p.y)
	var d := smoothstep(CLEARING, FULL_AT, patch)
	d *= 1.0 - CLUMP_MIX + CLUMP_MIX * (_clump.get_noise_2d(p.x, p.y) * 0.5 + 0.5) * 2.0
	return clampf(d * float(REGION_DENSITY[world.gen.region_at(cell)]), 0.0, 1.0)


func _scatter_cell(cell: Vector2i, groups: Dictionary) -> bool:
	var d := density_at(cell)
	if d <= 0.0:
		return false
	var n := int(d * MAX_PER_CELL + _hash01(cell, 1))
	var p := Vector2(cell) + Vector2(0.5, 0.5)
	var flowers := _flower.get_noise_2d(p.x, p.y) > FLOWER_MIN
	var shade := _tint.get_noise_2d(p.x, p.y) * 0.5 + 0.5
	for i in n:
		var k := 10 + i * 7
		var frac := Vector2(_hash01(cell, k), _hash01(cell, k + 1)).clamp(Vector2.ONE * EDGE, Vector2.ONE * (1.0 - EDGE))
		var id := _pick(_hash01(cell, k + 2), flowers)
		var spec: Dictionary = KIT[id]
		var sc: Vector2 = spec.scale
		var s := lerpf(sc.x, sc.y, _hash01(cell, k + 3)) * lerpf(0.7, 1.0, d)
		var px := (Vector2(cell) + frac) * float(World.TILE)
		var pos := Space.to_3d(px, terrain.height_at_px(px) - SINK_M)
		var basis := Basis(Vector3.UP, _hash01(cell, k + 4) * TAU).scaled(Vector3(s, s * lerpf(0.85, 1.2, _hash01(cell, k + 5)), s))
		var tint := TINT_SUN.lerp(TINT_SHADE, clampf(shade + (_hash01(cell, k + 6) - 0.5) * 0.4, 0.0, 1.0))
		tint *= lerpf(TINT_VALUE.x, TINT_VALUE.y, _hash01(cell, k + 7))
		tint.a = 1.0
		if not groups.has(id):
			groups[id] = []
		groups[id].append({"t": Transform3D(basis, pos), "c": tint})
	return n > 0


## A kit id by weight; flower models only count when `flowers` is true.
func _pick(roll: float, flowers: bool) -> String:
	var total := 0
	for id: String in KIT:
		if int(KIT[id].flower) == 0 or flowers:
			total += int(KIT[id].weight)
	var at := roll * total
	for id: String in KIT:
		if int(KIT[id].flower) == 0 or flowers:
			at -= int(KIT[id].weight)
			if at < 0.0:
				return id
	return "grass"


func _make_instance(chunk: Vector2i, id: String, list: Array) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _meshes[id]
	mm.instance_count = list.size()
	for i in list.size():
		mm.set_instance_transform(i, list[i].t)
		mm.set_instance_color(i, list[i].c)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Meadow_%d_%d_%s" % [chunk.x, chunk.y, id]
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if KIT[id].shadow \
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	return mmi
