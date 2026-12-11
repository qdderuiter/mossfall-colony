class_name TerrainView
extends Sprite2D
## Draws the planet surface with one shader instead of square tiles, so biomes
## melt into each other and water moves. The TileMapLayer in World still holds
## the cells for collision and lookups; it just isn't drawn.

const SHADER := preload("res://scripts/world/terrain.gdshader")
const DEPTH_CELLS := 6.0  # water this many cells from land counts as fully deep
const SHADE_RADIUS := 3  # cells: how far a tree or rock tints the ground around it
const SHADE_REACH := 3.2  # distance at which that influence reaches zero
# Seed offsets and frequencies of the baked relief noise.
const HILL_SEED := 777
const HILL_FREQ := 0.035
const RIDGE_FREQ := 0.07

var _gen: WorldGen
var _deposit_img: Image
var _deposit_tex: ImageTexture
var _deposit_off_img: Image
var _deposit_off_tex: ImageTexture
var _shade_img: Image
var _shade_tex: ImageTexture


func setup(gen: WorldGen, tile: int) -> void:
	name = "TerrainView"
	centered = false
	scale = Vector2.ONE * tile
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var land_img := _land_weights(gen)
	texture = ImageTexture.create_from_image(land_img)
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("land_tex", texture)
	mat.set_shader_parameter("water_tex", ImageTexture.create_from_image(_water_data(gen)))
	mat.set_shader_parameter("map_cells", float(WorldGen.SIZE))
	_gen = gen
	_deposit_img = Image.create(WorldGen.SIZE, WorldGen.SIZE, false, Image.FORMAT_RGBA8)
	_deposit_off_img = Image.create(WorldGen.SIZE, WorldGen.SIZE, false, Image.FORMAT_RGBA8)
	for c in gen.deposits:
		_paint_deposit(c)
	_deposit_tex = ImageTexture.create_from_image(_deposit_img)
	_deposit_off_tex = ImageTexture.create_from_image(_deposit_off_img)
	mat.set_shader_parameter("deposit_tex", _deposit_tex)
	mat.set_shader_parameter("deposit_off_tex", _deposit_off_tex)
	_bake_shade()
	_shade_tex = ImageTexture.create_from_image(_shade_img)
	mat.set_shader_parameter("shade_tex", _shade_tex)
	mat.set_shader_parameter("height_tex", ImageTexture.create_from_image(_height_map(gen, land_img)))
	material = mat


## Refresh the disturbed ground under one cell after a deposit appears or is mined out.
func update_deposit(cell: Vector2i) -> void:
	_paint_deposit(cell)
	_deposit_tex.update(_deposit_img)
	_deposit_off_tex.update(_deposit_off_img)
	for y in range(cell.y - SHADE_RADIUS, cell.y + SHADE_RADIUS + 1):
		for x in range(cell.x - SHADE_RADIUS, cell.x + SHADE_RADIUS + 1):
			if _gen.in_bounds(Vector2i(x, y)):
				_shade_img.set_pixel(x, y, _shade_at(Vector2i(x, y)))
	_shade_tex.update(_shade_img)


## Per cell: RGB ground tint from the deposit's colour, A its kind (rock, plant or tree).
## The offset image holds RG the sprite's jitter (in cells, +0.5) and B its size / 2.
func _paint_deposit(c: Vector2i) -> void:
	if not _gen.in_bounds(c):
		return
	var d: Dictionary = _gen.deposits.get(c, {})
	if d.is_empty():
		_deposit_img.set_pixelv(c, Color(0, 0, 0, 0))
		_deposit_off_img.set_pixelv(c, Color(0.5, 0.5, 0, 0))
		return
	var col: Color = Items.DEPOSITS[d.type].color
	var kind := 1.0
	if Items.is_tree(d.type):
		kind = 0.33
	elif d.type == "plant":
		kind = 0.66
	_deposit_img.set_pixelv(c, Color(col.r, col.g, col.b, kind))
	var jit: Vector2 = World.JITTERS[d.jitter] / float(World.TILE)
	_deposit_off_img.set_pixelv(c, Color(jit.x + 0.5, jit.y + 0.5, d.size / 2.0, 1.0))


## Soft influence of one deposit on a cell `d` cells away (1 on top, 0 at SHADE_REACH).
func _shade_weight(d: Vector2i) -> float:
	return 1.0 - smoothstep(0.0, SHADE_REACH, Vector2(d).length())


## Shade value of one cell: R tree proximity, G rock proximity (summed, then clamped).
func _shade_at(c: Vector2i) -> Color:
	var tree := 0.0
	var rock := 0.0
	for dy in range(-SHADE_RADIUS, SHADE_RADIUS + 1):
		for dx in range(-SHADE_RADIUS, SHADE_RADIUS + 1):
			var d: Dictionary = _gen.deposits.get(c + Vector2i(dx, dy), {})
			if d.is_empty():
				continue
			var w := _shade_weight(Vector2i(dx, dy))
			if Items.is_tree(d.type):
				tree += w
			elif d.type != "plant":
				rock += w
	return Color(minf(tree * 0.6, 1.0), minf(rock * 0.8, 1.0), 0.0, 1.0)


## Bakes the tree and rock proximity image by splatting every deposit once.
func _bake_shade() -> void:
	_shade_img = Image.create(WorldGen.SIZE, WorldGen.SIZE, false, Image.FORMAT_RGB8)
	var n := WorldGen.SIZE
	var acc := PackedFloat32Array()
	acc.resize(n * n * 2)
	for c: Vector2i in _gen.deposits:
		var d: Dictionary = _gen.deposits[c]
		var ch := 0 if Items.is_tree(d.type) else 1
		if ch == 1 and d.type == "plant":
			continue
		for dy in range(-SHADE_RADIUS, SHADE_RADIUS + 1):
			for dx in range(-SHADE_RADIUS, SHADE_RADIUS + 1):
				var m := c + Vector2i(dx, dy)
				if _gen.in_bounds(m):
					acc[(m.y * n + m.x) * 2 + ch] += _shade_weight(Vector2i(dx, dy))
	for y in n:
		for x in n:
			var k := (y * n + x) * 2
			_shade_img.set_pixel(x, y, Color(minf(acc[k] * 0.6, 1.0), minf(acc[k + 1] * 0.8, 1.0), 0.0))


## Baked fake height (0 hollow .. 1 hill): rolling noise plus ridges, raised in highlands
## and jungle, sunk toward water. Half-float so the shader's finite-difference normals stay smooth.
func _height_map(gen: WorldGen, land: Image) -> Image:
	var n := WorldGen.SIZE
	var hills := FastNoiseLite.new()
	hills.seed = gen.seed_value + HILL_SEED
	hills.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	hills.fractal_octaves = 4
	hills.frequency = HILL_FREQ
	var ridges := FastNoiseLite.new()
	ridges.seed = gen.seed_value + HILL_SEED + 1
	ridges.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	ridges.fractal_octaves = 2
	ridges.frequency = RIDGE_FREQ
	var h := PackedFloat32Array()
	h.resize(n * n)
	for y in n:
		for x in n:
			var lw := land.get_pixel(x, y)
			var v := 0.55 * hills.get_noise_2d(x, y) + 0.25 * (1.0 - absf(ridges.get_noise_2d(x, y)) * 2.0)
			v += 0.45 * lw.b + 0.15 * lw.g
			if gen.is_water(Vector2i(x, y)):
				v -= 0.4
			h[y * n + x] = v
	h = _blur(h, n, 1)
	h = _blur(h, n, 1)
	var lo := INF
	var hi := -INF
	for v in h:
		lo = minf(lo, v)
		hi = maxf(hi, v)
	var img := Image.create(n, n, false, Image.FORMAT_RH)
	for y in n:
		for x in n:
			var t := (h[y * n + x] - lo) / maxf(hi - lo, 0.001)
			img.set_pixel(x, y, Color(t, 0.0, 0.0))
	return img


func set_daylight(light: float) -> void:
	(material as ShaderMaterial).set_shader_parameter("sun", light)


## R meadow (red plains), G jungle, B highlands, A shore, softened so biomes blend.
func _land_weights(gen: WorldGen) -> Image:
	var n := WorldGen.SIZE
	var w := PackedFloat32Array()
	w.resize(n * n * 4)
	for y in n:
		for x in n:
			var ch := -1
			match gen.region_at(Vector2i(x, y)):
				WorldGen.Region.RED_PLAINS: ch = 0
				WorldGen.Region.JUNGLE: ch = 1
				WorldGen.Region.HIGHLANDS: ch = 2
				WorldGen.Region.SHORE: ch = 3
			if ch >= 0:  # water cells add nothing, so sand stays a thin beach
				w[(y * n + x) * 4 + ch] = 1.0
	for i in 2:
		w = _blur(w, n, 4)
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var k := (y * n + x) * 4
			img.set_pixel(x, y, Color(w[k], w[k + 1], w[k + 2], w[k + 3]))
	return img


## R water mask, G depth (distance from land), B lake vs ocean.
func _water_data(gen: WorldGen) -> Image:
	var n := WorldGen.SIZE
	var dist := PackedFloat32Array()
	dist.resize(n * n)
	var queue: Array[Vector2i] = []
	for y in n:
		for x in n:
			var c := Vector2i(x, y)
			if gen.is_water(c):
				dist[y * n + x] = INF
			else:
				dist[y * n + x] = 0.0
				queue.append(c)
	var head := 0
	while head < queue.size():
		var c := queue[head]
		head += 1
		var d := dist[c.y * n + c.x]
		for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var m: Vector2i = c + o
			if gen.in_bounds(m) and dist[m.y * n + m.x] > d + 1.0:
				dist[m.y * n + m.x] = d + 1.0
				queue.append(m)
	var depth := PackedFloat32Array()
	depth.resize(n * n)
	for i in n * n:
		depth[i] = clampf((dist[i] - 0.5) / DEPTH_CELLS, 0.0, 1.0) if dist[i] < INF else 1.0
	depth = _blur(depth, n, 1)
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var r := gen.region_at(Vector2i(x, y))
			var water := 1.0 if gen.is_water(Vector2i(x, y)) else 0.0
			var lake := 1.0 if r == WorldGen.Region.LAKE else 0.0
			img.set_pixel(x, y, Color(water, depth[y * n + x], lake, 1.0))
	return img


## 3x3 box blur over an n*n grid with `ch` channels per cell.
func _blur(src: PackedFloat32Array, n: int, ch: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(src.size())
	for y in n:
		for x in n:
			for k in ch:
				var sum := 0.0
				var cnt := 0
				for dy in range(-1, 2):
					var yy := y + dy
					if yy < 0 or yy >= n:
						continue
					for dx in range(-1, 2):
						var xx := x + dx
						if xx < 0 or xx >= n:
							continue
						sum += src[(yy * n + xx) * ch + k]
						cnt += 1
				out[(y * n + x) * ch + k] = sum / cnt
	return out
