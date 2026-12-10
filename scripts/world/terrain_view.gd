class_name TerrainView
extends Sprite2D
## Draws the planet surface with one shader instead of square tiles, so biomes
## melt into each other and water moves. The TileMapLayer in World still holds
## the cells for collision and lookups; it just isn't drawn.

const SHADER := preload("res://scripts/world/terrain.gdshader")
const DEPTH_CELLS := 6.0  # water this many cells from land counts as fully deep


func setup(gen: WorldGen, tile: int) -> void:
	name = "TerrainView"
	centered = false
	scale = Vector2.ONE * tile
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	texture = ImageTexture.create_from_image(_land_weights(gen))
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("land_tex", texture)
	mat.set_shader_parameter("water_tex", ImageTexture.create_from_image(_water_data(gen)))
	mat.set_shader_parameter("map_cells", float(WorldGen.SIZE))
	material = mat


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
