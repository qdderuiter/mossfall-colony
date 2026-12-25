class_name MeadowScatter
extends Node3D
## Ground cover for the meadow: grass blades, tufts, rosettes and flowers from the meadow kit
## (assets/models/meadow) in dense and sparse patches with open clearings between them. Positions come
## from world-seeded low-frequency noise and per-cell hashes (no grid), drawn as one MultiMesh per kit
## model per 16-cell chunk (edge cover: per 64 cells). Water, deposits, buildings and a margin around the colony stay clear, and a
## chunk is rebuilt when a building or deposit changes. Purely visual: no collision, never picked.
## A second, separate layer ("edge cover") places small stones and a few wildflowers where surfaces
## meet: along the rim of the ColonyYard soil (read from its mask) and on the borders of grass patches.
## A third layer frames the meadow with palms (scenery only, not the harvestable tree_palm deposits): small clusters
## on the edge of the colony clearing, on thin meadow fringes and beside tree groups, well clear of pod and buildings.
## Rebuilds after a change are queued and done a few rows per frame within FrameBudget (#616), plants first, edge cover
## once the yard soil is done; the counts and hashes below finish the queue first.

const CHUNK := 16  # cells per chunk side: the unit that is rebuilt when something changes
const BATCH := 1  # chunks per side of one plant MultiMesh (more would draw more off-screen plants for fewer draw calls)
const EDGE_BATCH := 4  # chunks per side of one edge cover MultiMesh (stones and blossoms are sparse, so big batches are cheap)
const FLOATS := 16  # floats per instance in a MultiMesh buffer: 12 transform (3 rows of 4) and 4 colour
const KIT_DIR := "res://assets/models/meadow/"
## The kit models. weight: share among the loose picks (0: only grows in clumps); flower: 1 means only inside
## flower patches; scale: random size range; height: extra vertical stretch; hue: tint over the model's colours;
## shadow: casts a real shadow (off for all plants: 55k tiny casters cost a lot of shadow-pass triangles and
## their shadows are barely visible). Scale and height keep every plant inside the sizes of the #498 spec, e.g.
## a grass clump 0.25 to 0.42 m wide and 0.14 to 0.28 m high; change them together with the mesh sizes.
const KIT := {
	"grass": {"weight": 46, "flower": 0, "scale": Vector2(0.95, 1.2), "height": 1.58, "hue": Color(1.22, 1.1, 0.8), "shadow": false},
	"tuft": {"weight": 24, "flower": 0, "scale": Vector2(0.51, 0.71), "height": 0.94, "hue": Color(1.12, 1.05, 0.85), "shadow": false},
	"rosette": {"weight": 0, "flower": 0, "scale": Vector2(0.71, 0.91), "height": 1.35, "hue": Color(1.4, 1.3, 1.15), "shadow": false},
	"lime": {"weight": 20, "flower": 0, "scale": Vector2(0.48, 0.66), "height": 1.28, "hue": Color(1.1, 1.05, 0.9), "shadow": false},
	"blossom": {"weight": 18, "flower": 1, "scale": Vector2(1.15, 1.25), "height": 0.95, "hue": Color.WHITE, "shadow": false},
}
const CLUMP_CHANCE := 0.42  # share of full-density cells that grow a leafy clump
const CLUMP_CHANCE_DENSE := 0.95  # the same inside the thickets, where the clump noise is above THICKET_MIN
const THICKET_MIN := 0.22
const CLUMP_PLANTS := Vector2i(3, 7)  # fewest and most plants in a clump
const CLUMP_RADIUS := 0.23  # cells from a clump's middle to its outermost plant's root
const CLUMP_OLIVE_SHARE := 0.4  # clumps of olive leaves; the others are teal
const CLUMP_OLIVE := Color(5.5, 1.6, 0.3)  # turns the teal rosette leaves olive
const CLUMP_LIME_EVERY := 3  # every third plant of an olive clump is a small lime, for a ragged outline
const CLUMP_KEY := 500  # first per-cell hash key of a clump's plants, clear of the loose plants' keys
const THIN_SCALE := 0.9  # plant size at the thinnest density, relative to the densest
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
const CLEARING := -0.48  # Forage grows wild plants above this patch noise: gameplay, so art tuning leaves it alone
const COVER_CLEARING := -0.65  # patch noise below this is an open clearing in the ground cover
const FULL_AT := -0.2  # patch noise at which the cover is at full density
const MAX_PER_CELL := 22.0  # loose plants in a full-density cell
const CLUMP_MIX := 0.50  # how much the fine noise modulates density (0 = none)
const BLOCK_MARGIN := 2  # cells around a building or vent that stay open (colony negative space)
const SPAWN_CLEAR := 3  # cells around the crash site that stay open
const EDGE := 0.04  # fraction of a cell kept clear at its border, so a plant never straddles two cells
const SINK_M := 0.02  # metres the roots sit below the ground
const TINT_SUN := Color(1.0, 0.98, 0.78)  # tint in sunny patches
const TINT_SHADE := Color(0.72, 0.98, 0.9)  # tint in shaded patches
const TINT_VALUE := Vector2(0.78, 1.08)  # random brightness range
## Edge cover: small stones (a faceted boulder scaled down) and kit blossoms on surface borders.
const STONE_MODEL := "res://assets/models/meadow/edge_stone.glb"  # swapped for the pebble kit once it exists
const STONE_SCALE := Vector2(0.06, 0.15)  # the rock mesh is 1.4 m wide: 0.08 to 0.21 m pebbles
const STONE_SQUASH := Vector2(0.55, 0.95)  # height relative to width
const STONE_SINK_M := 0.03  # stones sit slightly in the ground
const FLOWER_SCALE := Vector2(0.95, 1.18)  # edge blossoms, relative to the kit size: stems stay 0.10 to 0.20 m
const YARD_STONES := 2.8  # stones per cell on the sharpest yard rim
const YARD_PATH_STONES := 0.18  # share of that inside the solid yard (small stones on worn ground)
const YARD_FLOWERS := 1.4  # blossoms per cell on the grass side of the yard rim
const PATCH_STONES := 0.55  # stones per cell on the border of a grass patch
const PATCH_FLOWERS := 0.85  # blossoms per cell on the border of a grass patch
const PATCH_EDGE := 0.12  # plant density that counts as the patch border
const PATCH_BAND := 0.12  # and how far from it (in density) the border reaches
const SOIL_MIN := 0.03  # yard opacity that counts as soil being nearby
const MAX_EDGE_ITEMS := 4  # most stones or blossoms in one cell
const BUILDING_GAP := 1  # cells around a building or vent that edge cover keeps clear
const EDGE_SOIL_PAD := 1  # cells around a rebuilt soil tile whose edge cover is refreshed too
const EDGE_REACH := 5  # cells from a building change where edge cover can differ
const SEED_EDGE := 4105
const SEED_PATCH := 4101  # noise seed offsets
const SEED_CLUMP := 4102
const SEED_FLOWER := 4103
const SEED_TINT := 4104
## Highlands layer: clustered mineral pebbles (pebbles.glb + sparse small edge_stone.glb) and hardy low flora.
## Kept separate from REGION_DENSITY and yard edge cover so PR #535's meadow and yard values stay untouched.
const PEBBLE_MODEL := "res://assets/models/meadow/pebbles.glb"
const HIGHLAND_BATCH := 4  # chunks per side per MultiMesh batch (keeps draw calls low across the 256x256 map)
const HIGHLAND_PEBBLE_FREQ := 0.16  # scree drift noise (~6 cells across)
const HIGHLAND_PEBBLE_MIN := -0.18  # below this stays open bare ground between drifts
const HIGHLAND_PEBBLE_FULL := 0.42
const HIGHLAND_MAX_PEBBLES := 5.0  # pebble chip clusters per cell at peak scree density
const HIGHLAND_PEBBLE_SCALE := Vector2(0.95, 2.35)  # pebbles.glb spans ~0.35 m wide
const HIGHLAND_PEBBLE_SQUASH := Vector2(0.65, 1.05)
const HIGHLAND_PEBBLE_SINK_M := 0.015
const HIGHLAND_STONE_SCALE := Vector2(0.08, 0.19)  # small angular scree chips from rock.glb
const HIGHLAND_STONE_SQUASH := Vector2(0.45, 0.85)
const HIGHLAND_STONE_CHANCE := 0.55  # share of dense pebble cells that add a larger shadow-casting chip
const HIGHLAND_STONE_THRESHOLD := 0.45  # pebble density above which scree chips join the drift
const HIGHLAND_PEBBLE_TINT_A := Color(0.76, 0.70, 0.60)  # warm muted ochre-slate (never bleached cream)
const HIGHLAND_PEBBLE_TINT_B := Color(0.56, 0.55, 0.53)  # cool dark slate-grey
const HIGHLAND_PEBBLE_VALUE := Vector2(0.64, 0.96)
const HIGHLAND_FLORA_FREQ := 0.13  # sparse wind-swept flora pockets (~7-8 cells across)
const HIGHLAND_FLORA_MIN := -0.05  # roughly half of open highland cells stay rocky and bare
const HIGHLAND_FLORA_FULL := 0.45
const HIGHLAND_MAX_FLORA := 7.0  # much sparser than the meadow's 19/cell
const HIGHLAND_FLORA_BIAS := 0.30  # share of pebble drift noise mixed in so flora shelters by stones
const HIGHLAND_KIT := {
	"tuft": {"weight": 38, "flower": 0, "scale": Vector2(0.95, 1.55)},
	"grass": {"weight": 30, "flower": 0, "scale": Vector2(0.90, 1.45)},
	"rosette": {"weight": 18, "flower": 0, "scale": Vector2(0.80, 1.30)},
	"lime": {"weight": 8, "flower": 0, "scale": Vector2(0.80, 1.25)},
	"blossom": {"weight": 6, "flower": 1, "scale": Vector2(1.50, 2.00)},
}
const HIGHLAND_TINT_OLIVE := Color(0.76, 0.72, 0.54)  # desaturated olive-lichen, avoids lime/cream glare
const HIGHLAND_TINT_RUST := Color(0.80, 0.58, 0.42)  # warm russet echoing golden highland trees
const HIGHLAND_TINT_VALUE := Vector2(0.62, 0.90)
const HIGHLAND_CLUSTER_SPREAD := 0.36  # max offset (cells) of each pebble from its cell's drift anchor
const HIGHLAND_MAX_ITEMS := 12  # cap per cell (pebbles + stones + flora)
const HIGHLAND_IDS := ["pebbles", "stone", "tuft", "grass", "rosette", "lime", "blossom"]
const SEED_HIGHLAND_PEBBLE := 4106
const SEED_HIGHLAND_FLORA := 4107
const SEED_HIGHLAND_TINT := 4108
## Palm framing. A canopy reaches about two cells out and hides roughly two cells behind it.
const PALM_PATH := "res://assets/models/trees/%s.glb"
const PALM_IDS: Array[String] = ["palm_tall", "palm_leaning", "palm_pup"]
const PALM_GRID := 6  # cells per side of the square that holds at most one cluster
const PALM_BATCH := 4  # chunks per side per MultiMesh batch
const PALM_CLEAR_CELLS := 7.0  # no palm trunk nearer the crash pod than this
const PALM_RING_CELLS := 13.0  # out to here is the edge of the colony clearing, inside the 1.25 zoom view
const PALM_FRONT_GAP := 4  # cells south of a building or point of interest (toward the camera) without palms
const PALM_SIDE_GAP := 2  # cells on its other sides: about a canopy
const PALM_DEPOSIT_GAP := 1  # cells around a deposit without palms, so none hides what can be mined
const PALM_GROVE_REACH := 4  # a tree deposit this many cells away makes the spot a tree group
const PALM_FRINGE_DENSITY := 0.3  # ground cover thinner than this is a meadow fringe
const PALM_RING_CHANCE := 0.14  # share of clearing-edge cells with a cluster: per cell, as rocks there block many
const PALM_GROVE_CHANCE := 0.6  # share of squares beyond the edge that grow a cluster, by kind of site
const PALM_FRINGE_CHANCE := 0.3
const PALM_PUPS := Vector2i(1, 2)  # fewest and most pups at the foot of a palm
const PALM_PUP_REACH := Vector2(0.7, 1.3)  # cells from the palm to a pup
const PALM_SCALE := Vector2(0.7, 0.9)  # of the 3.4 to 4 m GLBs, so framing stays near silo height
const PALM_KEY := 2000  # first per-anchor hash key, clear of the plant and stone keys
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
var _blocked := {}  # Vector2i cell -> number of building and vent cells keeping it open
var _vents_shown := false  # do the vents count in _blocked?
var _paved := {}  # Vector2i cell -> true: a stone path of MilestoneDecor lies here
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
var _edge_pending := {}  # Vector2i chunk -> true: edge chunks rebuilt once the yard soil is done
var _plant_pending := {}  # Vector2i chunk -> true: chunks whose plants wait for a rebuild
var _plant_job := {}  # the chunk being rebuilt row by row (see _chunk_job), {} when none
var _pebble_mesh: Mesh
var _pebble_mat: StandardMaterial3D  # matte vertex-colour material so stones never sway in wind
var _highland_pebble: FastNoiseLite
var _highland_flora: FastNoiseLite
var _highland_tint: FastNoiseLite
var _highland_chunks := {}  # Vector2i batch -> Array of MultiMeshInstance3D
var _highland_data := {}  # Vector2i chunk -> {id -> PackedFloat32Array}
var _highland_dirty := {}  # Vector2i batch -> true
var _highland_items := {}  # Vector2i chunk -> Array of {id, cell, pos}
var _applied_scatter_density := 1.0
var _palm_meshes := {}  # palm id -> Mesh
var _palm_chunks := {}  # Vector2i batch -> Array of MultiMeshInstance3D
var _palm_data := {}  # Vector2i chunk -> {palm id -> PackedFloat32Array}
var _palm_items := {}  # Vector2i chunk -> Array of {id, cell, pos}
var _palm_dirty := {}  # Vector2i batch -> true
var _palm_pending := {}  # Vector2i chunk -> true: chunks whose palms wait for a rebuild


## With `frames` the wait for the worker threads lets frames through, for the loading screen.
func setup(p_world: World, p_terrain: TerrainView, p_yard: ColonyYard = null, frames: SceneTree = null) -> void:
	world = p_world
	terrain = p_terrain
	yard = p_yard
	name = "MeadowScatter"
	_applied_scatter_density = clampf(GameSettings.scatter_density, 0.0, 1.0)
	_load_kit()
	var s := world.gen.seed_value
	_patch = patch_noise(s)
	_clump = _make_noise(s + SEED_CLUMP, CLUMP_FREQ)
	_flower = _make_noise(s + SEED_FLOWER, FLOWER_FREQ)
	_tint = _make_noise(s + SEED_TINT, PATCH_FREQ)
	_edge = _make_noise(s + SEED_EDGE, CLUMP_FREQ)
	_highland_pebble = _make_noise(s + SEED_HIGHLAND_PEBBLE, HIGHLAND_PEBBLE_FREQ)
	_highland_flora = _make_noise(s + SEED_HIGHLAND_FLORA, HIGHLAND_FLORA_FREQ)
	_highland_tint = _make_noise(s + SEED_HIGHLAND_TINT, HIGHLAND_FLORA_FREQ)
	for b: Building in world.buildings.values():
		_set_block(b.cells(), 1)
	_vents_shown = world.vents.enabled
	if _vents_shown:
		_set_block(world.vents.all_cells(), 1)
	world.building_placed.connect(_on_building_placed)
	world.building_removed.connect(_on_building_removed)
	world.building_upgrading.connect(_on_building_removed)  # unblock the old footprint,
	world.building_upgraded.connect(_on_building_placed)  # then block the grown one
	world.deposit_depleted.connect(_refresh_cell)
	world.deposit_restored.connect(_refresh_cell)
	world.forestry.changed.connect(_refresh_cell)
	world.roads.changed.connect(_refresh_cell)
	world.vents.changed.connect(_on_vents_changed)
	var chunks := _all_chunks()
	for job: Dictionary in await _scatter_once("meadow plants", _plant_inputs, chunks, _scatter_chunk, frames):
		_store_chunk(job)
		_store_highland(job.chunk, job.highland)
		_store_palms(job.chunk, job.palms)
	_flush_render()
	if frames != null:
		await frames.process_frame
	if yard != null:  # the mask must exist before edge cover reads it
		if frames != null:
			await yard.rebuild_dirty_over(frames)
		else:
			yard.rebuild_dirty()
	for edge: Dictionary in await _scatter_once("meadow edge", _edge_inputs, chunks, _scatter_edge, frames):
		_store_edge(edge)
	_flush_render()
	if yard != null:
		yard.tiles_rebuilt.connect(_on_yard_tiles_rebuilt)
	GameSettings.add_listener(_on_graphics_changed)


func _process(_delta: float) -> void:
	_work_until(FrameBudget.deadline())


## Does every queued rebuild now: the yard soil, then plants and edge cover.
func finish_pending() -> void:
	if yard != null:
		yard.rebuild_dirty()
	_work_until(FrameBudget.NONE)


## Rebuilds queued plant chunks row by row, then queued edge chunks once the yard soil is done, until `deadline`.
func _work_until(deadline: int) -> void:
	while not (_plant_job.is_empty() and _plant_pending.is_empty()) and not FrameBudget.passed(deadline):
		if _plant_job.is_empty():
			var chunk: Vector2i = _plant_pending.keys()[0]
			_plant_pending.erase(chunk)
			_plant_job = _chunk_job(chunk)
		if _step_chunk(_plant_job, deadline):
			_build_highland_chunk(_plant_job.chunk)
			_build_palm_chunk(_plant_job.chunk)
			_plant_job = {}
	for chunk: Vector2i in _palm_pending.keys():
		if FrameBudget.passed(deadline):
			break
		_build_palm_chunk(chunk)
		_palm_pending.erase(chunk)
	if yard == null or not yard.is_busy():
		for chunk: Vector2i in _edge_pending.keys():
			if FrameBudget.passed(deadline):
				break
			_build_edge_chunk(chunk)
			_edge_pending.erase(chunk)
	_flush_render()


func _exit_tree() -> void:
	GameSettings.remove_listener(_on_graphics_changed)


func _on_graphics_changed() -> void:
	var target := clampf(GameSettings.scatter_density, 0.0, 1.0)
	if not is_equal_approx(target, _applied_scatter_density):
		_applied_scatter_density = target
		rebuild_all()


## Rebuilds the plants, edge cover and highland scatter of every chunk from scratch (for tests: must equal the incremental state).
func rebuild_all() -> void:
	_plant_pending.clear()
	_plant_job = {}
	_edge_pending.clear()
	_palm_pending.clear()
	for chunk: Vector2i in _data.keys():
		_build_chunk(chunk)
		_build_edge_chunk(chunk)
		_build_highland_chunk(chunk)
		_build_palm_chunk(chunk)
	_flush_render()


## Every chunk of the map, row by row.
func _all_chunks() -> Array[Vector2i]:
	var chunks: Array[Vector2i] = []
	var n := ceili(float(world.gen.grid) / CHUNK)
	for cy in n:
		for cx in n:
			chunks.append(Vector2i(cx, cy))
	return chunks


## `_scatter_all`, or its results for an earlier boot with the same `inputs` (see WorldReuse). A boot behind a loading
## screen always makes its own, because its frames must go by meanwhile.
func _scatter_once(kind: String, inputs: Callable, chunks: Array[Vector2i], scatter: Callable, frames: SceneTree) -> Array[Dictionary]:
	if frames != null or not WorldReuse.on:
		return await _scatter_all(chunks, scatter, frames)
	return WorldReuse.take(kind, inputs.call(), func() -> Array[Dictionary]:
		var results: Array[Dictionary] = await _scatter_all(chunks, scatter, null)  # without frames it never waits
		_freeze(results)  # every later boot gets these same results
		return results)


## Everything `_scatter_chunk` reads besides constants and the kit. What it reads from now on belongs in here too, or a
## test can get the plants of another world.
func _plant_inputs() -> Array:
	var gen := world.gen
	return [gen.seed_value, gen.grid, gen.spawn_cell, hash(gen.regions), hash(gen.deposits), terrain.height_hash(),
		_applied_scatter_density, _blocked.keys(), _paved.keys(), world.roads.cells.keys(),
		world.buildings.values().map(func(b: Building) -> Array: return b.cells()),
		world.forestry.saplings.keys(), world.forestry.stumps.keys(), world.poi.spots.keys(),
		world.vents.all_cells() if world.vents.enabled else []]


## The same for `_scatter_edge`, which also reads the soil of the yard.
func _edge_inputs() -> Array:
	return _plant_inputs() + [yard.soil_hash() if yard != null else 0]


## Makes `value` and all that it holds read-only.
static func _freeze(value: Variant) -> void:
	if value is Dictionary:
		value.make_read_only()
		value.values().map(_freeze)
	elif value is Array:
		value.make_read_only()
		value.map(_freeze)


## Runs `scatter` (chunk -> Dictionary) for every chunk on the worker threads and returns the results in chunk
## order, so the first frame does not wait on one core (#689). `scatter` may only read: the world, the yard and
## this node must not change until this returns. The caller stores the results.
func _scatter_all(chunks: Array[Vector2i], scatter: Callable, frames: SceneTree) -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	results.resize(chunks.size())
	var task := func(i: int) -> void: results[i] = scatter.call(chunks[i])
	# high priority: nothing else can happen until the scatter is done
	var group := WorkerThreadPool.add_group_task(task, chunks.size(), -1, true)
	while frames != null and not WorkerThreadPool.is_group_task_completed(group):
		await frames.process_frame
	WorkerThreadPool.wait_for_group_task_completion(group)
	return results


## The plant job of `chunk` run to the end, with its highland scatter under "highland".
func _scatter_chunk(chunk: Vector2i) -> Dictionary:
	var job := _chunk_job(chunk)
	_scatter_rows(job, FrameBudget.NONE)
	job.highland = _scatter_highland(chunk)
	job.palms = _scatter_palms(chunk)
	return job


## Number of plants drawn in total (for tests and the frame cost check).
func instance_count() -> int:
	finish_pending()
	var total := 0
	for chunk: Vector2i in _chunks:
		for mmi: MultiMeshInstance3D in _chunks[chunk]:
			total += mmi.multimesh.instance_count
	return total


## True if a plant may stand in `cell`: land in a meadow region, no deposit, not near a building or vent.
func cell_is_open(cell: Vector2i) -> bool:
	if not REGION_DENSITY.has(world.gen.region_at(cell)) or world.gen.deposits.has(cell) or _blocked.has(cell) or _paved.has(cell) or world.roads.has(cell) or _has_forestry(cell):
		return false
	if maxi(absi(cell.x - world.gen.spawn_cell.x), absi(cell.y - world.gen.spawn_cell.y)) <= SPAWN_CLEAR:
		return false
	for d: Vector2i in World.NEIGHBOURS:  # keep off the water line
		if world.gen.is_water(cell + d):
			return false
	return true


## Keeps the plants off `cells`, and lets them back where the paths were before.
func set_paved(cells: Array) -> void:
	var before := _paved
	_paved = {}
	for c: Vector2i in cells:
		_paved[c] = true
	for c: Vector2i in before.keys() + _paved.keys():
		if before.has(c) != _paved.has(c):
			_plant_pending[_chunk_of(c)] = true


## Cells (not instances) that currently hold plants, for tests.
func planted_cells() -> Dictionary:
	finish_pending()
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
	var pebbles := ModelLoader.instance(PEBBLE_MODEL)
	var pebble_meshes := ModelLoader.mesh_instances(pebbles)
	if not pebble_meshes.is_empty():
		_pebble_mesh = pebble_meshes[0].mesh
	pebbles.free()
	for id in PALM_IDS:
		var palm := ModelLoader.instance(PALM_PATH % id)
		var palm_meshes := ModelLoader.mesh_instances(palm)
		if not palm_meshes.is_empty():
			_palm_meshes[id] = palm_meshes[0].mesh
		palm.free()
	_pebble_mat = StandardMaterial3D.new()
	_pebble_mat.vertex_color_use_as_albedo = true
	_pebble_mat.roughness = 0.92
	_pebble_mat.metallic = 0.0
	_pebble_mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX


## Saplings and stumps keep their cell bare, or grass would hide them.
func _has_forestry(cell: Vector2i) -> bool:
	return world.forestry.saplings.has(cell) or world.forestry.stumps.has(cell)


func _on_building_placed(b: Building) -> void:
	_change_block(b.cells(), 1)


func _on_building_removed(b: Building) -> void:
	_change_block(b.cells(), -1)


## A load can turn the vents of the map off or on; seeing one changes nothing here.
func _on_vents_changed() -> void:
	if world.vents.enabled != _vents_shown:
		_vents_shown = world.vents.enabled
		_change_block(world.vents.all_cells(), 1 if _vents_shown else -1)


func _change_block(cells: Array[Vector2i], delta: int) -> void:
	_set_block(cells, delta)
	_refresh_around(cells)
	_refresh_palms(cells)
	_queue_edge(cells)


func _set_block(cells: Array[Vector2i], delta: int) -> void:
	for c in cells:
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
	_refresh_palms([cell] as Array[Vector2i])
	_queue_edge([cell] as Array[Vector2i])


## Queues every chunk touched by `cells` or the margin around them for a rebuild.
func _refresh_around(cells: Array[Vector2i]) -> void:
	for c in cells:
		for dy in [-BLOCK_MARGIN, 0, BLOCK_MARGIN]:
			for dx in [-BLOCK_MARGIN, 0, BLOCK_MARGIN]:
				_plant_pending[_chunk_of(c + Vector2i(dx, dy))] = true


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
	_step_chunk(_chunk_job(chunk), FrameBudget.NONE)


## A plant rebuild of `chunk` that has not started: groups is kit id -> PackedFloat32Array of instances, cells the
## planted cells, y the next row (from the chunk's top).
func _chunk_job(chunk: Vector2i) -> Dictionary:
	return {"chunk": chunk, "y": 0, "groups": {}, "cells": {}}


## Scatters the rows of `job` until `deadline`; true once the chunk is done and its batch marked for a MultiMesh rebuild.
func _step_chunk(job: Dictionary, deadline: int) -> bool:
	if not _scatter_rows(job, deadline):
		return false
	_store_chunk(job)
	return true


## Fills `job` row by row until `deadline`; true once every row is done. Changes nothing but `job`.
func _scatter_rows(job: Dictionary, deadline: int) -> bool:
	var chunk: Vector2i = job.chunk
	var groups: Dictionary = job.groups
	var cells: Dictionary = job.cells
	var origin := chunk * CHUNK
	while origin.y + int(job.y) < mini(origin.y + CHUNK, world.gen.grid):
		if FrameBudget.passed(deadline):
			return false
		var y := origin.y + int(job.y)
		for x in range(origin.x, mini(origin.x + CHUNK, world.gen.grid)):
			var cell := Vector2i(x, y)
			if cell_is_open(cell):
				if _scatter_cell(cell, groups):
					cells[cell] = true
		job.y = int(job.y) + 1
	return true


func _store_chunk(job: Dictionary) -> void:
	var chunk: Vector2i = job.chunk
	_data[chunk] = job.groups
	_planted[chunk] = job.cells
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
	var d := smoothstep(COVER_CLEARING, FULL_AT, patch)
	d *= 1.0 - CLUMP_MIX + CLUMP_MIX * (_clump.get_noise_2d(p.x, p.y) * 0.5 + 0.5) * 2.0
	return clampf(d * float(REGION_DENSITY[world.gen.region_at(cell)]), 0.0, 1.0)


func _scatter_cell(cell: Vector2i, groups: Dictionary) -> bool:
	var d := density_at(cell)
	if d <= 0.0:
		return false
	var n := int(d * MAX_PER_CELL * _applied_scatter_density + _hash01(cell, 1))
	var p := Vector2(cell) + Vector2(0.5, 0.5)
	var flowers := _flower.get_noise_2d(p.x, p.y) > FLOWER_MIN
	for i in n:
		var k := 10 + i * 7
		var frac := Vector2(_hash01(cell, k), _hash01(cell, k + 1)).clamp(Vector2.ONE * EDGE, Vector2.ONE * (1.0 - EDGE))
		var id := _pick(_hash01(cell, k + 2), flowers)
		_plant(cell, groups, id, frac, k, d, KIT[id].hue)
	var clumped := _scatter_clump(cell, d, groups)
	return n > 0 or clumped


## A leafy clump of a few overlapping teal or olive rosettes in some cells; true if `cell` got one.
func _scatter_clump(cell: Vector2i, d: float, groups: Dictionary) -> bool:
	var p := Vector2(cell) + Vector2(0.5, 0.5)
	var chance := CLUMP_CHANCE_DENSE if _clump.get_noise_2d(p.x, p.y) > THICKET_MIN else CLUMP_CHANCE
	if _hash01(cell, 2) >= chance * d * _applied_scatter_density:
		return false
	var count := CLUMP_PLANTS.x + _hash(cell, 3) % (CLUMP_PLANTS.y - CLUMP_PLANTS.x + 1)
	var margin := EDGE + CLUMP_RADIUS
	var middle := Vector2(_hash01(cell, 4), _hash01(cell, 5)) * (1.0 - 2.0 * margin) + Vector2.ONE * margin
	var olive := _hash01(cell, 6) < CLUMP_OLIVE_SHARE
	for i in count:
		var k := CLUMP_KEY + i * 8
		var offset := Vector2.from_angle(_hash01(cell, k) * TAU) * sqrt(_hash01(cell, k + 1)) * CLUMP_RADIUS
		var id := "lime" if olive and i % CLUMP_LIME_EVERY == 1 else "rosette"
		var hue: Color = KIT[id].hue
		if olive and id == "rosette":
			hue = CLUMP_OLIVE
		_plant(cell, groups, id, middle + offset, k, d, hue)
	return true


## Adds one `id` plant at `frac` of `cell` to `groups`; `k` picks its hashes, so two plants never share one.
func _plant(cell: Vector2i, groups: Dictionary, id: String, frac: Vector2, k: int, d: float, hue: Color) -> void:
	var p := Vector2(cell) + Vector2(0.5, 0.5)
	var spec: Dictionary = KIT[id]
	var sc: Vector2 = spec.scale
	var s := lerpf(sc.x, sc.y, _hash01(cell, k + 3)) * lerpf(THIN_SCALE, 1.0, d)
	var px := (Vector2(cell) + frac) * float(World.TILE)
	var pos := Space.to_3d(px, terrain.height_at_px(px) - SINK_M)
	var basis := Basis(Vector3.UP, _hash01(cell, k + 4) * TAU).scaled(Vector3(s, s * float(spec.height) * lerpf(0.85, 1.2, _hash01(cell, k + 5)), s))
	var shade := _tint.get_noise_2d(p.x, p.y) * 0.5 + 0.5
	var tint := TINT_SUN.lerp(TINT_SHADE, clampf(shade + (_hash01(cell, k + 6) - 0.5) * 0.4, 0.0, 1.0))
	tint *= lerpf(TINT_VALUE.x, TINT_VALUE.y, _hash01(cell, k + 7)) * hue
	tint.a = 1.0
	if not groups.has(id):
		groups[id] = PackedFloat32Array()
	_append(groups[id], Transform3D(basis, pos), tint)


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
func _make_batch(batch: Vector2i, size: int, ids: Array, data: Dictionary, mesh_of: Callable, prefix: String, shadow: Callable, material_of := Callable()) -> Array[MultiMeshInstance3D]:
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
		if material_of.is_valid():
			var mat: Material = material_of.call(id)
			if mat != null:
				mmi.material_override = mat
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
			"Edge", func(id: String) -> bool: return id == "stone")  # blossoms are small plants: no shadow
	_edge_dirty.clear()
	for batch: Vector2i in _highland_dirty:
		for mmi: MultiMeshInstance3D in _highland_chunks.get(batch, []):
			mmi.queue_free()
		_highland_chunks[batch] = _make_batch(batch, HIGHLAND_BATCH, HIGHLAND_IDS, _highland_data,
			_highland_mesh_of, "Highland", func(id: String) -> bool: return id == "stone",
			func(id: String) -> Material: return _pebble_mat if id == "pebbles" else null)
	_highland_dirty.clear()
	for batch: Vector2i in _palm_dirty:
		for mmi: MultiMeshInstance3D in _palm_chunks.get(batch, []):
			mmi.queue_free()
		_palm_chunks[batch] = _make_batch(batch, PALM_BATCH, PALM_IDS, _palm_data,
			func(id: String) -> Mesh: return _palm_meshes[id], "Palms", func(_id: String) -> bool: return true)
	_palm_dirty.clear()


## Every framing palm: {id, cell, pos} with pos in cell units.
func palm_items() -> Array[Dictionary]:
	finish_pending()
	var out: Array[Dictionary] = []
	for chunk: Vector2i in _palm_items:
		out.append_array(_palm_items[chunk])
	return out


## The chance that a cluster grows on `cell` (per cell on the clearing edge, per square beyond it): 0 unless it is on the edge of the colony clearing, in a tree
## group or on a meadow fringe.
func palm_site_chance(cell: Vector2i) -> float:
	var from_pod := Vector2(cell - world.gen.spawn_cell).length()
	if from_pod < PALM_CLEAR_CELLS or not REGION_DENSITY.has(world.gen.region_at(cell)):
		return 0.0
	if _on_clearing_edge(cell):
		return PALM_RING_CHANCE
	if _near_deposit(cell, PALM_GROVE_REACH, true):
		return PALM_GROVE_CHANCE
	return PALM_FRINGE_CHANCE if density_at(cell) < PALM_FRINGE_DENSITY else 0.0


func _on_clearing_edge(cell: Vector2i) -> bool:
	return Vector2(cell - world.gen.spawn_cell).length() <= PALM_RING_CELLS


## True if a framing palm may stand in `cell`: meadow land off the water line, clear of pod, deposits, buildings,
## points of interest and vents.
func palm_cell_open(cell: Vector2i) -> bool:
	if not REGION_DENSITY.has(world.gen.region_at(cell)) or _has_forestry(cell) or _paved.has(cell) or world.roads.has(cell) \
			or Vector2(cell - world.gen.spawn_cell).length() < PALM_CLEAR_CELLS or _near_deposit(cell, PALM_DEPOSIT_GAP):
		return false
	for d: Vector2i in World.NEIGHBOURS:
		if world.gen.is_water(cell + d):
			return false
	for dy in range(-PALM_FRONT_GAP, PALM_SIDE_GAP + 1):  # negative dy: the building is north of the palm
		for dx in range(-PALM_SIDE_GAP, PALM_SIDE_GAP + 1):
			var near := cell + Vector2i(dx, dy)
			if world.building_at(near) != null or world.poi.spots.has(near) or world.vents.covers(near):  # hidden like a building
				return false
	return true


func _near_deposit(cell: Vector2i, reach: int, trees_only := false) -> bool:
	for dy in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var d: Dictionary = world.gen.deposits.get(cell + Vector2i(dx, dy), {})
			if not d.is_empty() and (not trees_only or Items.is_tree(d.type)):
				return true
	return false


## Queues every chunk whose palm clusters `cells` can reach.
func _refresh_palms(cells: Array[Vector2i]) -> void:
	var reach := PALM_FRONT_GAP + ceili(PALM_PUP_REACH.y)  # a pup stands away from its chunk's palm
	for c in cells:
		for dy in [-reach, 0, reach]:
			for dx in [-reach, 0, reach]:
				_palm_pending[_chunk_of(c + Vector2i(dx, dy))] = true


func _build_palm_chunk(chunk: Vector2i) -> void:
	_store_palms(chunk, _scatter_palms(chunk))


func _store_palms(chunk: Vector2i, palms: Dictionary) -> void:
	_palm_items[chunk] = palms.items
	if _palm_data.get(chunk) == palms.groups:
		return  # most building changes move no palm: keep the MultiMeshes
	_palm_data[chunk] = palms.groups
	_palm_dirty[_batch_of(chunk, PALM_BATCH)] = true


## The palm clusters anchored in `chunk` as {groups, items}. Changes nothing, so it can run on a worker thread.
func _scatter_palms(chunk: Vector2i) -> Dictionary:
	var groups := {}
	var items: Array[Dictionary] = []
	var area := Rect2i(chunk * CHUNK, Vector2i.ONE * CHUNK)
	var first := area.position / PALM_GRID
	var last := (area.end - Vector2i.ONE) / PALM_GRID
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var square := Vector2i(x, y)
			var anchor := square * PALM_GRID + Vector2i(_hash(square, PALM_KEY) % PALM_GRID, _hash(square, PALM_KEY + 1) % PALM_GRID)
			if area.has_point(anchor) and world.gen.in_bounds(anchor) and not _on_clearing_edge(anchor) \
					and _hash01(square, PALM_KEY + 2) < palm_site_chance(anchor):
				_palm_cluster(anchor, groups, items)
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var cell := Vector2i(x, y)
			if _on_clearing_edge(cell) and _hash01(cell, PALM_KEY + 2) < palm_site_chance(cell):
				_palm_cluster(cell, groups, items)
	return {"groups": groups, "items": items}


## One full palm on `anchor` with a pup or two at its foot.
func _palm_cluster(anchor: Vector2i, groups: Dictionary, items: Array[Dictionary]) -> void:
	var centre := Vector2(anchor) + Vector2(0.5, 0.5)
	var pups := PALM_PUPS.x + _hash(anchor, PALM_KEY + 3) % (PALM_PUPS.y - PALM_PUPS.x + 1)
	for i in 1 + pups:
		var k := PALM_KEY + 10 + i * 5
		var id := "palm_pup" if i > 0 else PALM_IDS[_hash(anchor, k) % 2]  # the first two ids are the full palms
		var at := centre
		if i > 0:
			at += Vector2.from_angle(_hash01(anchor, k) * TAU) * lerpf(PALM_PUP_REACH.x, PALM_PUP_REACH.y, _hash01(anchor, k + 1))
		var cell := Vector2i(at.floor())
		if not palm_cell_open(cell):
			if i == 0:
				return  # no pups without their palm
			continue
		var s := lerpf(PALM_SCALE.x, PALM_SCALE.y, _hash01(anchor, k + 2))
		var px := at * float(World.TILE)
		var xf := Transform3D(Basis(Vector3.UP, _hash01(anchor, k + 3) * TAU).scaled(Vector3.ONE * s),
			Space.to_3d(px, terrain.height_at_px(px) - SINK_M))
		if not groups.has(id):
			groups[id] = PackedFloat32Array()
		_append(groups[id], xf, Color.WHITE)
		items.append({"id": id, "cell": cell, "pos": at})


## Number of edge cover instances (stones and blossoms), for tests.
func edge_count(id: String = "") -> int:
	finish_pending()
	var total := 0
	for chunk: Vector2i in _edge_items:
		for item: Dictionary in _edge_items[chunk]:
			if id == "" or item.id == id:
				total += 1
	return total


## Every edge cover item of a kind ("stone" or "blossom"): {id, cell, pos} with pos in cell units.
func edge_items(id: String) -> Array[Dictionary]:
	finish_pending()
	var out: Array[Dictionary] = []
	for chunk: Vector2i in _edge_items:
		for item: Dictionary in _edge_items[chunk]:
			if item.id == id:
				out.append(item)
	return out


## A stable hash of all edge cover positions, to compare scatters built in different ways.
func edge_hash() -> int:
	finish_pending()
	var keys: Array = _edge_items.keys()
	keys.sort()
	var h := 0
	for k: Vector2i in keys:
		for item: Dictionary in _edge_items[k]:
			h = hash([h, item.id, item.pos])
	return h


## True if edge cover may stand in `cell`: meadow land off the water line, no deposit, clear of buildings and vents.
func edge_cell_open(cell: Vector2i) -> bool:
	if not REGION_DENSITY.has(world.gen.region_at(cell)) or world.gen.deposits.has(cell) or world.roads.has(cell) or _has_forestry(cell):
		return false
	for d: Vector2i in World.NEIGHBOURS:
		if world.gen.is_water(cell + d):
			return false
	for dy in range(-BUILDING_GAP, BUILDING_GAP + 1):
		for dx in range(-BUILDING_GAP, BUILDING_GAP + 1):
			var near := cell + Vector2i(dx, dy)
			if world.building_at(near) != null or world.vents.covers(near):
				return false
	return true


func _queue_edge(cells: Array[Vector2i]) -> void:
	for c in cells:
		for dy in [-EDGE_REACH, 0, EDGE_REACH]:
			for dx in [-EDGE_REACH, 0, EDGE_REACH]:
				_edge_pending[_chunk_of(c + Vector2i(dx, dy))] = true


## Trails and rims move with the buildings, so any chunk under a rebuilt soil tile reads new soil.
func _on_yard_tiles_rebuilt(rects: Array[Rect2i]) -> void:
	for rect in rects:
		var r := rect.grow(EDGE_SOIL_PAD)  # cells next to a tile read its soil too
		for cell: Vector2i in [r.position, r.end - Vector2i.ONE]:
			_edge_pending[_chunk_of(cell)] = true
		for cell: Vector2i in [Vector2i(r.position.x, r.end.y - 1), Vector2i(r.end.x - 1, r.position.y)]:
			_edge_pending[_chunk_of(cell)] = true


func _soil(cell: Vector2i) -> float:
	return yard.soil_at(cell) if yard != null else 0.0


func _build_edge_chunk(chunk: Vector2i) -> void:
	_store_edge(_scatter_edge(chunk))


## The edge cover of `chunk` as {chunk, groups, items}. Changes nothing, so it can run on a worker thread.
func _scatter_edge(chunk: Vector2i) -> Dictionary:
	var groups := {}  # "stone" / "blossom" -> PackedFloat32Array of instances
	var items: Array[Dictionary] = []
	var origin := chunk * CHUNK
	for y in range(origin.y, mini(origin.y + CHUNK, world.gen.grid)):
		for x in range(origin.x, mini(origin.x + CHUNK, world.gen.grid)):
			var cell := Vector2i(x, y)
			if edge_cell_open(cell):
				_edge_cell(cell, groups, items)
	return {"chunk": chunk, "groups": groups, "items": items}


func _store_edge(edge: Dictionary) -> void:
	var chunk: Vector2i = edge.chunk
	_edge_data[chunk] = edge.groups
	_edge_items[chunk] = edge.items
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


## True if highland pebbles or flora may stand in `cell`: highland land off the water line, no deposit or forestry, clear of buildings and vents.
func highland_cell_open(cell: Vector2i) -> bool:
	if world.gen.region_at(cell) != WorldGen.Region.HIGHLANDS or world.gen.deposits.has(cell) or _has_forestry(cell):
		return false
	for d: Vector2i in World.NEIGHBOURS:
		if world.gen.is_water(cell + d):
			return false
	for dy in range(-BUILDING_GAP, BUILDING_GAP + 1):
		for dx in range(-BUILDING_GAP, BUILDING_GAP + 1):
			var near := cell + Vector2i(dx, dy)
			if world.building_at(near) != null or world.vents.covers(near):
				return false
	return true


## Number of highland pebbles, stones or flora instances (empty `id` counts all).
func highland_count(id: String = "") -> int:
	finish_pending()
	var total := 0
	for chunk: Vector2i in _highland_items:
		for item: Dictionary in _highland_items[chunk]:
			if id == "" or item.id == id:
				total += 1
	return total


## Every highland scatter item of a kind (or all when `id` is empty): {id, cell, pos} in cell units.
func highland_items(id: String = "") -> Array[Dictionary]:
	finish_pending()
	var out: Array[Dictionary] = []
	for chunk: Vector2i in _highland_items:
		for item: Dictionary in _highland_items[chunk]:
			if id == "" or item.id == id:
				out.append(item)
	return out


## A stable hash of all highland pebble and flora positions, for determinism and rebuild checks.
func highland_hash() -> int:
	finish_pending()
	var keys: Array = _highland_items.keys()
	keys.sort()
	var h := 0
	for k: Vector2i in keys:
		for item: Dictionary in _highland_items[k]:
			h = hash([h, item.id, item.pos])
	return h


## Local pebble cluster density (0..1) in a highland cell.
func highland_pebble_density(cell: Vector2i) -> float:
	var p := Vector2(cell) + Vector2(0.5, 0.5)
	return smoothstep(HIGHLAND_PEBBLE_MIN, HIGHLAND_PEBBLE_FULL, _highland_pebble.get_noise_2d(p.x, p.y))


## Local sparse flora density (0..1) in a highland cell, slightly favouring sheltered rocky pockets.
func highland_flora_density(cell: Vector2i) -> float:
	var p := Vector2(cell) + Vector2(0.5, 0.5)
	var base := _highland_flora.get_noise_2d(p.x, p.y)
	var rock := _highland_pebble.get_noise_2d(p.x, p.y)
	return smoothstep(HIGHLAND_FLORA_MIN, HIGHLAND_FLORA_FULL, lerpf(base, rock, HIGHLAND_FLORA_BIAS))


func _highland_mesh_of(id: String) -> Mesh:
	if id == "pebbles":
		return _pebble_mesh
	if id == "stone":
		return _stone_mesh
	return _meshes.get(id) as Mesh


func _pick_highland_flora(roll: float, flowers: bool) -> String:
	var total := 0
	for id: String in HIGHLAND_KIT:
		var spec: Dictionary = HIGHLAND_KIT[id]
		if int(spec.flower) == 0 or flowers:
			total += int(spec.weight)
	var at := roll * total
	for id: String in HIGHLAND_KIT:
		var spec: Dictionary = HIGHLAND_KIT[id]
		if int(spec.flower) == 0 or flowers:
			at -= int(spec.weight)
			if at < 0.0:
				return id
	return "tuft"


func _build_highland_chunk(chunk: Vector2i) -> void:
	_store_highland(chunk, _scatter_highland(chunk))


## The highland scatter of `chunk` as {groups, items}. Changes nothing, so it can run on a worker thread.
func _scatter_highland(chunk: Vector2i) -> Dictionary:
	var groups := {}
	var items: Array[Dictionary] = []
	var origin := chunk * CHUNK
	for y in range(origin.y, mini(origin.y + CHUNK, world.gen.grid)):
		for x in range(origin.x, mini(origin.x + CHUNK, world.gen.grid)):
			var cell := Vector2i(x, y)
			if highland_cell_open(cell):
				_highland_cell(cell, groups, items)
	return {"groups": groups, "items": items}


func _store_highland(chunk: Vector2i, highland: Dictionary) -> void:
	_highland_data[chunk] = highland.groups
	_highland_items[chunk] = highland.items
	_highland_dirty[_batch_of(chunk, HIGHLAND_BATCH)] = true


func _highland_cell(cell: Vector2i, groups: Dictionary, items: Array[Dictionary]) -> void:
	var pd := highland_pebble_density(cell)
	var fd := highland_flora_density(cell)
	if pd <= 0.0 and fd <= 0.0:
		return
	var n_pebbles := int(pd * HIGHLAND_MAX_PEBBLES + _hash01(cell, 1201)) if pd > 0.0 else 0
	var n_stones := 1 if (pd >= HIGHLAND_STONE_THRESHOLD and _hash01(cell, 1202) < HIGHLAND_STONE_CHANCE * pd) else 0
	var n_flora := int(fd * HIGHLAND_MAX_FLORA * _applied_scatter_density + _hash01(cell, 1203)) if fd > 0.0 else 0
	var total := mini(n_pebbles + n_stones + n_flora, HIGHLAND_MAX_ITEMS)
	n_pebbles = mini(n_pebbles, total)
	n_stones = mini(n_stones, total - n_pebbles)
	n_flora = mini(n_flora, total - n_pebbles - n_stones)
	# Each drift cell gets its own hashed anchor so pebbles form tight irregular pockets instead of a grid.
	var anchor := Vector2(_hash01(cell, 1204), _hash01(cell, 1205)).clamp(Vector2(0.18, 0.18), Vector2(0.82, 0.82))
	var p := Vector2(cell) + Vector2(0.5, 0.5)
	var shade := _highland_tint.get_noise_2d(p.x, p.y) * 0.5 + 0.5
	var flowers := fd > 0.55 and _flower.get_noise_2d(p.x, p.y) > 0.1
	for i in n_pebbles + n_stones + n_flora:
		var k := 1300 + i * 9
		var id: String
		var frac: Vector2
		var sink := SINK_M
		var basis: Basis
		var tint := Color.WHITE
		if i < n_pebbles:
			id = "pebbles"
			if _pebble_mesh == null:
				continue
			var ang := _hash01(cell, k) * TAU
			var dist := sqrt(_hash01(cell, k + 1)) * HIGHLAND_CLUSTER_SPREAD
			frac = (anchor + Vector2.from_angle(ang) * dist).clamp(Vector2.ONE * EDGE, Vector2.ONE * (1.0 - EDGE))
			var s := lerpf(HIGHLAND_PEBBLE_SCALE.x, HIGHLAND_PEBBLE_SCALE.y, pow(_hash01(cell, k + 2), 1.6))
			var flat := lerpf(HIGHLAND_PEBBLE_SQUASH.x, HIGHLAND_PEBBLE_SQUASH.y, _hash01(cell, k + 3))
			basis = Basis(Vector3.UP, _hash01(cell, k + 4) * TAU).scaled(Vector3(s, s * flat, s * lerpf(0.75, 1.15, _hash01(cell, k + 5))))
			tint = HIGHLAND_PEBBLE_TINT_A.lerp(HIGHLAND_PEBBLE_TINT_B, _hash01(cell, k + 6))
			tint *= lerpf(HIGHLAND_PEBBLE_VALUE.x, HIGHLAND_PEBBLE_VALUE.y, _hash01(cell, k + 7))
			tint.a = 1.0
			sink = HIGHLAND_PEBBLE_SINK_M
		elif i < n_pebbles + n_stones:
			id = "stone"
			if _stone_mesh == null:
				continue
			var ang := _hash01(cell, k) * TAU
			var dist := _hash01(cell, k + 1) * HIGHLAND_CLUSTER_SPREAD * 0.8
			frac = (anchor + Vector2.from_angle(ang) * dist).clamp(Vector2.ONE * EDGE, Vector2.ONE * (1.0 - EDGE))
			var s := lerpf(HIGHLAND_STONE_SCALE.x, HIGHLAND_STONE_SCALE.y, pow(_hash01(cell, k + 2), 1.8))
			var flat := lerpf(HIGHLAND_STONE_SQUASH.x, HIGHLAND_STONE_SQUASH.y, _hash01(cell, k + 3))
			basis = Basis(Vector3.UP, _hash01(cell, k + 4) * TAU).scaled(Vector3(s, s * flat, s * lerpf(0.7, 1.05, _hash01(cell, k + 5))))
			tint = HIGHLAND_PEBBLE_TINT_A.lerp(HIGHLAND_PEBBLE_TINT_B, _hash01(cell, k + 6))
			tint *= lerpf(HIGHLAND_PEBBLE_VALUE.x, HIGHLAND_PEBBLE_VALUE.y, _hash01(cell, k + 7))
			tint.a = 1.0
			sink = STONE_SINK_M
		else:
			id = _pick_highland_flora(_hash01(cell, k + 2), flowers)
			if not _meshes.has(id):
				continue
			frac = Vector2(_hash01(cell, k), _hash01(cell, k + 1)).clamp(Vector2.ONE * EDGE, Vector2.ONE * (1.0 - EDGE))
			var spec: Dictionary = HIGHLAND_KIT[id]
			var sc: Vector2 = spec.scale
			var s := lerpf(sc.x, sc.y, _hash01(cell, k + 3)) * lerpf(0.75, 1.0, fd)
			basis = Basis(Vector3.UP, _hash01(cell, k + 4) * TAU).scaled(Vector3(s, s * lerpf(0.8, 1.15, _hash01(cell, k + 5)), s))
			tint = HIGHLAND_TINT_OLIVE.lerp(HIGHLAND_TINT_RUST, clampf(shade + (_hash01(cell, k + 6) - 0.5) * 0.45, 0.0, 1.0))
			tint *= lerpf(HIGHLAND_TINT_VALUE.x, HIGHLAND_TINT_VALUE.y, _hash01(cell, k + 7))
			tint.a = 1.0
			sink = SINK_M
		var px := (Vector2(cell) + frac) * float(World.TILE)
		var pos := Space.to_3d(px, terrain.height_at_px(px) - sink)
		if not groups.has(id):
			groups[id] = PackedFloat32Array()
		_append(groups[id], Transform3D(basis, pos), tint)
		items.append({"id": id, "cell": cell, "pos": Vector2(cell) + frac})
