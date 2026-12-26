class_name WorldGen
extends RefCounted
## Generates a fixed-size planet map: an ocean ring around four land regions,
## lakes, and resource deposits. The chosen map size shrinks the island, not the grid. Pure data, no nodes, so it is easy to test.
## Deposits are grown as natural clusters (one big anchor, smaller satellites,
## loose stragglers, empty meadow between) instead of per-cell dice rolls.

enum Region { OCEAN, LAKE, SHORE, RED_PLAINS, JUNGLE, HIGHLANDS }

## How maps are made. A save stores the number and rebuilds its map the same way, so a change that moves anything needs
## a new number and must leave the older ones exactly as they are.
## 2: big lake, river and island (see BigWater), 3: gold and rich lithium on their banks, uranium only far out,
## 4: the palms that frame the meadow are trees (see PalmFraming)
const VERSION := 4
const FIRST_VERSION := 1  # of a save that names none: scattered lakes only
const RICH_BANKS_VERSION := 3
const REAL_PALMS_VERSION := 4
const BASE_GRID := 256  # cells a side of the usual grid; smaller map sizes shrink the island, not the grid
const MAX_GRID := 512  # cells a side of the Large map's grid
const JITTER_COUNT := 8  # must equal World.JITTERS.size()
const SPAWN_CLEAR := 3.0  # cells around the crash site that stay empty
const START_SIGHT_RADIUS := 10.0  # rock this close to the crash site is visible on landing, cells
const START_SIGHT_ROCKS := 2  # regolith deposits guaranteed within START_SIGHT_RADIUS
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
const WET_MEADOW := 0.03  # added to `open` on the plains of a world with big water: less land, so more of it stays free to build on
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
## Zone types (plan section 7): display name and a soft overlay colour. `vein` takes its colour from the ore.
const ZONES := {
	"vein": {"name": "vein", "color": Color(0.80, 0.62, 0.40)},
	"spring": {"name": "spring", "color": Color(0.35, 0.78, 0.80)},
	"fertile": {"name": "fertile ground", "color": Color(0.45, 0.82, 0.42)},
	"sunny": {"name": "sunny flat", "color": Color(0.96, 0.82, 0.38)},
}
## Deposit and vein purity: output multiplier of the drill or vein extractor standing on it.
const PURITY := {"poor": {"mult": 0.5}, "normal": {"mult": 1.0}, "rich": {"mult": 2.0}}
const NORMAL_PURITY := "normal"
const POOR_CHANCE := 0.25
const RICH_CHANCE := 0.14  # open ground; with RICH_CHANCE_DEEP about 20% of all deposits are rich
const RICH_CHANCE_DEEP := 0.32  # highlands and vein zones
const START_CLEAR_IRON := 20.0  # cells around the pod where iron is never poor
const PURITY_SEED_OFFSET := 40  # own random stream, so purity never moves a deposit
const RARE_VEIN_CHANCE := 0.05  # share of the rocks and ores that sparkle and pay a bonus when mined by hand
const RARE_VEIN_SEED_OFFSET := 41  # own random stream, so rare veins never move a deposit or its purity
const ZONE_VEIN := 0.3  # vein noise above this marks ore-province land (noise rarely passes 0.45)
const ZONE_MIN_CELLS := 30  # smallest vein zone worth an extractor
const ZONE_MAX_PER_ORE := 4  # most vein zones kept per ore on the usual grid (see area_scale)
const VEIN_CLUSTER_SCALE := 0.45  # size factor of the extra ore cluster in a bare vein
const START_VEIN_DIST := 40  # iron and copper veins this close to spawn are guaranteed
const START_VEIN_RADIUS := 4.5  # stamped start vein ellipse radius, cells
const ZONE_SPRING_DIST := 2  # land this close to lake water is a spring zone
const ZONE_FERTILE := 0.1  # jungle moisture noise above this is fertile
const ZONE_SUNNY := 0.0  # plains/highland heat noise above this is sunny
const ZONE_TREE_GAP := 2  # sunny flats keep this many cells clear of trees
const ZONE_MIN_OTHER := 12  # spring, fertile and sunny patches smaller than this are dropped
const COMPASS := ["East", "South-east", "South", "South-west", "West", "North-west", "North", "North-east"]
## The eight cells around one, in turn: the sides at even places, the corners between them.
const AROUND: Array[Vector2i] = [Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1),
	Vector2i(0, -1), Vector2i(1, -1)]
const OPEN_MEADOW_MIN := 0.35  # share of the red plains that framing palms leave without a deposit near
const SMALL_MAP_MEADOW_KEPT := 0.75  # share of its open meadow that a map below the usual size keeps: many start under that
const OPEN_MEADOW_GAP := 3  # cells from a plains cell to the nearest deposit for it to be open meadow
const LINES := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]

const ISLAND_ORES: Array[String] = ["gold", "crystal"]  # what the lake's island may hold
const ISLAND_SPOTS: Array[Vector2i] = [Vector2i.ZERO, Vector2i(2, 1), Vector2i(-1, 2)]  # its deposits, from its middle
const BANK_ORES := {"gold": 3, "lithium": 1}  # ore -> clusters on the banks of the big lake and its river, on top of what grows there anyway
const BANK_CLUSTER_SCALE := 0.6
const BANK_CLUSTER_SPACING := 12.0  # cells between two bank clusters, so they lie spread along the water
const BANK_TRIES := 200  # random bank cells tried per ore

var seed_value: int
var version := VERSION
var big_water: BigWater  # null in a world without it
var map_size := BASE_GRID  # width of the island in cells (GameRules.MAP_SIZES)
var grid := BASE_GRID  # cells a side of this world's grid: wider than BASE_GRID only for a map that needs it
var regions := PackedByteArray()  # Region per cell, row-major
## Vector2i -> {"type": String, "hits": int, "size": int (0 small, 1 medium, 2 big), "jitter": int (index into World.JITTERS)}
var deposits := {}
var spawn_cell := Vector2i(BASE_GRID / 2, BASE_GRID / 2)
## Per cell index into `zones`, -1 for none (row-major, grid*grid).
var zone_id := PackedInt32Array()
## {"id": int, "type": String, "ore": String, "centre": Vector2i, "cells": int, "name": String}; veins also "purity"
var zones: Array[Dictionary] = []
## Vector2i -> PURITY key for every generated deposit a drill can stand on (not trees). Kept apart
## from `deposits` so it survives a deposit being mined out or covered by a building.
var purity := {}
var rare_veins := {}  # Vector2i -> true for the generated rocks and ores that sparkle; kept apart from `deposits` like purity
var framing_palms := {}  # Vector2i -> model id of each framing palm: its deposit is a tree_palm like any other
var flat_purity := false  # everything is normal: a save from before purity was loaded
var richness := 1.0  # the rules' resource_richness: how many hand-mining hits a generated deposit holds

var _rng := RandomNumberGenerator.new()
var _cluster_field: FastNoiseLite
var _edge_noise: FastNoiseLite
var _veins := {}  # ore type -> low-frequency noise, so ores form provinces
var _centres: Array[Dictionary] = []  # accepted cluster centres {"pos": Vector2, "spacing": float}
var _buckets := {}  # Vector2i -> Array of indices into _centres


func generate(p_seed: int, p_map_size := BASE_GRID, p_richness := 1.0, p_version := VERSION) -> WorldGen:
	seed_value = p_seed
	version = p_version
	richness = p_richness
	map_size = GameRules.clamp_map_size(p_map_size)
	grid = maxi(BASE_GRID, map_size)
	spawn_cell = Vector2i(grid / 2, grid / 2)
	_rng.seed = p_seed
	regions.resize(grid * grid)
	_make_regions()
	big_water = null
	if version > FIRST_VERSION:
		big_water = BigWater.new()
		big_water.carve(self)
	_make_shores()
	deposits.clear()
	_centres.clear()
	_buckets.clear()
	_make_noises()
	_seed_start_clusters()
	if big_water != null:
		_stock_island()
		if version >= RICH_BANKS_VERSION:
			_stock_banks()
	_place_clusters()
	_place_singles()
	_ensure_start_resources()
	_ensure_minimums()
	_make_zones()
	if big_water != null:
		_open_ways()
	_assign_purity()
	_pick_rare_veins()
	framing_palms.clear()
	if version >= REAL_PALMS_VERSION:
		_stand_framing_palms()
	return self


## The world `generate` makes from these, and the caller's own to change. Unlike `generate` it may reuse an earlier one.
static func made(p_seed: int, p_map_size: int, p_richness: float, p_version: int) -> WorldGen:
	return WorldReuse.take("map", [p_seed, GameRules.clamp_map_size(p_map_size), p_richness, p_version],
		func() -> WorldGen: return WorldGen.new().generate(p_seed, p_map_size, p_richness, p_version),
		func(world: WorldGen) -> WorldGen: return world.copy())


## The finished world without what only `generate` needs (its noises and cluster centres). Shares nothing with this one.
func copy() -> WorldGen:
	var out := WorldGen.new()
	out.seed_value = seed_value
	out.version = version
	out.big_water = big_water.copy() if big_water != null else null
	out.map_size = map_size
	out.grid = grid
	out.regions = regions.duplicate()
	out.deposits = deposits.duplicate(true)
	out.spawn_cell = spawn_cell
	out.zone_id = zone_id.duplicate()
	out.zones = zones.duplicate(true)
	out.purity = purity.duplicate()
	out.rare_veins = rare_veins.duplicate()
	out.framing_palms = framing_palms.duplicate()
	out.flat_purity = flat_purity
	out.richness = richness
	return out


## How many usual grids this world covers: 1, or 4 on a Large map. Per-map amounts multiply by it.
func area_scale() -> int:
	return (grid * grid) / (BASE_GRID * BASE_GRID)


## The PURITY key of the deposit at `c`; normal where none was rolled (bare ground, trees, meteors).
func purity_at(c: Vector2i) -> String:
	return NORMAL_PURITY if flat_purity else str(purity.get(c, NORMAL_PURITY))


## The PURITY key of the vein zone covering `c`, normal outside veins. Vein extractors use this one.
func vein_purity_at(c: Vector2i) -> String:
	return NORMAL_PURITY if flat_purity else str(zone_at(c).get("purity", NORMAL_PURITY))


func _roll_purity(rng: RandomNumberGenerator, deep: bool) -> String:
	var roll := rng.randf()
	if roll < POOR_CHANCE:
		return "poor"
	return "rich" if roll > 1.0 - (RICH_CHANCE_DEEP if deep else RICH_CHANCE) else NORMAL_PURITY


## Rolls a purity for every drillable deposit and every vein, then lifts poor iron next to the pod and the island's ore.
func _assign_purity() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + PURITY_SEED_OFFSET
	purity.clear()
	for c: Vector2i in deposits:
		var type: String = deposits[c].type
		if Items.is_tree(type):
			continue
		purity[c] = _roll_purity(rng, region_at(c) == Region.HIGHLANDS or zone_at(c).get("type", "") == "vein")
		if type == "iron" and purity[c] == "poor" and c.distance_to(spawn_cell) <= START_CLEAR_IRON:
			purity[c] = NORMAL_PURITY
		elif big_water != null and type in ISLAND_ORES and big_water.part_at(c) == BigWater.Part.ISLAND:
			purity[c] = "rich"
	for z in zones:
		if z.type == "vein":
			z["purity"] = _roll_purity(rng, true)
	for i in grid * grid:  # an iron vein reaching into the start area is not poor either
		var id := zone_id[i]
		if id < 0 or zones[id].ore != "iron" or zones[id].purity != "poor":
			continue
		if Vector2(i % grid, i / grid).distance_to(Vector2(spawn_cell)) <= START_CLEAR_IRON:
			zones[id].purity = NORMAL_PURITY
	if version >= RICH_BANKS_VERSION:
		_enrich_bank_lithium()


## Makes every other lithium deposit on the banks of the big water rich, so at least half of them are.
func _enrich_bank_lithium() -> void:
	var lift := true
	for c: Vector2i in deposits:
		if deposits[c].type == "lithium" and big_water.is_bank(c):
			if lift:
				purity[c] = "rich"
			lift = not lift


## Picks the sparkling veins. They follow from the seed alone, so co-op clients and old saves get the same ones.
func _pick_rare_veins() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + RARE_VEIN_SEED_OFFSET
	rare_veins.clear()
	for c: Vector2i in deposits:
		var type: String = deposits[c].type
		if type != "plant" and not Items.is_tree(type) and rng.randf() < RARE_VEIN_CHANCE:
			rare_veins[c] = true


## True when `cell` is at least `spacing` cells from every key of `placed`.
static func is_spaced(placed: Dictionary, cell: Vector2i, spacing: float) -> bool:
	for other: Vector2i in placed:
		if Vector2(cell).distance_to(Vector2(other)) < spacing:
			return false
	return true


func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < grid and c.y < grid


func region_at(c: Vector2i) -> int:
	if not in_bounds(c):
		return Region.OCEAN
	return regions[c.y * grid + c.x]


func is_water(c: Vector2i) -> bool:
	var r := region_at(c)
	return r == Region.OCEAN or r == Region.LAKE


func is_walkable(c: Vector2i) -> bool:
	return not is_water(c) and not deposits.has(c)


func make_noise(seed_offset: int, freq: float, octaves: int = 4) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_value + seed_offset
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_octaves = octaves
	return n


func _make_regions() -> void:
	var coast := make_noise(1, 0.02)
	var heat := make_noise(2, 0.012)
	var moist := make_noise(3, 0.014)
	var lakes := make_noise(4, 0.03, 3)
	var center := Vector2(grid, grid) / 2.0
	for y in grid:
		for x in grid:
			var p := Vector2(x, y)
			var d := p.distance_to(center) / (map_size / 2.0)  # 0 at centre, 1 at the island edge
			var r: int
			if d + coast.get_noise_2d(x, y) * 0.18 > 0.88:
				r = Region.OCEAN
			elif version == FIRST_VERSION and d > 0.12 and lakes.get_noise_2d(x, y) > 0.37:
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
			regions[y * grid + x] = r


func _make_shores() -> void:
	# Mark shores in place because changing land to shore never affects is_water().
	for y in grid:
		for x in grid:
			var c := Vector2i(x, y)
			if is_water(c):
				continue
			for n in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
				if is_water(c + n):
					regions[y * grid + x] = Region.SHORE
					break


func _make_noises() -> void:
	_cluster_field = make_noise(20, 0.022, 3)
	_edge_noise = make_noise(21, 0.35, 2)
	_veins.clear()
	var i := 0
	for region in REGION_STYLE:
		for ore in REGION_STYLE[region].ores:
			_veins[ore] = make_noise(30 + i, 0.025 + 0.01 * float(i % 3) / 2.0, 2)
			i += 1


## The only writer of deposits: checks the spacing rules, picks a jitter, stores the entry.
func _add(c: Vector2i, type: String, size: int) -> bool:
	if not _can_place(c, Items.is_tree(type)) or _uranium_too_near(type, c):
		return false
	deposits[c] = {"type": type, "hits": _hits_of(type), "size": size,
		"jitter": _rng.randi_range(0, JITTER_COUNT - 1)}
	return true


## Uranium stays far from the middle. Before RICH_BANKS_VERSION its veins and the edges of its clusters could come closer.
func _uranium_too_near(type: String, c: Vector2i) -> bool:
	return version >= RICH_BANKS_VERSION and type == "uranium" and c.distance_to(spawn_cell) < ORE_FAR.uranium * map_size / 2.0


## Hits a new deposit holds. Richness changes this and not the layout, so nothing lands under a saved building.
## Trees regrow, so they keep their own count. E.g. iron, 5 hits: 8 at 1.5x, 4 at 0.7x.
func _hits_of(type: String) -> int:
	var hits: int = Items.DEPOSITS[type].hits
	return hits if Items.is_tree(type) else maxi(1, roundi(hits * richness))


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


## A few deposits of one rare ore on the island in the big lake, worth the trip over the water.
func _stock_island() -> void:
	var ore := ISLAND_ORES[_rng.randi() % ISLAND_ORES.size()]
	for spot in ISLAND_SPOTS:
		_add(big_water.island + spot, ore, 2 if spot == Vector2i.ZERO else 1)


## Ore clusters along the big lake and its river, so following the water pays off.
func _stock_banks() -> void:
	var banks := big_water.banks()
	for ore: String in BANK_ORES:
		var missing: int = BANK_ORES[ore]
		for i in BANK_TRIES:
			if missing == 0:
				break
			var pos := Vector2(banks[_rng.randi() % banks.size()]) + Vector2(0.5, 0.5)
			if _centre_free(pos, BANK_CLUSTER_SPACING):
				_accept_centre(pos, BANK_CLUSTER_SPACING)
				_grow_cluster(pos, "outcrop", ore, BANK_CLUSTER_SCALE)
				missing -= 1


## Passes 1-3: Poisson-disc cluster centres, meadow gaps, then grow each cluster.
func _place_clusters() -> void:
	var darts: Array[Vector2] = []
	for i in int(grid * grid / 16.0):
		darts.append(Vector2(_rng.randf() * grid, _rng.randf() * grid))
	# Shore is a one-cell strip, so it gets its own darts along the coast.
	var shore_cells: Array[Vector2i] = []
	for y in grid:
		for x in grid:
			if regions[y * grid + x] == Region.SHORE:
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
		var open: float = style.open
		if big_water != null and region_at(c) == Region.RED_PLAINS:
			open += WET_MEADOW
		if f < open:
			continue
		var k := clampf(remap(f, open, 0.6, 0.7, 1.35), 0.7, 1.35)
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
	var far := pos.distance_to(Vector2(grid, grid) / 2.0) / (map_size / 2.0)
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
	for y in grid:
		for x in grid:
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
	# The first goal is mining regolith, so some rock must also be in sight of the pod.
	tries = 0
	while _near_spawn("rock", START_SIGHT_RADIUS) < START_SIGHT_ROCKS and tries < 500:
		tries += 1
		var offset := Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(4.0, START_SIGHT_RADIUS - 1.0)
		_add(spawn_cell + Vector2i(offset.round()), "rock", 1)


func _near_spawn(type: String, radius := 12.0) -> int:
	var n := 0
	for c in deposits:
		if deposits[c].type == type and c.distance_to(spawn_cell) < radius:
			n += 1
	return n


func _in_reach(c: Vector2i) -> bool:
	return big_water == null or big_water.is_mainland(c)


func _count_in_reach(type: String) -> int:
	var n := 0
	for c: Vector2i in deposits:
		if deposits[c].type == type and _in_reach(c):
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


## Grows extra clusters of any type that came out below MIN_COUNT, in its home region. With big water only what a walker
## can reach counts.
func _ensure_minimums() -> void:
	for type in MIN_COUNT:
		var home := _home_region(type)
		var cells: Array[Vector2i] = []
		for y in grid:
			for x in grid:
				if regions[y * grid + x] == home and _in_reach(Vector2i(x, y)):
					cells.append(Vector2i(x, y))
		var recipe := "outcrop"
		if type == "rock":
			recipe = "boulders"
		elif Items.is_tree(type) or type == "plant":
			recipe = "grove"
		elif type == "salt":
			recipe = "salt_flat"
		var tries := 0
		while _count_in_reach(type) < MIN_COUNT[type] and tries < 50 and not cells.is_empty():
			tries += 1
			var pos := Vector2(cells[_rng.randi() % cells.size()]) + Vector2(_rng.randf(), _rng.randf())
			_grow_cluster(pos, recipe, type, 1.0)


## Water leaves narrow necks of land that deposits can close. A type that no walker can reach gets a way cleared to it.
func _open_ways() -> void:
	var walk := _walkable_from_start()
	for type: String in MIN_COUNT:
		var found: Array[Vector2i] = []
		for c: Vector2i in deposits:
			if deposits[c].type == type and _in_reach(c):
				found.append(c)
		var beside := func(c: Vector2i) -> bool:
			return World.NEIGHBOURS.any(func(d: Vector2i) -> bool: return in_bounds(c + d) and walk[(c.y + d.y) * grid + c.x + d.x] == 1)
		if not found.is_empty() and not found.any(beside):
			_clear_way(found[0], walk)
			walk = _walkable_from_start()


## 1 for every cell a walker can get to from the crash site around all deposits.
func _walkable_from_start() -> PackedByteArray:
	var walk := PackedByteArray()
	walk.resize(grid * grid)
	var queue: Array[Vector2i] = [spawn_cell]
	walk[spawn_cell.y * grid + spawn_cell.x] = 1
	while not queue.is_empty():
		var c: Vector2i = queue.pop_back()
		for d: Vector2i in World.NEIGHBOURS:
			var n := c + d
			if in_bounds(n) and walk[n.y * grid + n.x] == 0 and is_walkable(n):
				walk[n.y * grid + n.x] = 1
				queue.append(n)
	return walk


## Stands the framing palms on the map, after everything else so they move nothing. Left out are palms that would close a
## way, and palms that would take more open meadow than the map can spare: the start comes first, then the clusters that
## take the least.
func _stand_framing_palms() -> void:
	var framing := PalmFraming.new(self)
	var palms := framing.palms_in(Rect2i(0, 0, grid, grid), framing.ground_open)
	var open := _open_meadow()
	var left := open.count(1)
	var fewest := OPEN_MEADOW_MIN * regions.count(Region.RED_PLAINS) if map_size >= BASE_GRID else SMALL_MAP_MEADOW_KEPT * left
	var order: Array[Vector3i] = []  # beyond the start or not, meadow its cluster takes, place in `palms`
	for i in palms.size():
		var anchor: Vector2i = palms[i].anchor
		order.append(Vector3i(0 if framing.on_clearing_edge(anchor) else 1, _open_cells_near(open, anchor).size(), i))
	order.sort()
	for entry in order:
		var palm := palms[entry.z]
		var cell: Vector2i = palm.cell
		var taken := _open_cells_near(open, cell)
		var has_parent: bool = palm.id != PalmFraming.PUP or framing_palms.has(palm.anchor)
		var has_room := taken.is_empty() or left - taken.size() >= fewest
		if has_parent and has_room and not _closes_way(cell) and _add(cell, "tree_palm", 0):
			framing_palms[cell] = palm.id
			left -= taken.size()
			for i in taken:
				open[i] = 0


## 1 for each cell of the red plains with no deposit within OPEN_MEADOW_GAP, row-major like `regions`.
func _open_meadow() -> PackedByteArray:
	var open := PackedByteArray()
	open.resize(regions.size())
	for i in regions.size():
		open[i] = 1 if regions[i] == Region.RED_PLAINS else 0
	for cell: Vector2i in deposits:
		for i in _open_cells_near(open, cell):
			open[i] = 0
	return open


## The places in `open` that a deposit in `c` takes.
func _open_cells_near(open: PackedByteArray, c: Vector2i) -> PackedInt32Array:
	var out := PackedInt32Array()
	for y in range(maxi(c.y - OPEN_MEADOW_GAP, 0), mini(c.y + OPEN_MEADOW_GAP + 1, grid)):
		for x in range(maxi(c.x - OPEN_MEADOW_GAP, 0), mini(c.x + OPEN_MEADOW_GAP + 1, grid)):
			if open[y * grid + x] == 1:
				out.append(y * grid + x)
	return out


## True if something solid in `c` could part ground that a walker can cross now: the open cells beside it would no longer
## meet around it.
func _closes_way(c: Vector2i) -> bool:
	var ways := 0  # groups of open sides that stay joined over the corners
	for i in AROUND.size() / 2:
		var side := i * 2
		var joined := is_walkable(c + AROUND[side + 1]) and is_walkable(c + AROUND[(side + 2) % AROUND.size()])
		if is_walkable(c + AROUND[side]) and not joined:
			ways += 1
	return ways > 1


## Removes the deposits on the shortest way over land from the deposit at `from` to a cell set in `walk`.
func _clear_way(from: Vector2i, walk: PackedByteArray) -> void:
	var came := {from: from}
	var queue: Array[Vector2i] = [from]
	var head := 0
	while head < queue.size():
		var c := queue[head]
		head += 1
		if walk[c.y * grid + c.x] == 1:
			while c != from:
				deposits.erase(c)
				c = came[c]
			return
		for d: Vector2i in World.NEIGHBOURS:
			if not came.has(c + d) and not is_water(c + d):
				came[c + d] = c
				queue.append(c + d)


## The zone covering a cell as a Dictionary (see `zones`), empty when none.
func zone_at(c: Vector2i) -> Dictionary:
	if not in_bounds(c):
		return {}
	var id := zone_id[c.y * grid + c.x]
	return zones[id] if id >= 0 else {}


## Marks vein, spring, fertile and sunny zones (priority in that order), names them,
## guarantees a start iron and copper vein and enriches veins with extra deposits.
## Works on byte masks (one byte per cell) so a full generate stays fast.
func _make_zones() -> void:
	zones.clear()
	zone_id.resize(grid * grid)
	zone_id.fill(-1)
	var heat := make_noise(2, 0.012)
	var moist := make_noise(3, 0.014)
	var near_lake := _dilate(Region.LAKE, ZONE_SPRING_DIST)
	var near_tree := PackedByteArray()
	near_tree.resize(grid * grid)
	for c in deposits:
		if Items.is_tree(deposits[c].type):
			stamp(near_tree, c, ZONE_TREE_GAP)
	var spring := PackedByteArray()
	var fertile := PackedByteArray()
	var sunny := PackedByteArray()
	for m in [spring, fertile, sunny]:
		m.resize(grid * grid)
	for y in grid:
		for x in grid:
			var i := y * grid + x
			var r := regions[i]
			if r == Region.OCEAN or r == Region.LAKE:
				continue
			spring[i] = near_lake[i]
			if r == Region.JUNGLE and moist.get_noise_2d(x, y) > ZONE_FERTILE:
				fertile[i] = 1
			elif (r == Region.RED_PLAINS or r == Region.HIGHLANDS) and near_tree[i] == 0 and heat.get_noise_2d(x, y) > ZONE_SUNNY:
				sunny[i] = 1
	_zone_veins()
	_zone_start_veins()
	_zone_patches("spring", spring)
	_zone_patches("fertile", fertile)
	_zone_patches("sunny", sunny)
	_name_zones()
	_enrich_veins()


## Mask of cells within `radius` (square) of any cell of `region`.
func _dilate(region: int, radius: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(grid * grid)
	for y in grid:
		for x in grid:
			if regions[y * grid + x] == region:
				stamp(out, Vector2i(x, y), radius)
	return out


func stamp(mask: PackedByteArray, c: Vector2i, radius: int) -> void:
	for y in range(maxi(c.y - radius, 0), mini(c.y + radius + 1, grid)):
		for x in range(maxi(c.x - radius, 0), mini(c.x + radius + 1, grid)):
			mask[y * grid + x] = 1


func _zone_free(c: Vector2i) -> bool:
	return in_bounds(c) and not is_water(c) and zone_id[c.y * grid + c.x] < 0


## Connected components (4-neighbours) of the cells set in `mask` and still free of zones,
## at least `min_cells` big, biggest first.
func _components(mask: PackedByteArray, min_cells: int) -> Array[Array]:
	var seen := PackedByteArray()
	seen.resize(grid * grid)
	var found: Array[Array] = []
	for start in grid * grid:
		if mask[start] == 0 or seen[start] == 1 or zone_id[start] >= 0:
			continue
		var comp: Array[Vector2i] = []
		var queue := PackedInt32Array([start])
		seen[start] = 1
		var head := 0
		while head < queue.size():
			var i := queue[head]
			head += 1
			var x := i % grid
			var y := i / grid
			comp.append(Vector2i(x, y))
			for n in [i - 1 if x > 0 else -1, i + 1 if x < grid - 1 else -1, i - grid, i + grid]:
				if n >= 0 and n < grid * grid and mask[n] == 1 and seen[n] == 0 and zone_id[n] < 0:
					seen[n] = 1
					queue.append(n)
		if comp.size() >= min_cells:
			found.append(comp)
	found.sort_custom(func(a: Array, b: Array) -> bool: return a.size() > b.size())
	return found


## Adds a zone over `cells`. The centre tag sits on the cell nearest the mean.
func _add_zone(type: String, ore: String, cells: Array[Vector2i]) -> void:
	var sum := Vector2.ZERO
	for c in cells:
		sum += Vector2(c)
	var mean := sum / float(cells.size())
	var best := cells[0]
	for c in cells:
		if Vector2(c).distance_to(mean) < Vector2(best).distance_to(mean):
			best = c
	var id := zones.size()
	zones.append({"id": id, "type": type, "ore": ore, "centre": best, "cells": cells.size(), "name": ""})
	for c in cells:
		zone_id[c.y * grid + c.x] = id


func _zone_veins() -> void:
	var clear_sq := (SPAWN_CLEAR + 1.0) * (SPAWN_CLEAR + 1.0)
	for ore in _veins:
		var home := PackedByteArray()  # regions whose ore list holds this ore
		home.resize(Region.size())
		for region in REGION_STYLE:
			home[region] = 1 if REGION_STYLE[region].ores.has(ore) else 0
		var noise: FastNoiseLite = _veins[ore]
		var mask := PackedByteArray()
		mask.resize(grid * grid)
		for y in grid:
			for x in grid:
				var i := y * grid + x
				if home[regions[i]] == 1 and Vector2(x - spawn_cell.x, y - spawn_cell.y).length_squared() >= clear_sq \
						and noise.get_noise_2d(x, y) > ZONE_VEIN and not _uranium_too_near(ore, Vector2i(x, y)):
					mask[i] = 1
		var found := _components(mask, ZONE_MIN_CELLS)
		for k in mini(found.size(), ZONE_MAX_PER_ORE * area_scale()):
			var cells: Array[Vector2i] = []
			cells.assign(found[k])
			_add_zone("vein", ore, cells)


## Start guarantee: an iron and a copper vein within START_VEIN_DIST of spawn. Stamps an
## ellipse on free plains land when the noise gave none.
func _zone_start_veins() -> void:
	for ore in ["iron", "copper"]:
		var ok := false
		for z in zones:
			if z.type == "vein" and z.ore == ore and Vector2(z.centre).distance_to(Vector2(spawn_cell)) <= START_VEIN_DIST:
				ok = true
		var tries := 0
		while tries < 300 and not ok:
			tries += 1
			var centre := Vector2(spawn_cell) + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(14.0, 30.0)
			var cells: Array[Vector2i] = []
			for dy in range(-7, 8):
				for dx in range(-7, 8):
					var c := Vector2i(centre) + Vector2i(dx, dy)
					if Vector2(c).distance_to(centre) <= START_VEIN_RADIUS + _edge_noise.get_noise_2d(c.x, c.y) * 2.0 \
							and _zone_free(c) and c.distance_to(spawn_cell) >= SPAWN_CLEAR + 1.0 \
							and region_at(c) == Region.RED_PLAINS:
						cells.append(c)
			if cells.size() >= ZONE_MIN_CELLS:
				_add_zone("vein", ore, cells)
				ok = true


## One zone per connected patch of `mask` that is still free of zones and big enough to matter.
func _zone_patches(type: String, mask: PackedByteArray) -> void:
	for comp in _components(mask, ZONE_MIN_OTHER):
		var cells: Array[Vector2i] = []
		cells.assign(comp)
		_add_zone(type, "", cells)


## Names zones by type and compass direction from spawn ("Copper vein 2", "North spring").
func _name_zones() -> void:
	var count := {}
	for z in zones:
		var base: String
		if z.type == "vein":
			base = "%s vein" % z.ore.capitalize()
		else:
			var off := Vector2(z.centre - spawn_cell)
			base = "%s %s" % [COMPASS[wrapi(roundi(off.angle() / (TAU / 8.0)), 0, 8)], ZONES[z.type].name]
		count[base] = count.get(base, 0) + 1
		z.name = base if count[base] == 1 else "%s %d" % [base, count[base]]


## Veins with no ore deposit inside get one cluster next to a deposit of their ore (natural clump, so the map stays clustered).
func _enrich_veins() -> void:
	var cells := {}  # zone id -> Array[Vector2i]
	var ore_count := {}  # zone id -> deposits of its ore already inside
	for i in grid * grid:
		var id := zone_id[i]
		if id >= 0 and zones[id].type == "vein":
			var c := Vector2i(i % grid, i / grid)
			if not cells.has(id):
				cells[id] = []
			cells[id].append(c)
			if deposits.get(c, {}).get("type", "") == zones[id].ore:
				ore_count[id] = ore_count.get(id, 0) + 1
	for id in cells:
		var z: Dictionary = zones[id]
		if ore_count.get(id, 0) == 0:
			var busy: Array[Vector2i] = []  # grow beside existing deposits so no new meadow is eaten
			for c in cells[id]:
				if deposits.has(c) and not Items.is_tree(deposits[c].type):
					busy.append(c)
			if not busy.is_empty():
				_grow_cluster(Vector2(busy[_rng.randi() % busy.size()]) + Vector2(0.5, 0.5), "outcrop", z.ore, VEIN_CLUSTER_SCALE)
