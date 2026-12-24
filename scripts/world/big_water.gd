class_name BigWater
extends RefCounted
## The water of a new world (#944): one big lake with an island in it, a river from that lake to the sea, and smaller
## lakes until the map holds its share of water. Runs on the regions of a WorldGen before shores and deposits, with
## its own random stream. Pure data. Worlds from before it (WorldGen.version 1) have only their scattered lakes.

enum Part { NONE, LAKE, RIVER, ISLAND }

## Map size -> half length and half width of the big lake, radius of its island, the least length of the river (cells), and the share of the land mass
## that is water. The Smallest map keeps more land, it has little room to build.
const SIZES := {
	128: {"lake": Vector2(17, 14), "island": 3.2, "river": 26, "water": 0.16},
	192: {"lake": Vector2(29, 23), "island": 4.0, "river": 46, "water": 0.225},
	256: {"lake": Vector2(33, 26), "island": 4.6, "river": 56, "water": 0.225},
	512: {"lake": Vector2(54, 42), "island": 6.5, "river": 90, "water": 0.225},
}
const LAKE_AT := 0.5  # how far out the lake lies: 0 is the centre of the map, 1 the island edge
const LAKE_TILT := 0.3  # most the lake is turned from lying along the coast, radians
const EDGE_WOBBLE := 0.3  # how far the noise pushes a shoreline in and out, as a share of its radius
const ANGLES := 24  # directions tried for the lake
const RIVER_FROM := 0.7  # where in the lake the river starts, from its middle (0) to its tip (1)
const RIVER_SWEEPS: Array[float] = [1.0, 1.4, 1.8]  # how far round the map the river bends on its way out, radians: the first that is long enough
const RIVER_BENDS := 1.5  # full waves on the way
const RIVER_WAVE := 0.05  # how far a wave swings, radians
const RIVER_RADIUS := 1.9  # at its narrowest the river is 3 cells wide
const RIVER_WIDER := 0.8  # extra radius at its widest
const RIVER_STEPS := 600  # points along the river; closer together than a cell on every map size
const DRY_START := 0.16  # no water this close to the crash site, in the same measure as LAKE_AT
const BANK := 4  # small lakes keep this many cells from the big water
const FORD_FOR := 60  # land cut off from the crash site gets a ford from this many cells; smaller bits stay islets
const BANK_REACH := 4  # land this close to the big lake or its river (cells, square distance) is its bank
const SEED_OFFSET := 60

var parts := PackedByteArray()  # Part per cell, row-major
var mainland := PackedByteArray()  # 1 for land a walker can reach from the crash site, fords included
var island := Vector2i.ZERO  # its middle
var river: Array[Vector2i] = []  # the river's middle line, from the lake to the sea

var _grid := 0  # cells a side
var _near_water := PackedByteArray()  # 1 within BANK_REACH of the big lake or its river
var _gen: WorldGen  # only while carving: it holds this object, and a pair that hold each other are never freed
var _rng := RandomNumberGenerator.new()
var _wobble: FastNoiseLite


func carve(gen: WorldGen) -> void:
	_gen = gen
	_grid = gen.grid
	_rng.seed = gen.seed_value + SEED_OFFSET
	_wobble = gen.make_noise(SEED_OFFSET, 0.06, 2)
	parts.resize(gen.grid * gen.grid)
	parts.fill(Part.NONE)
	var size: Dictionary = SIZES[gen.map_size]
	var axes: Vector2 = size.lake
	var direction := _pick_direction(axes)
	var middle := _centre() + Vector2.from_angle(direction) * LAKE_AT * _radius()
	var turn := direction + PI / 2.0 + _rng.randf_range(-LAKE_TILT, LAKE_TILT)
	_stamp_ellipse(middle, axes, turn, Part.LAKE)
	island = Vector2i(middle + Vector2(_rng.randf_range(-0.2, 0.2) * axes.x, _rng.randf_range(-0.15, 0.15) * axes.y).rotated(turn))
	_stamp_ellipse(Vector2(island) + Vector2(0.5, 0.5), Vector2.ONE * float(size.island), 0.0, Part.ISLAND)
	_carve_river(middle, Vector2.from_angle(direction + PI / 2.0) * axes.x * RIVER_FROM, int(size.river))
	_fill_small_lakes(float(size.water))
	_cut_fords()
	_mark_near_water()
	_gen = null


func copy() -> BigWater:
	var out := BigWater.new()
	out.parts = parts.duplicate()
	out.mainland = mainland.duplicate()
	out.island = island
	out.river = river.duplicate()
	out._near_water = _near_water.duplicate()
	out._grid = _grid
	return out


func part_at(c: Vector2i) -> int:
	var inside := c.x >= 0 and c.y >= 0 and c.x < _grid and c.y < _grid
	return parts[c.y * _grid + c.x] if inside else Part.NONE


## Can a walker from the crash site get to this cell, as far as water goes?
func is_mainland(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < _grid and c.y < _grid and mainland[c.y * _grid + c.x] == 1


## Is this land on the bank of the big lake or its river? The island is not: nobody walks there.
func is_bank(c: Vector2i) -> bool:
	return is_mainland(c) and _near_water[c.y * _grid + c.x] == 1


func banks() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for i in mainland.size():
		if mainland[i] == 1 and _near_water[i] == 1:
			out.append(Vector2i(i % _grid, i / _grid))
	return out


func _centre() -> Vector2:
	return Vector2(_grid, _grid) / 2.0


## Cells from the middle of the map to the island edge.
func _radius() -> float:
	return _gen.map_size / 2.0


## A direction whose lake stays clear of the sea all round; when none does, the one that comes closest.
func _pick_direction(axes: Vector2) -> float:
	var first := _rng.randf() * TAU
	var best := first
	var most_dry := -1
	for i in ANGLES:
		var direction := first + TAU * i / ANGLES
		var middle := _centre() + Vector2.from_angle(direction) * LAKE_AT * _radius()
		var dry := 0
		for k in ANGLES:
			var edge := (Vector2.from_angle(TAU * k / ANGLES) * axes * (1.0 + EDGE_WOBBLE)).rotated(direction + PI / 2.0)
			dry += 0 if _gen.region_at(Vector2i(middle + edge)) == WorldGen.Region.OCEAN else 1
		if dry > most_dry:
			most_dry = dry
			best = direction
		if dry == ANGLES:
			break
	return best


func _stamp_ellipse(middle: Vector2, axes: Vector2, turn: float, part: Part) -> void:
	var reach := ceili(maxf(axes.x, axes.y) * (1.0 + EDGE_WOBBLE))
	for dy in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var c := Vector2i(middle) + Vector2i(dx, dy)
			var q := (Vector2(c) + Vector2(0.5, 0.5) - middle).rotated(-turn) / axes
			if q.length() + _wobble.get_noise_2d(c.x, c.y) * EDGE_WOBBLE < 1.0:
				_set_part(c, part)


## Turns the cell into `part`. The sea stays the sea.
func _set_part(c: Vector2i, part: Part) -> void:
	if _gen.region_at(c) == WorldGen.Region.OCEAN:
		return
	var i := c.y * _grid + c.x
	parts[i] = part
	_gen.regions[i] = WorldGen.Region.HIGHLANDS if part == Part.ISLAND else WorldGen.Region.LAKE


## Carves the first way to the sea that is at least `wanted` cells long, or else the longest. `tip` leads from the middle
## of the lake to where the river may start; it may also start on the other side.
func _carve_river(middle: Vector2, tip: Vector2, wanted: int) -> void:
	var side := 1.0 if _rng.randf() < 0.5 else -1.0
	var phase := _rng.randf() * TAU
	for sweep in RIVER_SWEEPS:
		for way: float in [side, -side]:
			var line := _river_line(middle + tip * way, way * sweep, phase)
			if line.size() > river.size() and river.size() < wanted:
				river = line
	for c in river:
		_stamp_river(c, RIVER_RADIUS + (_wobble.get_noise_2d(c.x, c.y) + 0.5) * RIVER_WIDER)


## The cells from the lake's shore to the sea, starting at `from` in the lake and bending `sweep` radians round the map.
func _river_line(from: Vector2, sweep: float, phase: float) -> Array[Vector2i]:
	var line: Array[Vector2i] = []
	var start := from - _centre()
	for step in RIVER_STEPS:
		var t := step / float(RIVER_STEPS)
		var angle := start.angle() + sweep * t + (sin(t * TAU * RIVER_BENDS + phase) - sin(phase)) * RIVER_WAVE
		var c := Vector2i(_centre() + Vector2.from_angle(angle) * lerpf(start.length(), _radius(), t))
		if _gen.region_at(c) == WorldGen.Region.OCEAN:
			break
		if part_at(c) == Part.LAKE:
			line.clear()  # it touched the lake again: the river starts here
		elif line.is_empty() or line[-1] != c:
			line.append(c)
	return line


func _stamp_river(middle: Vector2i, radius: float) -> void:
	var reach := ceili(radius)
	for dy in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var c := middle + Vector2i(dx, dy)
			if Vector2(dx, dy).length() <= radius and part_at(c) == Part.NONE:
				_set_part(c, Part.RIVER)


## Floods the lowest ground away from the start and the big water until `share` of the land mass is water.
func _fill_small_lakes(share: float) -> void:
	var near_big := PackedByteArray()
	near_big.resize(_grid * _grid)
	for i in _grid * _grid:
		if parts[i] != Part.NONE:
			_gen.stamp(near_big, Vector2i(i % _grid, i / _grid), BANK)
	var depth := _gen.make_noise(4, 0.022, 3)
	var land_mass := 0
	var wet := 0
	var cells := PackedInt32Array()
	var depths := PackedFloat32Array()
	for i in _grid * _grid:
		if _gen.regions[i] == WorldGen.Region.OCEAN:
			continue
		land_mass += 1
		if _gen.regions[i] == WorldGen.Region.LAKE:
			wet += 1
			continue
		var c := Vector2(i % _grid, i / _grid)
		if near_big[i] == 0 and c.distance_to(_centre()) > DRY_START * _radius():
			cells.append(i)
			depths.append(depth.get_noise_2d(c.x, c.y))
	var missing := roundi(land_mass * share) - wet
	if missing <= 0 or cells.size() <= missing:
		return
	var sorted := depths.duplicate()
	sorted.sort()
	var level := sorted[sorted.size() - missing]
	for k in cells.size():
		if depths[k] >= level:
			_gen.regions[cells[k]] = WorldGen.Region.LAKE


# --- Fords --------------------------------------------------------------------

## Joins every larger piece of land that water cut off from the crash site, except the island. A piece behind the sea
## stays as it is. Prefers a way through small lakes, so the river stays open for boats where it can.
func _cut_fords() -> void:
	var labels := PackedInt32Array()
	labels.resize(_grid * _grid)
	var sizes := {}  # label -> cells
	for start in labels.size():
		if labels[start] == 0 and not _is_wet(start):
			sizes[sizes.size() + 1] = _label_piece(labels, start, sizes.size() + 1)
	var home := labels[_gen.spawn_cell.y * _grid + _gen.spawn_cell.x]
	var lonely := labels[island.y * _grid + island.x]
	var joined := {home: true}
	var waiting: Array = sizes.keys().filter(func(label: int) -> bool:
		return label != home and label != lonely and int(sizes[label]) >= FORD_FOR)
	for through_river: bool in [false, true]:
		var progress := true
		while progress:  # a piece may only be reachable over one that was joined before it
			progress = false
			for label: int in waiting.duplicate():
				if _ford(labels, label, joined, through_river):
					joined[label] = true
					waiting.erase(label)
					progress = true
	_label_mainland()


func _mark_near_water() -> void:
	_near_water.resize(_grid * _grid)
	for i in parts.size():
		if parts[i] == Part.LAKE or parts[i] == Part.RIVER:
			_gen.stamp(_near_water, Vector2i(i % _grid, i / _grid), BANK_REACH)


func _label_mainland() -> void:
	var labels := PackedInt32Array()
	labels.resize(_grid * _grid)
	_label_piece(labels, _gen.spawn_cell.y * _grid + _gen.spawn_cell.x, 1)
	mainland.resize(labels.size())
	for i in labels.size():
		mainland[i] = labels[i]


## Writes `label` on the connected piece of land that holds the cell `start`. Returns how many cells it has.
func _label_piece(labels: PackedInt32Array, start: int, label: int) -> int:
	var queue := PackedInt32Array([start])
	labels[start] = label
	var head := 0
	while head < queue.size():
		for n in _beside(queue[head]):
			if labels[n] == 0 and not _is_wet(n):
				labels[n] = label
				queue.append(n)
		head += 1
	return queue.size()


func _is_wet(i: int) -> bool:
	return _gen.regions[i] == WorldGen.Region.LAKE or _gen.regions[i] == WorldGen.Region.OCEAN


func _beside(i: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	if i % _grid > 0:
		out.append(i - 1)
	if i % _grid < _grid - 1:
		out.append(i + 1)
	if i >= _grid:
		out.append(i - _grid)
	if i < _grid * (_grid - 1):
		out.append(i + _grid)
	return out


## Lays the shortest strip of ground, two cells wide, from the piece `label` over lake water to a joined piece.
## False when there is no way: the sea and the big lake are never crossed, the river only with `through_river`.
func _ford(labels: PackedInt32Array, label: int, joined: Dictionary, through_river: bool) -> bool:
	var came := {}  # cell index -> the one before it on the way
	var queue := PackedInt32Array()
	for i in labels.size():
		if labels[i] == label:
			queue.append(i)
			came[i] = -1
	var head := 0
	while head < queue.size():
		var i := queue[head]
		head += 1
		for n in _beside(i):
			if came.has(n):
				continue
			if joined.has(labels[n]):
				_lay_ford(labels, label, came, i)
				return true
			var crossable := parts[n] == Part.NONE or (through_river and parts[n] == Part.RIVER)
			if crossable and _gen.regions[n] == WorldGen.Region.LAKE:
				came[n] = i
				queue.append(n)
	return false


func _lay_ford(labels: PackedInt32Array, label: int, came: Dictionary, last: int) -> void:
	var i := last
	while i >= 0 and labels[i] != label:
		var before: int = came[i]
		for n: int in [i, i + 1, i + _grid]:
			if _gen.regions[n] == WorldGen.Region.LAKE and parts[n] != Part.LAKE:
				_gen.regions[n] = WorldGen.Region.RED_PLAINS
				parts[n] = Part.NONE
		i = before
