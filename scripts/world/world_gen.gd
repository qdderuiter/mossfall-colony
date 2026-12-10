class_name WorldGen
extends RefCounted
## Generates a fixed-size planet map: an ocean ring around four land regions,
## lakes, and resource deposits. Pure data, no nodes, so it is easy to test.

enum Region { OCEAN, LAKE, SHORE, RED_PLAINS, JUNGLE, HIGHLANDS }

const SIZE := 256

var seed_value: int
var regions := PackedByteArray()  # Region per cell, row-major
var deposits := {}  # Vector2i -> {"type": String, "hits": int}
var spawn_cell := Vector2i(SIZE / 2, SIZE / 2)

var _rng := RandomNumberGenerator.new()


func generate(p_seed: int) -> WorldGen:
	seed_value = p_seed
	_rng.seed = p_seed
	regions.resize(SIZE * SIZE)
	_make_regions()
	_make_shores()
	_place_deposits()
	_ensure_start_resources()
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


func _place_deposits() -> void:
	var iron_veins := _noise(5, 0.08, 2)
	var crystal_veins := _noise(6, 0.1, 2)
	for y in SIZE:
		for x in SIZE:
			var c := Vector2i(x, y)
			if c.distance_to(spawn_cell) < 3.0:
				continue
			var roll := _rng.randf()
			var type := ""
			match region_at(c):
				Region.RED_PLAINS:
					if iron_veins.get_noise_2d(x, y) > 0.35 and roll < 0.25:
						type = "iron"
					elif roll < 0.045:
						type = "rock"
				Region.JUNGLE:
					if roll < 0.09:
						type = "plant"
					elif roll < 0.11:
						type = "rock"
				Region.HIGHLANDS:
					if crystal_veins.get_noise_2d(x, y) > 0.4 and roll < 0.2:
						type = "crystal"
					elif roll < 0.05:
						type = "rock"
			if type != "":
				deposits[c] = {"type": type, "hits": Items.DEPOSITS[type].hits}


## Guarantees a few rocks and an iron cluster close to the crash site,
## so the first minutes never depend on a lucky seed.
func _ensure_start_resources() -> void:
	var placed := {"rock": 0, "iron": 0}
	for c in deposits:
		if c.distance_to(spawn_cell) < 12.0 and deposits[c].type in placed:
			placed[deposits[c].type] += 1
	var want := {"rock": 6, "iron": 4}
	for type in want:
		var tries := 0
		while placed[type] < want[type] and tries < 500:
			tries += 1
			var c := spawn_cell + Vector2i(_rng.randi_range(-10, 10), _rng.randi_range(-10, 10))
			if c.distance_to(spawn_cell) < 4.0 or not is_walkable(c):
				continue
			deposits[c] = {"type": type, "hits": Items.DEPOSITS[type].hits}
			placed[type] += 1
