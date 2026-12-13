class_name ColonyYard
extends Node3D
## One shared worn-soil yard under all buildings, drawn as a few Decals on the terrain. A low-res
## mask is built per 12-cell tile from the footprints (soft union of distance falloffs, wobbled by
## noise so close buildings share one yard); the decal texture adds an irregular feathered rim with
## grassy recesses and sparse grit. Deterministic from footprints + world seed, so demolishing,
## rebuilding and loading give the same result. Decals only paint terrain chunks (render layer
## TerrainView.RENDER_LAYER), never models, deposits, plants or colonists, and never water cells.

const NODE_NAME := "ColonyYard"
const TILE_CELLS := 12  # cells per decal tile side
const PAD_CELLS := 3  # mask margin around a tile so neighbours blend; at least REACH_OUT + wobble
const MASK_PPC := 4  # mask pixels per cell
const TEX_PPC := 24  # decal texture pixels per cell
const REACH_IN := 0.6  # soil is solid this far (cells) from a footprint
const REACH_OUT := 1.8  # and fades to nothing at this distance
const DIST_WOBBLE := 0.55  # cells; noise added to the distance so the yard has bays and lobes
const WOBBLE_FREQ := 0.55  # noise cycles per cell for the wobble
const EDGE_NOISE := 0.4  # how far (in mask units) rim noise moves the soil edge
const EDGE_FREQ := 1.3  # rim noise frequency (per cell)
const RECESS_FREQ := 0.45  # low-frequency grassy recess noise (per cell)
const RECESS_AMOUNT := 0.3
const EDGE_LO := 0.32  # mask value where soil starts to show
const EDGE_HI := 0.62  # and where it is fully opaque
const MAX_ALPHA := 0.93  # densest soil still lets a little grass through
const DIRT_DARK := Color(0.56, 0.41, 0.25)  # warm tan packed dirt
const DIRT_LIGHT := Color(0.70, 0.55, 0.35)  # drier, lighter dirt
const TONE_FREQ := 2.1  # dirt tone noise (per cell)
const GRIT_CHANCE := 0.010  # share of soil pixels that carry a pebble
const GRIT_LIGHT := Color(0.80, 0.74, 0.62)
const GRIT_DARK := Color(0.40, 0.32, 0.24)
const DEPTH_M := 2.4  # projection depth, centred on the ground height at the tile centre
const FADE_M := 0.4  # upper and lower fade of the projection
const NOISE_SEED := 4242  # offset added to the world seed

var world: World
var terrain: TerrainView
var _noise: FastNoiseLite
var _decals: Array[Decal] = []  # one per connected group of soil tiles
var _images: Dictionary = {}  # Vector2i tile -> Image (RGBA8, only tiles with soil)
var _dirty: Dictionary = {}  # Vector2i tile -> true


func setup(p_world: World, p_terrain: TerrainView) -> void:
	name = NODE_NAME
	world = p_world
	terrain = p_terrain
	_noise = FastNoiseLite.new()
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 1.0
	_noise.seed = world.gen.seed_value + NOISE_SEED
	world.building_placed.connect(_on_building_changed)
	world.building_removed.connect(_on_building_changed)
	for b: Building in world.buildings.values():
		_mark_building(b)


func _process(_delta: float) -> void:
	rebuild_dirty()


## Rebuilds every tile touched by a building change since the last call.
func rebuild_dirty() -> void:
	if _dirty.is_empty():
		return
	for t: Vector2i in _dirty:
		_build_tile(t)
	_dirty.clear()
	_compose()


## Rebuilds the whole yard from the current buildings (used after loading and by tests).
func rebuild_all() -> void:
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
	_mark_building(b)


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


func _build_tile(t: Vector2i) -> void:
	var origin := Vector2(t * TILE_CELLS)
	var reach := Rect2(origin - Vector2.ONE * PAD_CELLS, Vector2.ONE * (TILE_CELLS + 2.0 * PAD_CELLS))
	var rects: Array[Rect2] = []
	for b: Building in world.buildings.values():
		var r := _rect_of(b)
		if r.intersects(reach):
			rects.append(r)
	_clear_tile(t)
	if rects.is_empty():
		return
	var mask_n := (TILE_CELLS + 2 * PAD_CELLS) * MASK_PPC
	var mask := PackedFloat32Array()
	mask.resize(mask_n * mask_n)
	var mask_origin := origin - Vector2.ONE * PAD_CELLS
	for j in mask_n:
		for i in mask_n:
			var p := mask_origin + (Vector2(i, j) + Vector2(0.5, 0.5)) / MASK_PPC
			var wobble := _noise.get_noise_2d(p.x * WOBBLE_FREQ, p.y * WOBBLE_FREQ) * DIST_WOBBLE
			var open := 1.0  # product of (1 - v): the soft union of all footprints
			for r in rects:
				var dx := maxf(maxf(r.position.x - p.x, p.x - r.end.x), 0.0)
				var dy := maxf(maxf(r.position.y - p.y, p.y - r.end.y), 0.0)
				var d := Vector2(dx, dy).length()
				open *= smoothstep(REACH_IN, REACH_OUT, d + wobble)
			mask[j * mask_n + i] = 1.0 - open
	var water := PackedByteArray()
	water.resize(TILE_CELLS * TILE_CELLS)
	for cy in TILE_CELLS:
		for cx in TILE_CELLS:
			var c := t * TILE_CELLS + Vector2i(cx, cy)
			water[cy * TILE_CELLS + cx] = 1 if (not world.gen.in_bounds(c) or world.gen.is_water(c)) else 0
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
			var rim := _noise.get_noise_2d(p.x * EDGE_FREQ + 91.0, p.y * EDGE_FREQ) * EDGE_NOISE
			var recess := _noise.get_noise_2d(p.x * RECESS_FREQ - 57.0, p.y * RECESS_FREQ + 13.0) * RECESS_AMOUNT
			var a := smoothstep(EDGE_LO, EDGE_HI, f + rim * (1.0 - f) + recess * (1.0 - f)) * MAX_ALPHA
			if a <= 0.01:
				continue
			var tone := clampf(_noise.get_noise_2d(p.x * TONE_FREQ + 33.0, p.y * TONE_FREQ - 71.0) * 1.2 + 0.5, 0.0, 1.0)
			var col := DIRT_DARK.lerp(DIRT_LIGHT, tone).lerp(DIRT_LIGHT, 1.0 - smoothstep(0.5, 1.0, f))
			var g := _hash(Vector2i(floori(p.x * TEX_PPC), floori(p.y * TEX_PPC)))
			if a > 0.5 and g < GRIT_CHANCE:
				col = GRIT_LIGHT if g < GRIT_CHANCE * 0.6 else GRIT_DARK
				a = maxf(a, 0.95)
			img.set_pixel(x, y, Color(col.r, col.g, col.b, a))
			any = true
	if not any:
		return
	_images[t] = img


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


## One decal per group of touching soil tiles: the tile images are blitted into a single texture,
## so no decal edge runs through the yard (adjacent decals would show a faint seam line).
func _compose() -> void:
	for d in _decals:
		d.queue_free()
	_decals.clear()
	var todo: Dictionary = _images.duplicate()
	for start: Vector2i in _images.keys():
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
			var src: Image = _images[t]
			img.blit_rect(src, Rect2i(0, 0, tex_px, tex_px), (t - lo) * tex_px)
		img.generate_mipmaps()
		var d := Decal.new()
		d.name = "Yard_%d_%d" % [lo.x, lo.y]
		var size_m := Vector2(span) * TILE_CELLS * Space.CELL_M
		d.size = Vector3(size_m.x, DEPTH_M, size_m.y)
		d.texture_albedo = ImageTexture.create_from_image(img)
		d.upper_fade = FADE_M
		d.lower_fade = FADE_M
		d.cull_mask = TerrainView.RENDER_LAYER_MASK  # terrain only
		add_child(d)
		var centre := (Vector2(lo) + Vector2(span) * 0.5) * TILE_CELLS
		d.position = Vector3(centre.x * Space.CELL_M, terrain.height_at(centre), centre.y * Space.CELL_M)
		_decals.append(d)
