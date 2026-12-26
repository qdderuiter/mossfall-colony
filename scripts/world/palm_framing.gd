class_name PalmFraming
extends RefCounted
## Where palms frame the meadow: small clusters on the edge of the colony clearing, on thin meadow fringes and beside tree
## groups. WorldGen stands them on the map as trees; for a save from before that, MeadowScatter draws them as scenery.
## The spots follow from the seed and the map alone. A change here moves trees in saved worlds, so it needs a new
## WorldGen.VERSION, and that is why the ground cover numbers are copies of MeadowScatter's, which art tuning may change.

const PUP := "palm_pup"
const FULL_PALMS: Array[String] = ["palm_tall", "palm_leaning"]
const SQUARE := 6  # cells per side of the square that holds at most one cluster
const CLEAR_CELLS := 7.0  # no palm trunk nearer the crash pod than this
const RING_CELLS := 13.0  # out to here is the edge of the colony clearing, inside the 1.25 zoom view
const FRONT_GAP := 4  # cells south of a building or point of interest (toward the camera) without palms
const SIDE_GAP := 2  # cells on its other sides: about a canopy
const DEPOSIT_GAP := 1  # cells around a deposit without palms, so none hides what can be mined
const GROVE_REACH := 4  # a tree deposit this many cells away makes the spot a tree group
const FRINGE_DENSITY := 0.3  # ground cover thinner than this is a meadow fringe
const RING_CHANCE := 0.14  # share of clearing-edge cells with a cluster: per cell, as rocks there block many
const GROVE_CHANCE := 0.6  # share of squares beyond the edge that grow a cluster, by kind of site
const FRINGE_CHANCE := 0.3
const PUPS := Vector2i(1, 2)  # fewest and most pups at the foot of a palm
const PUP_REACH := Vector2(0.7, 1.3)  # cells from the palm to a pup
const SCALE := Vector2(0.7, 0.9)  # of the 3.4 to 4 m GLBs, so framing stays near silo height
const KEY := 2000  # first hash key of a cluster
## Ground cover: density per region, and the noises behind its patches and clumps.
const REGION_COVER := {
	WorldGen.Region.RED_PLAINS: 1.0,
	WorldGen.Region.JUNGLE: 0.55,
	WorldGen.Region.SHORE: 0.35,
}
const SEED_PATCH := 4101
const PATCH_FREQ := 0.12
const PATCH_BARE := -0.65  # patch noise without cover
const PATCH_FULL := -0.2  # patch noise with full cover
const SEED_CLUMP := 4102
const CLUMP_FREQ := 0.24
const CLUMP_MIX := 0.5
const HASH_X := 73856093
const HASH_Y := 19349663
const HASH_K := 83492791
const HASH_MASK := 0xFFFFFF

var gen: WorldGen
var _patch: FastNoiseLite
var _clump: FastNoiseLite


func _init(p_gen: WorldGen) -> void:
	gen = p_gen
	_patch = gen.make_noise(SEED_PATCH, PATCH_FREQ, 2)
	_clump = gen.make_noise(SEED_CLUMP, CLUMP_FREQ, 2)


## The palms of the clusters anchored in `area`, on the cells that `open` (cell -> bool) allows, each full palm before its
## pups: {id, cell, pos, anchor, scale, yaw}, with pos in cell units. Changes nothing, so it can run on a worker thread.
func palms_in(area: Rect2i, open: Callable) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var first := area.position / SQUARE
	var last := (area.end - Vector2i.ONE) / SQUARE
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var square := Vector2i(x, y)
			var anchor := square * SQUARE + Vector2i(_hash(square, KEY) % SQUARE, _hash(square, KEY + 1) % SQUARE)
			if area.has_point(anchor) and gen.in_bounds(anchor) and not on_clearing_edge(anchor) \
					and _hash01(square, KEY + 2) < site_chance(anchor):
				_add_cluster(anchor, open, out)
	var reach := ceili(RING_CELLS)
	var ring := area.intersection(Rect2i(gen.spawn_cell - Vector2i.ONE * reach, Vector2i.ONE * (reach * 2 + 1)))
	for y in range(ring.position.y, ring.end.y):
		for x in range(ring.position.x, ring.end.x):
			var cell := Vector2i(x, y)
			if on_clearing_edge(cell) and _hash01(cell, KEY + 2) < site_chance(cell):
				_add_cluster(cell, open, out)
	return out


## The chance that a cluster grows on `cell` (per cell on the clearing edge, per square beyond it): 0 unless it is on the
## edge of the colony clearing, in a tree group or on a meadow fringe.
func site_chance(cell: Vector2i) -> float:
	if _from_pod(cell) < CLEAR_CELLS or not REGION_COVER.has(gen.region_at(cell)):
		return 0.0
	if on_clearing_edge(cell):
		return RING_CHANCE
	if _near_deposit(cell, GROVE_REACH, true):
		return GROVE_CHANCE
	return FRINGE_CHANCE if _cover_at(cell) < FRINGE_DENSITY else 0.0


## True if the map leaves room for a palm in `cell`: meadow land off the water line, clear of the pod and of deposits.
func ground_open(cell: Vector2i) -> bool:
	return REGION_COVER.has(gen.region_at(cell)) and _from_pod(cell) >= CLEAR_CELLS and not _near_deposit(cell, DEPOSIT_GAP) \
		and not World.NEIGHBOURS.any(func(d: Vector2i) -> bool: return gen.is_water(cell + d))


## The cells that one of `palms` (cell -> anything) stands on, beside or in front of: {cell: true}. What lies there is
## hard to see, so sites and vents stay away.
static func hidden_cells(palms: Dictionary) -> Dictionary:
	var out := {}
	for palm: Vector2i in palms:
		for dy in range(-FRONT_GAP, SIDE_GAP + 1):
			for dx in range(-SIDE_GAP, SIDE_GAP + 1):
				out[palm + Vector2i(dx, dy)] = true
	return out


## One full palm on `anchor` with a pup or two at its foot.
func _add_cluster(anchor: Vector2i, open: Callable, out: Array[Dictionary]) -> void:
	var pups := PUPS.x + _hash(anchor, KEY + 3) % (PUPS.y - PUPS.x + 1)
	for i in 1 + pups:
		var k := KEY + 10 + i * 5
		var at := Vector2(anchor) + Vector2(0.5, 0.5)
		if i > 0:
			at += Vector2.from_angle(_hash01(anchor, k) * TAU) * lerpf(PUP_REACH.x, PUP_REACH.y, _hash01(anchor, k + 1))
		var cell := Vector2i(at.floor())
		if open.call(cell):
			out.append({"id": PUP if i > 0 else FULL_PALMS[_hash(anchor, k) % FULL_PALMS.size()], "cell": cell, "pos": at,
				"anchor": anchor, "scale": lerpf(SCALE.x, SCALE.y, _hash01(anchor, k + 2)), "yaw": _hash01(anchor, k + 3) * TAU})
		elif i == 0:
			return  # no pups without their palm


func _from_pod(cell: Vector2i) -> float:
	return Vector2(cell - gen.spawn_cell).length()


func on_clearing_edge(cell: Vector2i) -> bool:
	return _from_pod(cell) <= RING_CELLS


func _near_deposit(cell: Vector2i, reach: int, trees_only := false) -> bool:
	for dy in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var d: Dictionary = gen.deposits.get(cell + Vector2i(dx, dy), {})
			if not d.is_empty() and (not trees_only or Items.is_tree(d.type)):
				return true
	return false


## Density of the ground cover in a cell, 0 in clearings and up to 1 in dense patches.
func _cover_at(cell: Vector2i) -> float:
	var p := Vector2(cell) + Vector2(0.5, 0.5)
	var d := smoothstep(PATCH_BARE, PATCH_FULL, _patch.get_noise_2d(p.x, p.y))
	d *= 1.0 - CLUMP_MIX + CLUMP_MIX * (_clump.get_noise_2d(p.x, p.y) * 0.5 + 0.5) * 2.0
	return clampf(d * float(REGION_COVER[gen.region_at(cell)]), 0.0, 1.0)


func _hash(cell: Vector2i, k: int) -> int:
	var h := ((cell.x * HASH_X) ^ (cell.y * HASH_Y) ^ ((k + gen.seed_value) * HASH_K)) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	h = h ^ (h >> 16)
	return h & HASH_MASK


func _hash01(cell: Vector2i, k: int) -> float:
	return float(_hash(cell, k) % 1024) / 1024.0
