class_name MeadowScatter
extends Node3D
## Ground cover for the meadow: grass blades, tufts, rosettes and flowers from the meadow kit
## (assets/models/meadow) in dense and sparse patches with open clearings between them. Positions come
## from world-seeded low-frequency noise and per-cell hashes (no grid), drawn as one MultiMesh per kit
## model per 16-cell chunk (edge cover: per 64 cells). Water, deposits, buildings and a margin around the colony stay clear, and a
## chunk is rebuilt when a building or deposit changes. Purely visual: no collision, never picked.
## A second, separate layer ("edge cover") places small stones and a few wildflowers where surfaces
## meet: along the rim of the ColonyYard soil (read from its mask) and on the borders of grass patches.

const CHUNK := 16  # cells per chunk side: the unit that is rebuilt when something changes
const BATCH := 1  # chunks per side of one plant MultiMesh (more would draw more off-screen plants for fewer draw calls)
const EDGE_BATCH := 4  # chunks per side of one edge cover MultiMesh (stones and blossoms are sparse, so big batches are cheap)
const FLOATS := 16  # floats per instance in a MultiMesh buffer: 12 transform (3 rows of 4) and 4 colour
const KIT_DIR := "res://assets/models/meadow/"
## The kit models. weight: share among the plain picks; flower: 1 means only inside flower patches;
## scale: random size range (the meshes are 0.3 to 0.8 m wide); shadow: casts a real shadow (off for all plants:
## 55k tiny casters cost a lot of shadow-pass triangles and their shadows are barely visible).
const KIT := {
	"grass": {"weight": 48, "flower": 0, "scale": Vector2(1.55, 2.65), "shadow": false},
	"tuft": {"weight": 34, "flower": 0, "scale": Vector2(1.35, 2.25), "shadow": false},
	"rosette": {"weight": 16, "flower": 0, "scale": Vector2(1.05, 1.7), "shadow": false},
	"lime": {"weight": 24, "flower": 0, "scale": Vector2(1.2, 1.95), "shadow": false},
	"blossom": {"weight": 24, "flower": 1, "scale": Vector2(1.15, 1.85), "shadow": false},
}
## Region -> share of the full density (regions not listed stay bare).
const REGION_DENSITY := {
	WorldGen.Region.RED_PLAINS: 1.0,
	WorldGen.Region.JUNGLE: 0.55,
	WorldGen.Region.SHORE: 0.35,
}
const PATCH_FREQ := 0.12  # patch noise: about 8 cells between dense and sparse (avoids large bare flats)
const CLUMP_FREQ := 0.24  # finer noise that breaks patches into clusters
const FLOWER_FREQ := 0.09  # noise that decides where flowers grow
const FLOWER_MIN := -0.15  # flower noise above this lets blossoms grow
const CLEARING := -0.48  # patch noise below this is an open clearing
const FULL_AT := 0.08  # patch noise at which the cover is at full density
const MAX_PER_CELL := 19.0  # plants in a full-density cell
const CLUMP_MIX := 0.50  # how much the fine noise modulates density (0 = none)
const BLOCK_MARGIN := 2  # cells around a building that stay open (colony negative space)
const SPAWN_CLEAR := 3  # cells around the crash site that stay open
const EDGE := 0.04  # fraction of a cell kept clear at its border, so a plant never straddles two cells
const SINK_M := 0.02  # metres the roots sit below the ground
const TINT_SUN := Color(1.0, 0.98, 0.78)  # tint in sunny patches
const TINT_SHADE := Color(0.72, 0.98, 0.9)  # tint in shaded patches
const TINT_VALUE := Vector2(0.78, 1.08)  # random brightness range
## Edge cover: small stones (the deposit rock model scaled down) and kit blossoms on surface borders.
const STONE_MODEL := "res://assets/models/deposits/rock.glb"  # swapped for the pebble kit once it exists
const STONE_SCALE := Vector2(0.06, 0.15)  # the rock mesh is 1.4 m wide: 0.08 to 0.21 m pebbles
const STONE_SQUASH := Vector2(0.55, 0.95)  # height relative to width
const STONE_SINK_M := 0.03  # stones sit slightly in the ground
const FLOWER_SCALE := Vector2(0.9, 1.5)  # edge blossoms, relative to the kit size
const YARD_STONES := 2.8  # stones per cell on the sharpest yard rim
const YARD_PATH_STONES := 0.18  # share of that inside the solid yard (small stones on worn ground)
const YARD_FLOWERS := 1.4  # blossoms per cell on the grass side of the yard rim
const PATCH_STONES := 0.55  # stones per cell on the border of a grass patch
const PATCH_FLOWERS := 0.85  # blossoms per cell on the border of a grass patch
const PATCH_EDGE := 0.12  # plant density that counts as the patch border
const PATCH_BAND := 0.12  # and how far from it (in density) the border reaches
const SOIL_MIN := 0.03  # yard opacity that counts as soil being nearby
const MAX_EDGE_ITEMS := 4  # most stones or blossoms in one cell
const BUILDING_GAP := 1  # cells around a building that edge cover keeps clear
const EDGE_SOIL_PAD := 1  # cells around a rebuilt soil tile whose edge cover is refreshed too
const EDGE_REACH := 5  # cells from a building change where edge cover can differ
const SEED_EDGE := 4105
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
var _chunks := {}  # Vector2i batch -> Array of MultiMeshInstance3D (one per kit model, covering BATCH x BATCH chunks)
var _data := {}  # Vector2i chunk -> {kit id -> PackedFloat32Array}: instance buffers, joined into the batch MultiMeshes
var _dirty := {}  # Vector2i batch -> true: batches whose MultiMeshes are rebuilt by _flush_render
var _planted := {}  # Vector2i chunk -> {cell: true} for the cells that hold plants
var _blocked := {}  # Vector2i cell -> number of buildings keeping it open
var _patch: FastNoiseLite
var _clump: FastNoiseLite
var _flower: FastNoiseLite
var _tint: FastNoiseLite
var yard: ColonyYard
var _stone_mesh: Mesh
var _edge: FastNoiseLite  # modulates edge cover so it forms loose groups, not a ring
var _edge_chunks := {}  # Vector2i batch -> Array of MultiMeshInstance3D
var _edge_data := {}  # Vector2i chunk -> {"stone"/"blossom" -> PackedFloat32Array}
var _edge_dirty := {}  # Vector2i batch -> true
var _edge_items := {}  # Vector2i chunk -> Array of {id, cell, pos}
var _edge_pending := {}  # Vector2i chunk -> true, rebuilt at the end of the frame


func setup(p_world: World, p_terrain: TerrainView, p_yard: ColonyYard = null) -> void:
	world = p_world
	terrain = p_terrain
	yard = p_yard
	name = "MeadowScatter"
	_load_kit()
	var s := world.gen.seed_value
	_patch = patch_noise(s)
	_clump = _make_noise(s + SEED_CLUMP, CLUMP_FREQ)
	_flower = _make_noise(s + SEED_FLOWER, FLOWER_FREQ)
	_tint = _make_noise(s + SEED_TINT, PATCH_FREQ)
	_edge = _make_noise(s + SEED_EDGE, CLUMP_FREQ)
	for b: Building in world.buildings.values():
		_set_block(b, 1)
	world.building_placed.connect(_on_building_placed)
	world.building_removed.connect(_on_building_removed)
	world.building_upgrading.connect(_on_building_removed)  # unblock the old footprint,
	world.building_upgraded.connect(_on_building_placed)  # then block the grown one
	world.deposit_depleted.connect(_refresh_cell)
	world.deposit_restored.connect(_refresh_cell)
	world.forestry.changed.connect(_refresh_cell)
	var n := ceili(float(WorldGen.SIZE) / CHUNK)
	for cy in n:
		for cx in n:
			_build_chunk(Vector2i(cx, cy))
	_flush_render()
	if yard != null:
		yard.rebuild_dirty()  # the mask must exist before edge cover reads it
	for cy in n:
		for cx in n:
			_build_edge_chunk(Vector2i(cx, cy))
	_flush_render()
	if yard != null:
		yard.tiles_rebuilt.connect(_on_yard_tiles_rebuilt)


## Rebuilds the plants and edge cover of every chunk from scratch (for tests: must equal the incremental state).
func rebuild_all() -> void:
	for chunk: Vector2i in _data.keys():
		_build_chunk(chunk)
		_build_edge_chunk(chunk)
	_flush_render()


## Number of plants drawn in total (for tests and the frame cost check).
func instance_count() -> int:
	var total := 0
	for chunk: Vector2i in _chunks:
		for mmi: MultiMeshInstance3D in _chunks[chunk]:
			total += mmi.multimesh.instance_count
	return total


## True if a plant may stand in `cell`: land in a meadow region, no deposit, not near a building.
func cell_is_open(cell: Vector2i) -> bool:
	if not REGION_DENSITY.has(world.gen.region_at(cell)) or world.gen.deposits.has(cell) or _blocked.has(cell) or _has_forestry(cell):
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


## The noise behind the dense and open patches; Forage reads it so wild plants grow in the leafy ones.
static func patch_noise(seed_value: int) -> FastNoiseLite:
	return _make_noise(seed_value + SEED_PATCH, PATCH_FREQ)


static func _make_noise(noise_seed: int, freq: float) -> FastNoiseLite:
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
	var stone := ModelLoader.instance(STONE_MODEL)
	var stone_meshes := ModelLoader.mesh_instances(stone)
	if not stone_meshes.is_empty():
		_stone_mesh = stone_meshes[0].mesh
	stone.free()


## Saplings and stumps keep their cell bare, or grass would hide them.
func _has_forestry(cell: Vector2i) -> bool:
	return world.forestry.saplings.has(cell) or world.forestry.stumps.has(cell)


func _on_building_placed(b: Building) -> void:
	_set_block(b, 1)
	_refresh_around(b.cells())
	_queue_edge(b.cells())


func _on_building_removed(b: Building) -> void:
	_set_block(b, -1)
	_refresh_around(b.cells())
	_queue_edge(b.cells())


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
	_queue_edge([cell] as Array[Vector2i])


## Rebuilds every chunk touched by `cells` or the margin around them.
func _refresh_around(cells: Array[Vector2i]) -> void:
	var todo := {}
	for c in cells:
		for dy in [-BLOCK_MARGIN, 0, BLOCK_MARGIN]:
			for dx in [-BLOCK_MARGIN, 0, BLOCK_MARGIN]:
				todo[_chunk_of(c + Vector2i(dx, dy))] = true
	for chunk: Vector2i in todo:
		_build_chunk(chunk)
	_flush_render()


func _chunk_of(cell: Vector2i) -> Vector2i:
	return Vector2i(floori(float(cell.x) / CHUNK), floori(float(cell.y) / CHUNK))


func _hash(cell: Vector2i, k: int) -> int:
	# Bit-avalanche mix so sequential k values don't collide modulo 1024 and stack plants inside a cell.
	var h := ((cell.x * HASH_X) ^ (cell.y * HASH_Y) ^ ((k + world.gen.seed_value) * HASH_K)) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	h = h ^ (h >> 16)
	return h & HASH_MASK


func _hash01(cell: Vector2i, k: int) -> float:
	return float(_hash(cell, k) % 1024) / 1024.0


## Recomputes the plants of one chunk from the current state of the world and marks its batch for a MultiMesh rebuild.
func _build_chunk(chunk: Vector2i) -> void:
	var groups := {}  # kit id -> PackedFloat32Array of instances
	var origin := chunk * CHUNK
	var cells := {}
	for y in range(origin.y, mini(origin.y + CHUNK, WorldGen.SIZE)):
		for x in range(origin.x, mini(origin.x + CHUNK, WorldGen.SIZE)):
			var cell := Vector2i(x, y)
			if cell_is_open(cell):
				if _scatter_cell(cell, groups):
					cells[cell] = true
	_data[chunk] = groups
	_planted[chunk] = cells
	_dirty[_batch_of(chunk)] = true


func _batch_of(chunk: Vector2i, size := BATCH) -> Vector2i:
	return Vector2i(floori(float(chunk.x) / size), floori(float(chunk.y) / size))


## Appends one instance (transform rows, then colour) to an instance buffer.
func _append(buf: PackedFloat32Array, t: Transform3D, c: Color) -> void:
	var b := t.basis
	buf.append_array(PackedFloat32Array([b.x.x, b.y.x, b.z.x, t.origin.x, b.x.y, b.y.y, b.z.y, t.origin.y,
		b.x.z, b.y.z, b.z.z, t.origin.z, c.r, c.g, c.b, c.a]))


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
			groups[id] = PackedFloat32Array()
		_append(groups[id], Transform3D(basis, pos), tint)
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


## Joins the instance buffers of a batch's chunks (in a fixed order, so the result never depends on build order)
## into one MultiMesh per model.
func _make_batch(batch: Vector2i, size: int, ids: Array, data: Dictionary, mesh_of: Callable, prefix: String, shadow: Callable) -> Array[MultiMeshInstance3D]:
	var made: Array[MultiMeshInstance3D] = []
	for id: String in ids:
		var buf := PackedFloat32Array()
		for dy in size:
			for dx in size:
				var groups: Dictionary = data.get(batch * size + Vector2i(dx, dy), {})
				if groups.has(id):
					buf.append_array(groups[id])
		var count := buf.size() / FLOATS
		if count == 0:
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh_of.call(id)
		mm.instance_count = count
		mm.buffer = buf
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "%s_%d_%d_%s" % [prefix, batch.x, batch.y, id]
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow.call(id) \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
		made.append(mmi)
	return made


## Rebuilds the MultiMeshes of every batch whose chunks changed.
func _flush_render() -> void:
	for batch: Vector2i in _dirty:
		for mmi: MultiMeshInstance3D in _chunks.get(batch, []):
			mmi.queue_free()
		_chunks[batch] = _make_batch(batch, BATCH, KIT.keys(), _data, func(id: String) -> Mesh: return _meshes[id],
			"Meadow", func(id: String) -> bool: return KIT[id].shadow)
	_dirty.clear()
	for batch: Vector2i in _edge_dirty:
		for mmi: MultiMeshInstance3D in _edge_chunks.get(batch, []):
			mmi.queue_free()
		_edge_chunks[batch] = _make_batch(batch, EDGE_BATCH, ["stone", "blossom"], _edge_data,
			func(id: String) -> Mesh: return _stone_mesh if id == "stone" else _meshes["blossom"],
			"Edge", func(_id: String) -> bool: return true)
	_edge_dirty.clear()


## Number of edge cover instances (stones and blossoms), for tests.
func edge_count(id: String = "") -> int:
	var total := 0
	for chunk: Vector2i in _edge_items:
		for item: Dictionary in _edge_items[chunk]:
			if id == "" or item.id == id:
				total += 1
	return total


## Every edge cover item of a kind ("stone" or "blossom"): {id, cell, pos} with pos in cell units.
func edge_items(id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for chunk: Vector2i in _edge_items:
		for item: Dictionary in _edge_items[chunk]:
			if item.id == id:
				out.append(item)
	return out


## A stable hash of all edge cover positions, to compare scatters built in different ways.
func edge_hash() -> int:
	var keys: Array = _edge_items.keys()
	keys.sort()
	var h := 0
	for k: Vector2i in keys:
		for item: Dictionary in _edge_items[k]:
			h = hash([h, item.id, item.pos])
	return h


## True if edge cover may stand in `cell`: meadow land off the water line, no deposit, clear of buildings.
func edge_cell_open(cell: Vector2i) -> bool:
	if not REGION_DENSITY.has(world.gen.region_at(cell)) or world.gen.deposits.has(cell) or _has_forestry(cell):
		return false
	for d: Vector2i in World.NEIGHBOURS:
		if world.gen.is_water(cell + d):
			return false
	for dy in range(-BUILDING_GAP, BUILDING_GAP + 1):
		for dx in range(-BUILDING_GAP, BUILDING_GAP + 1):
			if world.building_at(cell + Vector2i(dx, dy)) != null:
				return false
	return true


func _queue_edge(cells: Array[Vector2i]) -> void:
	for c in cells:
		for dy in [-EDGE_REACH, 0, EDGE_REACH]:
			for dx in [-EDGE_REACH, 0, EDGE_REACH]:
				_edge_pending[_chunk_of(c + Vector2i(dx, dy))] = true
	_flush_edge.call_deferred()


## Rebuilds the queued edge chunks once the yard has caught up with the building changes.
func _flush_edge() -> void:
	if _edge_pending.is_empty():
		return
	if yard != null:
		yard.rebuild_dirty()
	for chunk: Vector2i in _edge_pending:
		_build_edge_chunk(chunk)
	_edge_pending.clear()
	_flush_render()


## Trails and rims move with the buildings, so any chunk under a rebuilt soil tile reads new soil.
func _on_yard_tiles_rebuilt(rects: Array[Rect2i]) -> void:
	for rect in rects:
		var r := rect.grow(EDGE_SOIL_PAD)  # cells next to a tile read its soil too
		for cell: Vector2i in [r.position, r.end - Vector2i.ONE]:
			_edge_pending[_chunk_of(cell)] = true
		for cell: Vector2i in [Vector2i(r.position.x, r.end.y - 1), Vector2i(r.end.x - 1, r.position.y)]:
			_edge_pending[_chunk_of(cell)] = true
	if not _edge_pending.is_empty():
		_flush_edge.call_deferred()


func _soil(cell: Vector2i) -> float:
	return yard.soil_at(cell) if yard != null else 0.0


func _build_edge_chunk(chunk: Vector2i) -> void:
	var groups := {}  # "stone" / "blossom" -> PackedFloat32Array of instances
	var items: Array[Dictionary] = []
	var origin := chunk * CHUNK
	for y in range(origin.y, mini(origin.y + CHUNK, WorldGen.SIZE)):
		for x in range(origin.x, mini(origin.x + CHUNK, WorldGen.SIZE)):
			var cell := Vector2i(x, y)
			if edge_cell_open(cell):
				_edge_cell(cell, groups, items)
	_edge_data[chunk] = groups
	_edge_items[chunk] = items
	_edge_dirty[_batch_of(chunk, EDGE_BATCH)] = true


## How many stones and blossoms a cell gets from its surroundings (yard rim, patch border).
func _edge_counts(cell: Vector2i) -> Vector2i:
	var p := Vector2(cell) + Vector2(0.5, 0.5)
	var group := _edge.get_noise_2d(p.x, p.y) * 0.5 + 0.5  # 0..1, uneven groups
	var bloom := _flower.get_noise_2d(p.x, p.y) * 0.5 + 0.5
	var stones := 0.0
	var flowers := 0.0
	var soil := _soil(cell)
	var lo := soil
	var hi := soil
	for d: Vector2i in World.NEIGHBOURS:
		var s := _soil(cell + d)
		lo = minf(lo, s)
		hi = maxf(hi, s)
	if hi > SOIL_MIN:
		var rim := hi - lo
		var inner := smoothstep(0.5, 0.9, lo) * YARD_PATH_STONES
		stones += maxf(rim, inner) * YARD_STONES * (0.3 + 1.4 * group)
		if soil < 0.5:
			flowers += rim * YARD_FLOWERS * (0.4 + 1.2 * bloom)
	var d := density_at(cell)
	var border := 1.0 - clampf(absf(d - PATCH_EDGE) / PATCH_BAND, 0.0, 1.0)
	if border > 0.0 and hi <= SOIL_MIN:
		stones += border * PATCH_STONES * (0.3 + 1.4 * group)
		flowers += border * PATCH_FLOWERS * (0.3 + 1.4 * bloom)
	var ns := mini(int(stones + _hash01(cell, 901)), MAX_EDGE_ITEMS)
	var nf := mini(int(flowers + _hash01(cell, 902)), MAX_EDGE_ITEMS)
	return Vector2i(ns, nf)


func _edge_cell(cell: Vector2i, groups: Dictionary, items: Array[Dictionary]) -> void:
	var n := _edge_counts(cell)
	for i in n.x + n.y:
		var is_stone := i < n.x
		var id := "stone" if is_stone else "blossom"
		if (is_stone and _stone_mesh == null) or (not is_stone and not _meshes.has("blossom")):
			continue
		var k := 950 + i * 7
		var frac := Vector2(_hash01(cell, k), _hash01(cell, k + 1)).clamp(Vector2.ONE * EDGE, Vector2.ONE * (1.0 - EDGE))
		var px := (Vector2(cell) + frac) * float(World.TILE)
		var sink := STONE_SINK_M if is_stone else SINK_M
		var pos := Space.to_3d(px, terrain.height_at_px(px) - sink)
		var yaw := _hash01(cell, k + 2) * TAU
		var tint := Color.WHITE
		var basis: Basis
		if is_stone:
			var s := lerpf(STONE_SCALE.x, STONE_SCALE.y, pow(_hash01(cell, k + 3), 2.0))  # mostly small, a few bigger
			var flat := lerpf(STONE_SQUASH.x, STONE_SQUASH.y, _hash01(cell, k + 4))
			basis = Basis(Vector3.UP, yaw).scaled(Vector3(s, s * flat, s * lerpf(0.75, 1.0, _hash01(cell, k + 5))))
			var v := lerpf(0.72, 1.1, _hash01(cell, k + 6))
			tint = Color(v, v, v)
		else:
			var s := lerpf(FLOWER_SCALE.x, FLOWER_SCALE.y, _hash01(cell, k + 3))
			basis = Basis(Vector3.UP, yaw).scaled(Vector3(s, s * lerpf(0.9, 1.2, _hash01(cell, k + 5)), s))
			tint = Color(1.0, 1.0, 1.0).lerp(TINT_SUN, 0.5) * lerpf(TINT_VALUE.x, TINT_VALUE.y, _hash01(cell, k + 6))
			tint.a = 1.0
		if not groups.has(id):
			groups[id] = PackedFloat32Array()
		_append(groups[id], Transform3D(basis, pos), tint)
		items.append({"id": id, "cell": cell, "pos": Vector2(cell) + frac})
