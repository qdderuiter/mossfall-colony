class_name TerrainView
extends Node3D
## Draws the planet surface as 32x32-cell chunk meshes sharing one spatial shader, so biomes
## melt into each other and ponds sit lower than the ground. The TileMapLayer in World still
## holds the cells for collision and lookups; it is never drawn.

const SHADER := preload("res://scripts/world/terrain3d.gdshader")
## Terrain chunks live on their own render layer (not 1), so the ColonyYard decals paint only the ground.
const RENDER_LAYER := 2
const RENDER_LAYER_MASK := 1 << (RENDER_LAYER - 1)
const CHUNK_CELLS := 32  # cells per chunk side
const SUBDIV := 2  # vertices per cell side; relief is baked per cell so more would add nothing
const DEPTH_CELLS := 6.0  # water this many cells from land counts as fully deep
# Relief in metres. Rolling hills come from noise, highlands and jungle sit higher, ponds are
# sunk below the shore so they get banks.
const HILL_SEED := 777
const HILL_FREQ := 0.18
const HILL_M := 0.3
const HIGHLAND_M := 0.5
const JUNGLE_M := 0.12
const BANK_M := 0.8
const HEIGHT_MIN_M := -1.2  # chunk bounding box, so culling never clips the displaced ground
const HEIGHT_MAX_M := 1.2

## Overlay look: premultiplied colour alpha for zone interiors and their one-cell edge band,
## and how fast the Z fade runs (1 / 0.25 s).
const ZONE_FILL_A := 0.3
const ZONE_EDGE_A := 0.65
const ZONE_VEIN_MIX := 0.5  # share of the generic vein colour mixed into the ore colour (keeps coal readable)
const ZONE_FADE_SPEED := 4.0
## Drone hub ranges, shown with the zones: one flat tint however many hubs overlap, plus each hub's own outline.
const RANGE_COLOR := Color(0.45, 0.9, 1.0)
const RANGE_FILL_A := 0.2
const RANGE_EDGE_A := 0.75

## The player switched the zone overlay on with Z.
signal zones_opened

var zone_overlay := 0.0  # current fade 0..1, fed to the shader
var range_overlay := 0.0  # current fade of the drone hub ranges; Z only, placing a building never shows them
var zone_overlay_user := false  # toggled with Z
var zone_overlay_hint := false  # set while placing a zone-aware building
var zone_img: Image
var range_img: Image
var _range_tex: ImageTexture
var material: ShaderMaterial
var chunks: Array[MeshInstance3D] = []
var _gen: WorldGen
var _height_img: Image
var _deposit_img: Image
var _deposit_tex: ImageTexture


func setup(gen: WorldGen) -> void:
	name = "TerrainView"
	_gen = gen
	var land_img := _land_weights(gen)
	var water_img := _water_data(gen)
	_height_img = _height_map(gen, land_img, water_img)
	_deposit_img = Image.create(WorldGen.SIZE, WorldGen.SIZE, false, Image.FORMAT_RGBA8)
	for c in gen.deposits:
		_paint_deposit(c)
	_deposit_tex = ImageTexture.create_from_image(_deposit_img)
	material = ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("land_tex", ImageTexture.create_from_image(land_img))
	material.set_shader_parameter("water_tex", ImageTexture.create_from_image(water_img))
	material.set_shader_parameter("height_tex", ImageTexture.create_from_image(_height_img))
	material.set_shader_parameter("deposit_tex", _deposit_tex)
	zone_img = _zone_image(gen)
	material.set_shader_parameter("zone_tex", ImageTexture.create_from_image(zone_img))
	material.set_shader_parameter("zone_overlay", 0.0)
	material.set_shader_parameter("range_overlay", 0.0)
	range_img = Image.create(WorldGen.SIZE, WorldGen.SIZE, false, Image.FORMAT_RGBA8)
	_range_tex = ImageTexture.create_from_image(range_img)
	material.set_shader_parameter("range_tex", _range_tex)
	material.set_shader_parameter("map_cells", float(WorldGen.SIZE))
	material.set_shader_parameter("cell_m", Space.CELL_M)
	var n := WorldGen.SIZE / CHUNK_CELLS
	for cy in n:
		for cx in n:
			var mi := MeshInstance3D.new()
			mi.name = "Chunk_%d_%d" % [cx, cy]
			mi.mesh = _chunk_mesh(Vector2i(cx, cy) * CHUNK_CELLS)
			mi.material_override = material
			mi.layers = RENDER_LAYER_MASK
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # flat enough to skip
			add_child(mi)
			chunks.append(mi)


## The overlay fades to this (0 or 1): on while Z is on or a zone-aware building is being placed.
var zone_overlay_target: float:
	get:
		return 1.0 if zone_overlay_user or zone_overlay_hint else 0.0


func _unhandled_input(event: InputEvent) -> void:
	if GameSession.typing:
		return
	if event.is_action_pressed("toggle_zones"):
		zone_overlay_user = not zone_overlay_user
		if zone_overlay_user:
			zones_opened.emit()


func _process(delta: float) -> void:
	if zone_overlay != zone_overlay_target:
		zone_overlay = move_toward(zone_overlay, zone_overlay_target, delta * ZONE_FADE_SPEED)
		material.set_shader_parameter("zone_overlay", zone_overlay)
	var range_target := 1.0 if zone_overlay_user else 0.0
	if range_overlay != range_target:
		range_overlay = move_toward(range_overlay, range_target, delta * ZONE_FADE_SPEED)
		material.set_shader_parameter("range_overlay", range_overlay)


## Per cell premultiplied zone colour, alpha higher on the one-cell outline; empty cells are clear.
func _zone_image(gen: WorldGen) -> Image:
	var n := WorldGen.SIZE
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var id := gen.zone_id[y * n + x]
			if id < 0:
				continue
			var z: Dictionary = gen.zones[id]
			var col: Color = WorldGen.ZONES[z.type].color
			if z.type == "vein":
				col = Items.DEPOSITS[z.ore].color.lerp(col, ZONE_VEIN_MIX)
			var edge := false
			for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var m: Vector2i = Vector2i(x, y) + o
				if not gen.in_bounds(m) or gen.zone_id[m.y * n + m.x] != id:
					edge = true
			var a := ZONE_EDGE_A if edge else ZONE_FILL_A
			img.set_pixel(x, y, Color(col.r * a, col.g * a, col.b * a, a))
	return img


## Repaints the range overlay for hubs standing on these cells.
func set_hub_ranges(hub_cells: Array[Vector2i]) -> void:
	range_img.fill(Color(0, 0, 0, 0))
	var map := Rect2i(Vector2i.ZERO, range_img.get_size())
	for c in hub_cells:
		range_img.fill_rect(DroneHub.range_cells(c).intersection(map), _premultiplied(RANGE_COLOR, RANGE_FILL_A))
	var edge := _premultiplied(RANGE_COLOR, RANGE_EDGE_A)
	for c in hub_cells:  # after every fill, so one hub's tint never hides another's outline
		var r := DroneHub.range_cells(c)
		var width := Vector2i(r.size.x, 1)
		var height := Vector2i(1, r.size.y)
		for side: Rect2i in [Rect2i(r.position, width), Rect2i(Vector2i(r.position.x, r.end.y - 1), width),
				Rect2i(r.position, height), Rect2i(Vector2i(r.end.x - 1, r.position.y), height)]:
			range_img.fill_rect(side.intersection(map), edge)
	_range_tex.update(range_img)


func _premultiplied(col: Color, a: float) -> Color:
	return Color(col.r * a, col.g * a, col.b * a, a)


## Refresh the disturbed ground under one cell after a deposit appears or is mined out.
func update_deposit(cell: Vector2i) -> void:
	_paint_deposit(cell)
	_deposit_tex.update(_deposit_img)


func set_daylight(light: float) -> void:
	material.set_shader_parameter("sun", light)
	material.set_shader_parameter("cloud_time", GameClock.elapsed)


## Rain puddles and darkened soil and grass, 0 = dry, 1 = full rain.
func set_wetness(wetness: float) -> void:
	material.set_shader_parameter("wetness", wetness)


## Ground height in metres at a point given in cell units (a cell centre is x + 0.5). This
## samples the same baked texture as the shader, so props placed with it sit on the mesh.
func height_at(cell_pos: Vector2) -> float:
	var n := WorldGen.SIZE
	var p := cell_pos - Vector2(0.5, 0.5)  # texel i holds the cell centre i + 0.5
	var x0 := clampi(int(floor(p.x)), 0, n - 1)
	var y0 := clampi(int(floor(p.y)), 0, n - 1)
	var x1 := mini(x0 + 1, n - 1)
	var y1 := mini(y0 + 1, n - 1)
	var fx := clampf(p.x - x0, 0.0, 1.0)
	var fy := clampf(p.y - y0, 0.0, 1.0)
	var top := lerpf(_height_img.get_pixel(x0, y0).r, _height_img.get_pixel(x1, y0).r, fx)
	var bottom := lerpf(_height_img.get_pixel(x0, y1).r, _height_img.get_pixel(x1, y1).r, fx)
	return lerpf(top, bottom, fy)


## Ground height in metres under a 2D logic position (px).
func height_at_px(px: Vector2) -> float:
	return height_at(px / float(World.TILE))


## One flat grid of CHUNK_CELLS cells. The shader lifts the vertices, so the box is set by hand.
func _chunk_mesh(origin: Vector2i) -> ArrayMesh:
	var cnt := CHUNK_CELLS * SUBDIV
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	verts.resize((cnt + 1) * (cnt + 1))
	uvs.resize(verts.size())
	for j in cnt + 1:
		for i in cnt + 1:
			var cell := Vector2(origin) + Vector2(i, j) / float(SUBDIV)
			var k := j * (cnt + 1) + i
			verts[k] = Vector3(cell.x * Space.CELL_M, 0.0, cell.y * Space.CELL_M)
			uvs[k] = cell / float(WorldGen.SIZE)
	for j in cnt:
		for i in cnt:
			var a := j * (cnt + 1) + i
			idx.append_array([a, a + 1, a + cnt + 1, a + 1, a + cnt + 2, a + cnt + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var size_m := CHUNK_CELLS * Space.CELL_M
	mesh.custom_aabb = AABB(Vector3(origin.x * Space.CELL_M, HEIGHT_MIN_M, origin.y * Space.CELL_M),
		Vector3(size_m, HEIGHT_MAX_M - HEIGHT_MIN_M, size_m))
	return mesh


## Per cell: RGB ground tint from the deposit's colour, A its kind (rock, plant or tree).
func _paint_deposit(c: Vector2i) -> void:
	if not _gen.in_bounds(c):
		return
	var d: Dictionary = _gen.deposits.get(c, {})
	if d.is_empty():
		_deposit_img.set_pixelv(c, Color(0, 0, 0, 0))
		return
	var col: Color = Items.DEPOSITS[d.type].color
	var kind := 1.0
	if Items.is_tree(d.type):
		kind = 0.33
	elif d.type == "plant":
		kind = 0.66
	_deposit_img.set_pixelv(c, Color(col.r, col.g, col.b, kind))


## Ground height in metres per cell centre (float image): noise hills, raised highlands and
## jungle, lakes and sea sunk below the shore. Same recipe the spike did in the vertex shader.
func _height_map(gen: WorldGen, land: Image, water: Image) -> Image:
	var n := WorldGen.SIZE
	var hills := FastNoiseLite.new()
	hills.seed = gen.seed_value + HILL_SEED
	hills.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	hills.fractal_octaves = 3
	hills.frequency = HILL_FREQ
	var h := PackedFloat32Array()
	h.resize(n * n)
	for y in n:
		for x in n:
			var lw := land.get_pixel(x, y)
			var wt := water.get_pixel(x, y)
			var rolling := hills.get_noise_2d(x, y) * HILL_M + lw.b * HIGHLAND_M + lw.g * JUNGLE_M
			var land_part := 1.0 - smoothstep(0.35, 0.6, wt.r)
			var bank := BANK_M * smoothstep(0.3, 0.62, wt.r) * (0.6 + 0.4 * wt.g)
			h[y * n + x] = rolling * land_part - bank
	h = _blur(h, n, 1)
	var img := Image.create(n, n, false, Image.FORMAT_RF)
	for y in n:
		for x in n:
			img.set_pixel(x, y, Color(h[y * n + x], 0.0, 0.0))
	return img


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
