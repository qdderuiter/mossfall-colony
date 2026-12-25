class_name ColonyYard
extends Node3D
## One shared worn-soil yard under all buildings, drawn as a few Decals on the terrain. A low-res
## mask is built per 12-cell tile from the footprints (soft union of distance falloffs, wobbled by
## noise so close buildings share one yard); the decal texture adds a ragged rim with grassy recesses,
## mottled earth and pebbles. Deterministic from footprints + world seed, so demolishing,
## rebuilding and loading give the same result. Decals only paint terrain chunks (render layer
## TerrainView.RENDER_LAYER), never models, deposits, plants or colonists, and never water cells.
## Dirty tiles are drawn on WorkerThreadPool threads from a snapshot of the footprints and trails (#616: placing a
## machine hitched the game), and so is the joining of the tiles into decal textures; rebuild_dirty() waits for them.

const NODE_NAME := "ColonyYard"
const TILE_CELLS := 12  # cells per decal tile side
const PAD_CELLS := 3  # mask margin around a tile so neighbours blend; at least REACH_OUT + wobble
const MASK_PPC := 4  # mask pixels per cell
const TEX_PPC := 32  # decal texture pixels per cell: 4.6 cm, so a small pebble still spans two
const REACH_IN := 0.15  # soil is solid this far (cells) from a footprint
const REACH_OUT := 0.90  # and fades to nothing at this distance
const DIST_WOBBLE := 0.30  # cells; noise added to the distance so the yard has bays and lobes
const WOBBLE_FREQ := 0.55  # noise cycles per cell for the wobble
const EDGE_NOISE := 0.32  # how far (in mask units) rim noise moves the soil edge
const EDGE_FREQ := 1.3  # rim noise frequency (per cell)
const RECESS_FREQ := 0.45  # low-frequency grassy recess noise (per cell)
const RECESS_AMOUNT := 0.35
const FRAY_NOISE := 0.3  # extra rim noise (mask units) that tears the edge into small tongues
const FRAY_FREQ := 5.0  # its frequency (per cell)
const EDGE_LO := 0.42  # mask value where soil starts to show
const EDGE_HI := 0.62  # and where it is fully opaque
const MAX_ALPHA := 0.92  # densest soil still lets a little grass through
const ROAD_SOIL_CUT := 0.8  # share of the soil taken off a road: the rest dusts its surface, so road and trail blend
const DIRT_DARK := Color(0.42, 0.29, 0.18)  # warm packed earth
const DIRT_LIGHT := Color(0.67, 0.51, 0.33)  # drier packed dirt
const TONE_FREQ := 2.1  # dirt tone noise (per cell)
const MOTTLE_FREQ := 7.0  # finer blotches on top of it (per cell)
const GRIT_CHANCE := 0.09  # share of soil pixels nudged lighter or darker, the grain of the earth
const GRIT_SHIFT := 0.14
const PEBBLE_GRID := 0.2  # cells per side of a square that holds at most one pebble
const PEBBLE_CHANCE := 0.34  # share of those squares that do
const PEBBLE_RADIUS := Vector2(0.026, 0.07)  # cells; most are small
const PEBBLE_COLORS: Array[Color] = [Color(0.74, 0.65, 0.52), Color(0.56, 0.53, 0.50), Color(0.35, 0.26, 0.18)]
const PEBBLE_RELIEF := 0.28  # brightness swing from the lit top-left to the shaded bottom-right
const PEBBLE_SHADOW := 0.7  # brightness of the soil in a pebble's shadow
const TRAIL_RADIUS := 17.0  # cells from the colony centre within which deposits get a trail
const TRAIL_MAX := 6  # most trails per yard (the crash site counts as one)
const TRAIL_BUCKET := 5  # deposits in one bucket of this many cells share a trail
const TRAIL_STOP := 1.6  # cells a trail stops short of its target
const TRAIL_STEP := 1.0  # cells between polyline points
const TRAIL_MEANDER := 1.1  # cells; sideways drift of a winding trail
const TRAIL_MEANDER_FREQ := 0.28  # drift noise cycles per cell along the trail
const TRAIL_HALF_MIN := 0.16  # half width (cells) of the thinnest stretch
const TRAIL_HALF_MAX := 0.32  # and of the widest
const TRAIL_FEATHER := 0.22  # cells over which a trail edge fades
const TRAIL_STRENGTH := 0.82  # peak mask value of a trail (a bit under the packed yard)
const TRAIL_GAP_FREQ := 0.8  # noise (per cell) that breaks a trail into worn and grassy stretches
const TRAIL_MIN_LEN := 2.5  # shorter trails are dropped
const DEPTH_M := 2.4  # projection depth, centred on the ground height at the tile centre
const FADE_M := 0.4  # upper and lower fade of the projection
const NOISE_SEED := 4242  # offset added to the world seed
const PROCESS_BEFORE_MEADOW := -1  # process priority: the trails get FrameBudget before a busy MeadowScatter (0) uses it up

## Emitted after soil tiles were rebuilt, with the cell rectangle of each tile (so neighbours such as the meadow
## scatter can refresh what they read from the soil, trails included).
signal tiles_rebuilt(rects: Array[Rect2i])
## Emitted for each tile taken in from its thread, also while rebuild_dirty() waits for them all: the one sign of life
## in those seconds of a load (see NetSession).
signal tile_finished

var world: World
var terrain: TerrainView
var _noise: FastNoiseLite
var _decals: Array[Decal] = []  # one per connected group of soil tiles
var _images: Dictionary = {}  # Vector2i tile -> Image (RGBA8, only tiles with soil)
var _dirty: Dictionary = {}  # Vector2i tile -> true
var _segments: Array[Dictionary] = []  # trail pieces: {a, b, wa, wb} (cell units, half widths)
var _trails_stale := true
var _tasks := {}  # Vector2i tile -> {"id": WorkerThreadPool task id, "job": the snapshot it draws from (see _start_tile)}
var _built: Array[Rect2i] = []  # cell rects of the tiles built since the last _start_compose
var _compose := {}  # the running _join_tiles, as {"id": task id, "job": its snapshot and result}; empty when none runs
var _trail_sources := PackedVector2Array()  # cell centres of the generated deposits that are not trees (see _compute_trails)


func setup(p_world: World, p_terrain: TerrainView) -> void:
	name = NODE_NAME
	world = p_world
	terrain = p_terrain
	_noise = FastNoiseLite.new()
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 1.0
	_noise.seed = world.gen.seed_value + NOISE_SEED
	process_priority = PROCESS_BEFORE_MEADOW
	world.building_placed.connect(_on_building_changed)
	world.building_removed.connect(_on_building_changed)
	world.building_upgraded.connect(_on_building_changed)
	world.roads.changed.connect(_mark_road)
	for b: Building in world.buildings.values():
		_mark_building(b)
	for c: Vector2i in world.roads.cells:
		_mark_road(c)


func _process(_delta: float) -> void:
	_rebuild(FrameBudget.deadline())


func _exit_tree() -> void:
	for t: Vector2i in _tasks:
		WorkerThreadPool.wait_for_task_completion(_tasks[t].id)  # every task must be waited for once
		_finish_tile(t, _tasks[t].job)
	_tasks.clear()
	if not _compose.is_empty():
		WorkerThreadPool.wait_for_task_completion(_compose.id)
		_compose = {}


## Rebuilds every tile touched by a building change since the last call.
func rebuild_dirty() -> void:
	_rebuild(FrameBudget.NONE)


## `rebuild_dirty` behind a loading screen: the tiles are made on their threads while `frames` go by, where waiting
## for them held the screen still for a quarter of a second.
func rebuild_dirty_over(frames: SceneTree) -> void:
	while is_busy():
		_rebuild(FrameBudget.loading_slice_end())
		await frames.process_frame


## True while tiles wait for a rebuild (edge cover reads the soil, so it waits for them).
func is_busy() -> bool:
	return _trails_stale or not _dirty.is_empty() or not _tasks.is_empty() or not _compose.is_empty()


## Starts a task for each dirty tile and takes in the finished ones (with FrameBudget.NONE it waits for them all); once
## none is left a last task joins them for the decals, and then the tiles are reported. The old soil shows until that is done.
func _rebuild(deadline: int) -> void:
	if _trails_stale:
		if FrameBudget.passed(deadline):
			return  # the trails take a few ms: they wait for a frame with budget left
		_refresh_trails()
	var wait := deadline == FrameBudget.NONE
	while true:
		for t: Vector2i in _dirty.keys():
			if not _tasks.has(t):  # a tile whose task is still running is started again once that one is in
				_dirty.erase(t)
				_start_tile(t)
		for t: Vector2i in _tasks.keys():
			var id: int = _tasks[t].id
			if wait or WorkerThreadPool.is_task_completed(id):
				WorkerThreadPool.wait_for_task_completion(id)
				_finish_tile(t, _tasks[t].job)
				_tasks.erase(t)
		if not wait or _dirty.is_empty():
			break
	if not _compose.is_empty() and (wait or WorkerThreadPool.is_task_completed(_compose.id)):
		_finish_compose()
	if _built.is_empty() or not _tasks.is_empty() or not _dirty.is_empty() or not _compose.is_empty():
		return
	_start_compose()
	if wait:
		_finish_compose()


## Rebuilds the whole yard from the current buildings (used after loading and by tests).
func rebuild_all() -> void:
	_trails_stale = true
	for t: Vector2i in _images.keys():
		_dirty[t] = true
	for b: Building in world.buildings.values():
		_mark_building(b)
	rebuild_dirty()


## Soil opacity (0..1) at a cell centre, read from the built tile images.
func soil_at(cell: Vector2i) -> float:
	var t := _tile_of(cell)
	if not _images.has(t):
		return 0.0
	var img: Image = _images[t]
	var local := cell - t * TILE_CELLS
	return img.get_pixel(local.x * TEX_PPC + TEX_PPC / 2, local.y * TEX_PPC + TEX_PPC / 2).a


## A hash of what `soil_at` returns for every cell.
func soil_hash() -> int:
	var soil := {}
	for t: Vector2i in _images:
		for y in TILE_CELLS:
			for x in TILE_CELLS:
				var cell := t * TILE_CELLS + Vector2i(x, y)
				soil[cell] = soil_at(cell)
	return hash(soil)


## A stable hash of every tile image, to compare yards built in different ways.
func image_hash() -> int:
	var keys: Array = _images.keys()
	keys.sort()
	var h := 0
	for k: Vector2i in keys:
		h = hash([h, k, (_images[k] as Image).get_data().hex_encode().hash()])
	return h


func tile_count() -> int:
	return _images.size()


static func _tile_of(cell: Vector2i) -> Vector2i:
	return Vector2i(floori(float(cell.x) / TILE_CELLS), floori(float(cell.y) / TILE_CELLS))


func _on_building_changed(b: Building) -> void:
	_trails_stale = true
	_mark_building(b)


## A road cell and the arms of its neighbours change what the soil is cut by.
func _mark_road(cell: Vector2i) -> void:
	_mark_span(Vector2(cell), Vector2(cell + Vector2i.ONE))


## Number of trail pieces, and the cells they cover (for tests and neighbours that read the yard).
func trail_segment_count() -> int:
	return _segments.size()


func trail_points() -> PackedVector2Array:
	var pts := PackedVector2Array()
	for s in _segments:
		pts.append(s.a)
		pts.append(s.b)
	return pts


## Recomputes the trails and flags every tile the old or the new ones touch.
func _refresh_trails() -> void:
	_trails_stale = false
	var old := _segments
	_segments = _compute_trails()
	for seg_list in [old, _segments]:
		for s: Dictionary in seg_list:
			_mark_span(s.a, s.b)


func _mark_span(a: Vector2, b: Vector2) -> void:
	var pad := TRAIL_HALF_MAX + TRAIL_FEATHER + 1.0
	var lo := _tile_of(Vector2i(floori(minf(a.x, b.x) - pad), floori(minf(a.y, b.y) - pad)))
	var hi := _tile_of(Vector2i(ceili(maxf(a.x, b.x) + pad), ceili(maxf(a.y, b.y) + pad)))
	for ty in range(lo.y, hi.y + 1):
		for tx in range(lo.x, hi.x + 1):
			_dirty[Vector2i(tx, ty)] = true


## Trails are grown from the building rects only (sorted, so the order of placing never matters):
## each target (the crash site and one deposit per bucket within reach, nearest first) is joined to the
## closest point of the yard or of an earlier trail, so later trails branch off earlier ones.
## Winding follows seeded noise; a trail stops at water, the map edge or just short of its target.
func _compute_trails() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if world.buildings.is_empty():
		return out
	var rects: Array[Rect2] = []
	var sum := Vector2.ZERO
	for b: Building in world.buildings.values():
		var r := _rect_of(b)
		rects.append(r)
	rects.sort_custom(func(a: Rect2, b: Rect2) -> bool:  # building order must not matter, not even in the last float bit
		return a.position.x < b.position.x or (a.position.x == b.position.x and a.position.y < b.position.y))
	for r in rects:
		sum += r.get_center()
	var centre := sum / rects.size()
	var targets: Array[Vector2] = []
	var best: Dictionary = {}  # bucket -> Vector2i nearest deposit
	if _trail_sources.is_empty():  # world._pristine is fixed once the world is built: filter it once, not per change
		for c: Vector2i in world._pristine:  # pristine: the same set whether or not deposits were mined
			if not Items.is_tree(world._pristine[c].type):
				_trail_sources.append(Vector2(c) + Vector2(0.5, 0.5))
	for p: Vector2 in _trail_sources:
		if p.distance_to(centre) > TRAIL_RADIUS:
			continue
		var c := Vector2i(floori(p.x), floori(p.y))
		var key := Vector2i(floori(float(c.x) / TRAIL_BUCKET), floori(float(c.y) / TRAIL_BUCKET))
		if not best.has(key) or _closer(p, Vector2(best[key]) + Vector2(0.5, 0.5), centre):
			best[key] = c
	for key: Vector2i in best:
		targets.append(Vector2(best[key]) + Vector2(0.5, 0.5))
	targets.append(Vector2(world.gen.spawn_cell) + Vector2(0.5, 0.5))
	targets.sort_custom(func(x: Vector2, y: Vector2) -> bool: return _closer(x, y, centre))
	var anchors: Array[Vector2] = []  # points of earlier trails a new one may branch from
	var made := 0
	for target in targets:
		if made >= TRAIL_MAX:
			break
		var start := _nearest_attach(target, rects, anchors)
		if start.distance_to(target) < TRAIL_STOP + TRAIL_MIN_LEN or _inside_any(target, rects, 1.0):
			continue
		var pts := _wind(start, target, made)
		if pts.size() < 2:
			continue
		made += 1
		for i in pts.size() - 1:
			var f := float(i) / maxf(pts.size() - 2.0, 1.0)
			var wa := _half_width(pts[i], f, made)
			var wb := _half_width(pts[i + 1], f + 1.0 / pts.size(), made)
			out.append({"a": pts[i], "b": pts[i + 1], "wa": wa, "wb": wb})
		for p in pts:
			anchors.append(p)
	return out


## Orders by distance to the colony centre, ties by coordinates: a total order, so it is stable.
static func _closer(x: Vector2, y: Vector2, centre: Vector2) -> bool:
	var dx := x.distance_squared_to(centre)
	var dy := y.distance_squared_to(centre)
	if not is_equal_approx(dx, dy):
		return dx < dy
	return x.x < y.x if x.x != y.x else x.y < y.y


static func _inside_any(p: Vector2, rects: Array[Rect2], margin: float) -> bool:
	for r in rects:
		if r.grow(margin).has_point(p):
			return true
	return false


static func _nearest_attach(target: Vector2, rects: Array[Rect2], anchors: Array[Vector2]) -> Vector2:
	var best := Vector2.ZERO
	var best_d := INF
	for r in rects:
		var q := Vector2(clampf(target.x, r.position.x, r.end.x), clampf(target.y, r.position.y, r.end.y))
		var d := q.distance_to(target)
		if d < best_d:
			best_d = d
			best = q
	for a in anchors:
		var d := a.distance_to(target) + 1.0  # prefer the yard a little over a long chain of trail
		if d < best_d:
			best_d = d
			best = a
	return best


## The winding polyline from start towards target; empty or short when water cuts it off.
func _wind(start: Vector2, target: Vector2, index: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var dir := target - start
	var length := dir.length() - TRAIL_STOP
	if length < TRAIL_MIN_LEN:
		return pts
	dir = dir.normalized()
	var side := Vector2(-dir.y, dir.x)
	var steps := maxi(int(length / TRAIL_STEP), 2)
	for i in steps + 1:
		var f := float(i) / steps
		var along := f * length
		var envelope := sin(f * PI) * 0.8 + 0.2 * f
		var drift := _noise.get_noise_2d(along * TRAIL_MEANDER_FREQ + 17.0 * index, 5.0 + 31.0 * index) * TRAIL_MEANDER * envelope
		var p := start + dir * along + side * drift
		var c := Vector2i(floori(p.x), floori(p.y))
		if not world.gen.in_bounds(c) or world.gen.is_water(c):
			break
		pts.append(p)
	return pts


func _half_width(p: Vector2, f: float, index: int) -> float:
	var n := _noise.get_noise_2d(p.x * 0.5 + 61.0 * index, p.y * 0.5 - 23.0) * 0.5 + 0.5
	var w := lerpf(TRAIL_HALF_MIN, TRAIL_HALF_MAX, clampf(n * 1.3, 0.0, 1.0))
	return w * (1.0 - 0.6 * smoothstep(0.8, 1.0, f))  # thin out at the far end


## Flags the tiles the building's soil reaches (also tiles that held soil from it before).
func _mark_building(b: Building) -> void:
	var r := _rect_of(b)
	var lo := _tile_of(Vector2i(floori(r.position.x - PAD_CELLS), floori(r.position.y - PAD_CELLS)))
	var hi := _tile_of(Vector2i(ceili(r.end.x + PAD_CELLS), ceili(r.end.y + PAD_CELLS)))
	for ty in range(lo.y, hi.y + 1):
		for tx in range(lo.x, hi.x + 1):
			_dirty[Vector2i(tx, ty)] = true


static func _rect_of(b: Building) -> Rect2:
	var cs := b.cells()
	var lo := cs[0]
	var hi := cs[0]
	for c in cs:
		lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
		hi = Vector2i(maxi(hi.x, c.x), maxi(hi.y, c.y))
	return Rect2(Vector2(lo), Vector2(hi - lo + Vector2i.ONE))


## Snapshots what tile `t` is drawn from and hands the drawing to a worker thread (see _draw_tile).
func _start_tile(t: Vector2i) -> void:
	var origin := Vector2(t * TILE_CELLS)
	var reach := Rect2(origin - Vector2.ONE * PAD_CELLS, Vector2.ONE * (TILE_CELLS + 2.0 * PAD_CELLS))
	var rects: Array[Rect2] = []
	for b: Building in world.buildings.values():
		var r := _rect_of(b)
		if r.intersects(reach):
			rects.append(r)
	var segs: Array[Dictionary] = []
	var trail_reach := reach.grow(TRAIL_HALF_MAX + TRAIL_FEATHER)
	for s in _segments:
		if trail_reach.intersects(Rect2(s.a, Vector2.ZERO).expand(s.b)):
			segs.append(s)
	var job := {"origin": origin, "rects": rects, "segs": segs, "any": false}
	if rects.is_empty() and segs.is_empty():
		_finish_tile(t, job)  # no soil reaches it
		return
	var water := PackedByteArray()
	water.resize(TILE_CELLS * TILE_CELLS)
	var roads := {}  # index into `water` -> Roads.mask_at of that road cell
	for cy in TILE_CELLS:
		for cx in TILE_CELLS:
			var c := t * TILE_CELLS + Vector2i(cx, cy)
			water[cy * TILE_CELLS + cx] = 1 if (not world.gen.in_bounds(c) or world.gen.is_water(c)) else 0
			if world.roads.has(c):
				roads[cy * TILE_CELLS + cx] = world.roads.mask_at(c)
	job.water = water
	job.roads = roads
	job.noise = _noise.duplicate()  # the thread's own copy: same seed and settings, so the same values
	var draw := Callable(ColonyYard, "_draw_tile").bind(job)
	_tasks[t] = {"job": job, "id": WorkerThreadPool.add_task(draw, false, "yard tile")}  # low priority: leaves cores to the game


## Stores the image a finished `job` drew for tile `t` (or clears the tile when it holds no soil).
func _finish_tile(t: Vector2i, job: Dictionary) -> void:
	if job.any:
		_images[t] = job.img
	else:
		_clear_tile(t)
	_built.append(Rect2i(t * TILE_CELLS, Vector2i(TILE_CELLS, TILE_CELLS)))
	tile_finished.emit()


## Draws the soil of one tile from the snapshot in `job` (see _start_tile) and puts the image in job.img, with job.any
## set when it holds any soil. Runs on a worker thread: it reads nothing but `job` and constants.
static func _draw_tile(job: Dictionary) -> void:
	var noise: FastNoiseLite = job.noise
	var origin: Vector2 = job.origin
	var rects: Array[Rect2] = job.rects
	var segs: Array[Dictionary] = job.segs
	var water: PackedByteArray = job.water
	var roads: Dictionary = job.roads
	var mask_n := (TILE_CELLS + 2 * PAD_CELLS) * MASK_PPC
	var mask := PackedFloat32Array()
	mask.resize(mask_n * mask_n)
	var mask_origin := origin - Vector2.ONE * PAD_CELLS
	for j in mask_n:
		for i in mask_n:
			var p := mask_origin + (Vector2(i, j) + Vector2(0.5, 0.5)) / MASK_PPC
			var wobble := noise.get_noise_2d(p.x * WOBBLE_FREQ, p.y * WOBBLE_FREQ) * DIST_WOBBLE
			var open := 1.0  # product of (1 - v): the soft union of all footprints
			for r in rects:
				var dx := maxf(maxf(r.position.x - p.x, p.x - r.end.x), 0.0)
				var dy := maxf(maxf(r.position.y - p.y, p.y - r.end.y), 0.0)
				var d := Vector2(dx, dy).length()
				open *= smoothstep(REACH_IN, REACH_OUT, d + wobble)
			var soil := 1.0 - open
			if not segs.is_empty():
				soil = 1.0 - (1.0 - soil) * (1.0 - _trail_value(p, segs, noise))
			mask[j * mask_n + i] = soil
	var n := TILE_CELLS * TEX_PPC
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(DIRT_DARK.r, DIRT_DARK.g, DIRT_DARK.b, 0.0))  # clear texels keep a dirt colour, so filtering never bleeds black
	var any := false
	for y in n:
		for x in n:
			var cx := x / TEX_PPC
			var cy := y / TEX_PPC
			if water[cy * TILE_CELLS + cx] == 1:
				continue
			var p := origin + (Vector2(x, y) + Vector2(0.5, 0.5)) / TEX_PPC
			var f := _sample(mask, mask_n, (p - mask_origin) * MASK_PPC - Vector2(0.5, 0.5))
			if f <= 0.0:
				continue
			var rim := noise.get_noise_2d(p.x * EDGE_FREQ + 91.0, p.y * EDGE_FREQ) * EDGE_NOISE \
				+ noise.get_noise_2d(p.x * FRAY_FREQ - 11.0, p.y * FRAY_FREQ + 29.0) * FRAY_NOISE
			var recess := noise.get_noise_2d(p.x * RECESS_FREQ - 57.0, p.y * RECESS_FREQ + 13.0) * RECESS_AMOUNT
			var a := smoothstep(EDGE_LO, EDGE_HI, f + rim * (1.0 - f) + recess * (1.0 - f)) * MAX_ALPHA
			if a <= 0.01:
				continue
			var tone := clampf(noise.get_noise_2d(p.x * TONE_FREQ + 33.0, p.y * TONE_FREQ - 71.0) * 1.1
				+ noise.get_noise_2d(p.x * MOTTLE_FREQ - 3.0, p.y * MOTTLE_FREQ + 57.0) * 0.8 + 0.5, 0.0, 1.0)
			var col := DIRT_DARK.lerp(DIRT_LIGHT, tone).lerp(DIRT_LIGHT, 0.5 * (1.0 - smoothstep(0.5, 1.0, f)))
			var g := _hash(Vector2i(floori(p.x * TEX_PPC), floori(p.y * TEX_PPC)))
			if g < GRIT_CHANCE:
				col = col.lightened(GRIT_SHIFT) if g < GRIT_CHANCE * 0.5 else col.darkened(GRIT_SHIFT)
			if a > 0.5:
				var stone := _pebbled(col, p)
				if stone != col:
					col = stone
					a = maxf(a, 0.95)
			var road_mask: int = roads.get(cy * TILE_CELLS + cx, -1)
			if road_mask >= 0:
				a *= 1.0 - Roads.cover(p - p.floor() - Vector2(0.5, 0.5), road_mask) * ROAD_SOIL_CUT
			img.set_pixel(x, y, Color(col.r, col.g, col.b, a))
			any = true
	job.img = img
	job.any = any


## `soil` as seen at p (cells) with the pebble of p's grid square: the stone itself, its shadow or the bare soil.
## The pebble sits far enough inside its square that no neighbour has to be checked.
static func _pebbled(soil: Color, p: Vector2) -> Color:
	var square := Vector2i(floori(p.x / PEBBLE_GRID), floori(p.y / PEBBLE_GRID))
	if _hash(square) >= PEBBLE_CHANCE:
		return soil
	var size := _hash(square + Vector2i(17, 0))
	var radius := lerpf(PEBBLE_RADIUS.x, PEBBLE_RADIUS.y, size * size)
	var room := PEBBLE_GRID - 2.0 * radius
	var at := Vector2(_hash(square + Vector2i(0, 31)), _hash(square + Vector2i(43, 7)))
	var centre := Vector2(square) * PEBBLE_GRID + Vector2.ONE * radius + at * room
	var q := (p - centre) / radius
	if q.length_squared() <= 1.0:
		var color: Color = PEBBLE_COLORS[int(_hash(square + Vector2i(5, 53)) * (PEBBLE_COLORS.size() - 0.01))]
		var lit := clampf(-(q.x + q.y), -1.0, 1.0) * PEBBLE_RELIEF
		return color.lightened(lit) if lit > 0.0 else color.darkened(-lit)
	if (q - Vector2(0.45, 0.55)).length_squared() <= 1.0:
		return soil * Color(PEBBLE_SHADOW, PEBBLE_SHADOW, PEBBLE_SHADOW)
	return soil


## Mask value (0..1) of the trail pieces at p: narrow, feathered and broken into worn and grassy stretches.
static func _trail_value(p: Vector2, segs: Array[Dictionary], noise: FastNoiseLite) -> float:
	var v := 0.0
	for s in segs:
		var a: Vector2 = s.a
		var ab: Vector2 = s.b - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var d := p.distance_to(a + ab * t)
		var hw: float = lerpf(s.wa, s.wb, t)
		v = maxf(v, 1.0 - smoothstep(hw * 0.5, hw + TRAIL_FEATHER, d))
	if v <= 0.0:
		return 0.0
	var gap := noise.get_noise_2d(p.x * TRAIL_GAP_FREQ - 29.0, p.y * TRAIL_GAP_FREQ + 47.0)
	return v * TRAIL_STRENGTH * smoothstep(-0.5, -0.05, gap)


func _clear_tile(t: Vector2i) -> void:
	_images.erase(t)


## Bilinear sample of a square float grid, clamped at the edges.
static func _sample(grid: PackedFloat32Array, n: int, p: Vector2) -> float:
	var x0 := clampi(floori(p.x), 0, n - 1)
	var y0 := clampi(floori(p.y), 0, n - 1)
	var x1 := mini(x0 + 1, n - 1)
	var y1 := mini(y0 + 1, n - 1)
	var fx := clampf(p.x - x0, 0.0, 1.0)
	var fy := clampf(p.y - y0, 0.0, 1.0)
	return lerpf(lerpf(grid[y0 * n + x0], grid[y0 * n + x1], fx), lerpf(grid[y1 * n + x0], grid[y1 * n + x1], fx), fy)


## Deterministic hash of a pixel to 0..1.
static func _hash(c: Vector2i) -> float:
	var h := (c.x * 374761393 + c.y * 668265263 + NOISE_SEED) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return float(h & 0xffff) / 65535.0


## Starts the task that joins the tile images for the decals. In a big base that is tens of megabytes, too much for a frame.
func _start_compose() -> void:
	var sheets: Array[Dictionary] = []
	var job := {"images": _images.duplicate(), "rects": _built, "sheets": sheets}  # an image is never drawn on again, so a shallow copy will do
	_built = []
	var join := Callable(ColonyYard, "_join_tiles").bind(job)
	_compose = {"job": job, "id": WorkerThreadPool.add_task(join, false, "yard decals")}


## Waits for the running compose task, swaps the old decals for its sheets and reports the tiles in them.
func _finish_compose() -> void:
	WorkerThreadPool.wait_for_task_completion(_compose.id)
	var job: Dictionary = _compose.job
	_compose = {}
	for d in _decals:
		d.queue_free()
	_decals.clear()
	for sheet: Dictionary in job.sheets:
		var lo: Vector2i = sheet.lo
		var span: Vector2i = sheet.span
		var d := Decal.new()
		d.name = "Yard_%d_%d" % [lo.x, lo.y]
		var size_m := Vector2(span) * TILE_CELLS * Space.CELL_M
		d.size = Vector3(size_m.x, DEPTH_M, size_m.y)
		d.texture_albedo = sheet.texture
		d.upper_fade = FADE_M
		d.lower_fade = FADE_M
		d.cull_mask = TerrainView.RENDER_LAYER_MASK  # terrain only
		add_child(d)
		var centre := (Vector2(lo) + Vector2(span) * 0.5) * TILE_CELLS
		d.position = Vector3(centre.x * Space.CELL_M, terrain.height_at(centre), centre.y * Space.CELL_M)
		_decals.append(d)
	tiles_rebuilt.emit(job.rects)


## Joins each group of touching tiles in job.images into a single texture, so no decal edge runs through the yard
## (adjacent decals would show a faint seam line), and puts it in job.sheets as {lo, span, texture}, in tiles.
## Runs on a worker thread: it reads nothing but `job` and constants.
static func _join_tiles(job: Dictionary) -> void:
	var images: Dictionary = job.images
	var todo: Dictionary = images.duplicate()
	for start: Vector2i in images:
		if not todo.has(start):
			continue
		var group: Array[Vector2i] = []
		var stack: Array[Vector2i] = [start]
		todo.erase(start)
		while not stack.is_empty():
			var t: Vector2i = stack.pop_back()
			group.append(t)
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var m := t + Vector2i(dx, dy)
					if todo.has(m):
						todo.erase(m)
						stack.append(m)
		var lo := group[0]
		var hi := group[0]
		for t in group:
			lo = Vector2i(mini(lo.x, t.x), mini(lo.y, t.y))
			hi = Vector2i(maxi(hi.x, t.x), maxi(hi.y, t.y))
		var tex_px := TILE_CELLS * TEX_PPC
		var span := hi - lo + Vector2i.ONE
		var img := Image.create(span.x * tex_px, span.y * tex_px, true, Image.FORMAT_RGBA8)
		img.fill(Color(DIRT_DARK.r, DIRT_DARK.g, DIRT_DARK.b, 0.0))
		for t in group:
			var src: Image = images[t]
			img.blit_rect(src, Rect2i(0, 0, tex_px, tex_px), (t - lo) * tex_px)
		img.generate_mipmaps()
		job.sheets.append({"lo": lo, "span": span, "texture": ImageTexture.create_from_image(img)})
