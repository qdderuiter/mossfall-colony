class_name WorldGen
extends RefCounted
## Generates a fixed-size planet map: an ocean ring around four land regions,
## lakes, and resource deposits. Pure data, no nodes, so it is easy to test.
## Deposits are grown as natural clusters (one big anchor, smaller satellites,
## loose stragglers, empty meadow between) instead of per-cell dice rolls.

enum Region { OCEAN, LAKE, SHORE, RED_PLAINS, JUNGLE, HIGHLANDS }

const SIZE := 256
const JITTER_COUNT := 8  # must equal World.JITTERS.size()
const SPAWN_CLEAR := 3.0  # cells around the crash site that stay empty
const BUCKET := 13  # spatial hash cell size for cluster centres (>= the largest spacing)
## Per region: spacing (cells between cluster centres), open (cluster-field value below which
## the land is left as open meadow), recipes, ore weights, singles (chance per open cell).
const REGION_STYLE := {
	Region.RED_PLAINS: {"spacing": 8.0, "open": 0.0, "recipes": {"boulders": 0.2, "outcrop": 0.8},
		"ores": {"iron": 0.5, "copper": 0.3, "titanium": 0.2}, "tree": "",
		"singles": {"rock": 0.001}},
	Region.JUNGLE: {"spacing": 6.0, "open": -0.25, "recipes": {"grove": 0.6, "outcrop": 0.4},
		"ores": {"coal": 0.55, "bauxite": 0.45}, "tree": "tree_jungle", "grove_fringe": "plant",
		"singles": {"plant": 0.02, "rock": 0.002}},
	Region.HIGHLANDS: {"spacing": 8.0, "open": -0.15, "recipes": {"outcrop": 0.7, "boulders": 0.2, "grove": 0.1},
		"ores": {"crystal": 0.38, "sulfur": 0.3, "gold": 0.17, "uranium": 0.15}, "tree": "tree_golden",
		"singles": {"rock": 0.004, "tree_golden": 0.003}},
	Region.SHORE: {"spacing": 8.0, "open": -0.2, "recipes": {"grove": 0.5, "salt_flat": 0.35, "outcrop": 0.15},
		"ores": {"lithium": 1.0}, "tree": "tree_palm",
		"singles": {"tree_palm": 0.012}},
}
## Cluster shapes: r (ellipse radius range, cells), a (aspect range), density, fringe type and ratio,
## outliers (loose satellites past the edge, count range).
const RECIPES := {
	"boulders": {"r": [2.6, 4.6], "a": [0.55, 1.0], "density": 0.7, "fringe": "", "fringe_ratio": 0.0, "outliers": [1, 3]},
	"outcrop": {"r": [2.4, 4.4], "a": [0.45, 0.9], "density": 1.0, "fringe": "rock", "fringe_ratio": 0.2, "outliers": [0, 2]},
	"grove": {"r": [2.8, 5.5], "a": [0.6, 1.0], "density": 0.5, "fringe": "", "fringe_ratio": 0.0, "outliers": [2, 4]},
	"salt_flat": {"r": [2.5, 4.5], "a": [0.3, 0.5], "density": 0.7, "fringe": "", "fringe_ratio": 0.0, "outliers": [0, 1]},
}
const ORE_FAR := {"titanium": 0.3, "uranium": 0.45}  # ores only this far from the centre of the map
## Fewest deposits of a type a map must have; same numbers the tests check.
const MIN_COUNT := {"rock": 20, "iron": 20, "plant": 20, "crystal": 20, "tree_jungle": 20, "tree_palm": 20,
	"copper": 3, "titanium": 3, "coal": 3, "bauxite": 3, "sulfur": 3, "gold": 3, "uranium": 3,
	"salt": 3, "lithium": 3, "tree_golden": 3}
const LINES := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]

var seed_value: int
var regions := PackedByteArray()  # Region per cell, row-major
## Vector2i -> {"type": String, "hits": int, "size": int (0 small, 1 medium, 2 big), "jitter": int (index into World.JITTERS)}
var deposits := {}
var spawn_cell := Vector2i(SIZE / 2, SIZE / 2)

var _rng := RandomNumberGenerator.new()
var _cluster_field: FastNoiseLite
var _edge_noise: FastNoiseLite
var _veins := {}  # ore type -> low-frequency noise, so ores form provinces
var _centres: Array[Dictionary] = []  # accepted cluster centres {"pos": Vector2, "spacing": float}
var _buckets := {}  # Vector2i -> Array of indices into _centres


func generate(p_seed: int) -> WorldGen:
	seed_value = p_seed
	_rng.seed = p_seed
	regions.resize(SIZE * SIZE)
	_make_regions()
	_make_shores()
	deposits.clear()
	_centres.clear()
	_buckets.clear()
	_make_noises()
	_seed_start_clusters()
	_place_clusters()
	_place_singles()
	_ensure_start_resources()
	_ensure_minimums()
	return self


func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < SIZE and c.y < SIZE


func region_at(c: Vector2i) -> int:
	if not in_bounds(c):
		return Region.OCEAN
	return regions[c.y * SIZE + c.x]


func is_water(c: Vector2i) -> bool:
	var r := region_at(c)
	return r == Region.OCEAN or r == Region.LAKE


func is_walkable(c: Vector2i) -> bool:
	return not is_water(c) and not deposits.has(c)


func _noise(seed_offset: int, freq: float, octaves: int = 4) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_value + seed_offset
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_octaves = octaves
	return n


func _make_regions() -> void:
	var coast := _noise(1, 0.02)
	var heat := _noise(2, 0.012)
	var moist := _noise(3, 0.014)
	var lakes := _noise(4, 0.03, 3)
	var center := Vector2(SIZE, SIZE) / 2.0
	for y in SIZE:
		for x in SIZE:
			var p := Vector2(x, y)
			var d := p.distance_to(center) / (SIZE / 2.0)  # 0 at centre, 1 at edge
			var r: int
			if d + coast.get_noise_2d(x, y) * 0.18 > 0.88:
				r = Region.OCEAN
			elif d > 0.12 and lakes.get_noise_2d(x, y) > 0.37:
				r = Region.LAKE
			elif d < 0.16:
				r = Region.RED_PLAINS  # safe, familiar start area
			else:
				# Highlands get likelier further out, so crystal needs a trip.
				var h := heat.get_noise_2d(x, y) + (d - 0.45) * 0.45
				var m := moist.get_noise_2d(x, y)
				if h > 0.15:
					r = Region.HIGHLANDS
				elif m > 0.05:
					r = Region.JUNGLE
				else:
					r = Region.RED_PLAINS
			regions[y * SIZE + x] = r


func _make_shores() -> void:
	var shore_cells: Array[Vector2i] = []
	for y in SIZE:
		for x in SIZE:
			var c := Vector2i(x, y)
			if is_water(c):
				continue
			for n in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if is_water(c + n):
					shore_cells.append(c)
					break
	for c in shore_cells:
		regions[c.y * SIZE + c.x] = Region.SHORE


func _make_noises() -> void:
	_cluster_field = _noise(20, 0.022, 3)
	_edge_noise = _noise(21, 0.35, 2)
	_veins.clear()
	var i := 0
	for region in REGION_STYLE:
		for ore in REGION_STYLE[region].ores:
			_veins[ore] = _noise(30 + i, 0.025 + 0.01 * float(i % 3) / 2.0, 2)
			i += 1


## The only writer of deposits: checks the spacing rules, picks a jitter, stores the entry.
func _add(c: Vector2i, type: String, size: int) -> bool:
	if not _can_place(c, Items.is_tree(type)):
		return false
	deposits[c] = {"type": type, "hits": Items.DEPOSITS[type].hits, "size": size,
		"jitter": _rng.randi_range(0, JITTER_COUNT - 1)}
	return true


## Rejects water, occupied cells, the crash site, and anything that would look placed by hand:
## three in a line (not for trees, groves may be dense) or a full 2x2 block.
func _can_place(c: Vector2i, tree: bool) -> bool:
	if not in_bounds(c) or is_water(c) or deposits.has(c):
		return false
	if c.distance_to(spawn_cell) < SPAWN_CLEAR:
		return false
	for sx in [-1, 1]:
		for sy in [-1, 1]:
			if deposits.has(c + Vector2i(sx, 0)) and deposits.has(c + Vector2i(0, sy)) and deposits.has(c + Vector2i(sx, sy)):
				return false
	if tree:
		return true
	for d in LINES:
		if deposits.has(c - d) and deposits.has(c + d):
			return false
		if deposits.has(c + d) and deposits.has(c + d * 2):
			return false
		if deposits.has(c - d) and deposits.has(c - d * 2):
			return false
	return true


func _accept_centre(pos: Vector2, spacing: float) -> void:
	_centres.append({"pos": pos, "spacing": spacing})
	var b := Vector2i(int(pos.x) / BUCKET, int(pos.y) / BUCKET)
	if not _buckets.has(b):
		_buckets[b] = []
	_buckets[b].append(_centres.size() - 1)


func _centre_free(pos: Vector2, spacing: float) -> bool:
	var b := Vector2i(int(pos.x) / BUCKET, int(pos.y) / BUCKET)
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			for i in _buckets.get(b + Vector2i(dx, dy), []):
				if _centres[i].pos.distance_to(pos) < spacing:
					return false
	return true


## Start guarantee, part 1: a rock cluster and an iron outcrop 6-9 cells from the crash site.
func _seed_start_clusters() -> void:
	var alpha := _rng.randf() * TAU
	var spawn := Vector2(spawn_cell) + Vector2(0.5, 0.5)
	var p1 := spawn + Vector2.from_angle(alpha) * _rng.randf_range(6.0, 9.0)
	var p2 := spawn + Vector2.from_angle(alpha + PI * _rng.randf_range(0.6, 1.4)) * _rng.randf_range(6.0, 9.0)
	_accept_centre(p1, 8.0)
	_accept_centre(p2, 8.0)
	_grow_cluster(p1, "boulders", "rock", 1.1)
	_grow_cluster(p2, "outcrop", "iron", 1.1)


## Passes 1-3: Poisson-disc cluster centres, meadow gaps, then grow each cluster.
func _place_clusters() -> void:
	var darts: Array[Vector2] = []
	for i in int(SIZE * SIZE / 16.0):
		darts.append(Vector2(_rng.randf() * SIZE, _rng.randf() * SIZE))
	# Shore is a one-cell strip, so it gets its own darts along the coast.
	var shore_cells: Array[Vector2i] = []
	for y in SIZE:
		for x in SIZE:
			if regions[y * SIZE + x] == Region.SHORE:
				shore_cells.append(Vector2i(x, y))
	for i in int(shore_cells.size() / 6.0):
		darts.append(Vector2(shore_cells[_rng.randi() % shore_cells.size()]) + Vector2(_rng.randf(), _rng.randf()))
	for pos in darts:
		var c := Vector2i(pos)
		if is_water(c) or pos.distance_to(Vector2(spawn_cell)) < 6.0:
			continue
		var style: Dictionary = REGION_STYLE[region_at(c)]
		var spacing: float = style.spacing * lerpf(0.8, 1.25, _rng.randf())
		if not _centre_free(pos, spacing):
			continue
		_accept_centre(pos, spacing)
		var f := _cluster_field.get_noise_2d(pos.x, pos.y)
		if f < style.open:
			continue
		var k := clampf(remap(f, style.open, 0.6, 0.7, 1.35), 0.7, 1.35)
		var recipe := _pick_weighted(style.recipes)
		_grow_cluster(pos, recipe, _main_type(pos, recipe, style), k)


func _pick_weighted(weights: Dictionary) -> String:
	var total := 0.0
	for key in weights:
		total += weights[key]
	var roll := _rng.randf() * total
	for key in weights:
		roll -= weights[key]
		if roll <= 0.0:
			return key
	return weights.keys()[-1]


## The main deposit type of a cluster made by `recipe` at `pos`.
func _main_type(pos: Vector2, recipe: String, style: Dictionary) -> String:
	match recipe:
		"boulders":
			return "rock"
		"grove":
			return style.tree
		"salt_flat":
			return "salt"
	return _pick_ore(pos, style)


## Weighted ore choice: base weight boosted where that ore's low-frequency vein noise is high.
func _pick_ore(pos: Vector2, style: Dictionary) -> String:
	var far := pos.distance_to(Vector2(SIZE, SIZE) / 2.0) / (SIZE / 2.0)
	var weights := {}
	for ore in style.ores:
		if far < ORE_FAR.get(ore, 0.0):
			continue
		var vein: float = _veins[ore].get_noise_2d(pos.x, pos.y)
		weights[ore] = style.ores[ore] * (0.4 + maxf(vein, 0.0) * 2.0)
	if weights.is_empty():
		return "rock"
	return _pick_weighted(weights)


## Direction angle along the coast near `pos`, or NAN when no water is close.
func _coast_angle(pos: Vector2) -> float:
	var c := Vector2i(pos)
	var best := 99.0
	var angle := NAN
	for dy in range(-4, 5):
		for dx in range(-4, 5):
			var w := c + Vector2i(dx, dy)
			var d := Vector2(w).distance_to(pos)
			if d < best and is_water(w):
				best = d
				angle = (Vector2(w) + Vector2(0.5, 0.5) - pos).angle() + PI / 2.0
	return angle


## Grows one natural cluster: a big anchor near the centre, medium and small pieces
## thinning out toward an irregular edge, then a few loose stragglers beyond it.
func _grow_cluster(centre: Vector2, recipe: String, main: String, k: float, theta: float = NAN) -> void:
	var rc: Dictionary = RECIPES[recipe]
	var region := region_at(Vector2i(centre))
	var style: Dictionary = REGION_STYLE.get(region, REGION_STYLE[Region.RED_PLAINS])
	var r: float = _rng.randf_range(rc.r[0], rc.r[1]) * k
	var aspect: float = _rng.randf_range(rc.a[0], rc.a[1])
	var density: float = rc.density
	var fringe_type: String = rc.fringe
	var fringe_ratio: float = rc.fringe_ratio
	if recipe == "grove" and style.has("grove_fringe"):
		fringe_type = style.grove_fringe
		fringe_ratio = 0.45
	if is_nan(theta):
		theta = _rng.randf() * TAU
		if recipe == "outcrop" and region == Region.HIGHLANDS:
			theta = _rng.randf_range(-0.35, 0.35)  # follows the strata
		elif recipe == "salt_flat":
			var coast := _coast_angle(centre)
			if not is_nan(coast):
				theta = coast
	var anchor := Vector2i(centre)
	_add(anchor, main, 2)
	var reach := int(ceil(r * 1.75)) + 1
	var is_jungle_grove := main == "tree_jungle"
	for dy in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var c := anchor + Vector2i(dx, dy)
			if c == anchor or not in_bounds(c) or deposits.has(c):
				continue
			var q := (Vector2(c) + Vector2(0.5, 0.5) - centre).rotated(-theta)
			var e := (q / Vector2(r, r * aspect)).length() + _edge_noise.get_noise_2d(c.x, c.y) * 0.35
			if e >= 1.0:
				if is_jungle_grove and e < 1.3 and e > 0.8 and _rng.randf() < 0.25:
					_add(c, "plant", 0)
				continue
			var p := density * pow(clampf(1.0 - e, 0.0, 1.0), 0.8)
			if _rng.randf() >= p:
				continue
			var type := main
			if e > 0.55 and fringe_type != "" and _rng.randf() < fringe_ratio:
				type = fringe_type
			var size := 0
			if e < 0.45 and _rng.randf() < 0.5:
				size = 1
			_add(c, type, size)
	for i in _rng.randi_range(rc.outliers[0], rc.outliers[1]):
		var pos := centre + Vector2.from_angle(_rng.randf() * TAU) * (r * 1.3 + _rng.randf() * 3.0)
		_add(Vector2i(pos), main, 0)


## Pass 4: a few lone deposits on open ground so meadows are not sterile.
func _place_singles() -> void:
	for y in SIZE:
		for x in SIZE:
			var c := Vector2i(x, y)
			if is_water(c):
				continue
			var singles: Dictionary = REGION_STYLE[region_at(c)].singles
			for type in singles:
				if _rng.randf() >= singles[type] or _has_deposit_near(c, 2):
					continue
				if _add(c, type, _rng.randi_range(0, 1)):
					break


func _has_deposit_near(c: Vector2i, radius: int) -> bool:
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			if deposits.has(c + Vector2i(dx, dy)):
				return true
	return false


## Start guarantee, part 2: top up rock and iron within 12 cells of the crash site
## with extra clusters, singles only as a last resort.
func _ensure_start_resources() -> void:
	var want := {"rock": 6, "iron": 4}
	var tries := 0
	while tries < 20 and (_near_spawn("rock") < want.rock or _near_spawn("iron") < want.iron):
		tries += 1
		var type := "rock" if _near_spawn("rock") < want.rock else "iron"
		var pos := Vector2(spawn_cell) + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(6.0, 10.0)
		_grow_cluster(pos, "boulders" if type == "rock" else "outcrop", type, 0.7)
	for type in want:
		tries = 0
		while _near_spawn(type) < want[type] and tries < 500:
			tries += 1
			var c := spawn_cell + Vector2i(_rng.randi_range(-10, 10), _rng.randi_range(-10, 10))
			if c.distance_to(spawn_cell) >= 4.0:
				_add(c, type, 1)


func _near_spawn(type: String) -> int:
	var n := 0
	for c in deposits:
		if deposits[c].type == type and c.distance_to(spawn_cell) < 12.0:
			n += 1
	return n


func _count_type(type: String) -> int:
	var n := 0
	for c in deposits:
		if deposits[c].type == type:
			n += 1
	return n


## The region a deposit type belongs to, derived from REGION_STYLE.
func _home_region(type: String) -> int:
	for region in REGION_STYLE:
		var style: Dictionary = REGION_STYLE[region]
		if type in style.ores or type in style.singles or type == style.tree:
			return region
	if type == "salt":
		return Region.SHORE
	return Region.RED_PLAINS


## Grows extra clusters of any type that came out below MIN_COUNT, in its home region.
func _ensure_minimums() -> void:
	for type in MIN_COUNT:
		var home := _home_region(type)
		var cells: Array[Vector2i] = []
		for y in SIZE:
			for x in SIZE:
				if regions[y * SIZE + x] == home:
					cells.append(Vector2i(x, y))
		var recipe := "outcrop"
		if type == "rock":
			recipe = "boulders"
		elif Items.is_tree(type) or type == "plant":
			recipe = "grove"
		elif type == "salt":
			recipe = "salt_flat"
		var tries := 0
		while _count_type(type) < MIN_COUNT[type] and tries < 50 and not cells.is_empty():
			tries += 1
			var pos := Vector2(cells[_rng.randi() % cells.size()]) + Vector2(_rng.randf(), _rng.randf())
			_grow_cluster(pos, recipe, type, 1.0)
