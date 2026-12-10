class_name World
extends Node2D
## Builds the map from WorldGen data and answers questions about it
## (what is at this cell, mine this deposit, can I collect water here).
## All art is placeholder, painted in code; swap the textures for Blender renders later.

signal deposit_mined(cell: Vector2i, item_id: String)
signal deposit_depleted(cell: Vector2i)
signal building_placed(b: Building)
signal building_removed(b: Building)

const TILE := 64
const VARIANTS := 4
const DEPOSIT_HEIGHT := 96  # deposit sprites stick up above their cell

const REGION_COLORS := {
	WorldGen.Region.OCEAN: Color(0.10, 0.38, 0.55),
	WorldGen.Region.LAKE: Color(0.16, 0.58, 0.66),
	WorldGen.Region.SHORE: Color(0.86, 0.78, 0.60),
	WorldGen.Region.RED_PLAINS: Color(0.72, 0.38, 0.26),
	WorldGen.Region.JUNGLE: Color(0.20, 0.50, 0.30),
	WorldGen.Region.HIGHLANDS: Color(0.62, 0.47, 0.30),
}

@export var objects_parent: Node2D  # y-sorted node shared with players

var gen: WorldGen
var terrain: TileMapLayer
var terrain_view: TerrainView
var atmosphere: Atmosphere
var deposit_layer: TileMapLayer
var _deposit_source_id := 0
var buildings := {}  # Vector2i -> Building
var power := PowerGrid.new()


func build(p_gen: WorldGen) -> void:
	gen = p_gen
	terrain = TileMapLayer.new()
	terrain.name = "Terrain"
	terrain.tile_set = _make_terrain_tileset()
	terrain.visible = false  # cells only; TerrainView paints the ground
	add_child(terrain)
	terrain_view = TerrainView.new()
	terrain_view.setup(gen, TILE)
	add_child(terrain_view)
	atmosphere = Atmosphere.new()
	add_child(atmosphere)

	deposit_layer = TileMapLayer.new()
	deposit_layer.name = "Deposits"
	deposit_layer.y_sort_enabled = true
	deposit_layer.tile_set = _make_deposit_tileset()
	(objects_parent if objects_parent else self).add_child(deposit_layer)

	var rng := RandomNumberGenerator.new()
	rng.seed = gen.seed_value
	for y in WorldGen.SIZE:
		for x in WorldGen.SIZE:
			var c := Vector2i(x, y)
			terrain.set_cell(c, 0, Vector2i(rng.randi() % VARIANTS, gen.region_at(c)))
	for c in gen.deposits:
		_set_deposit_tile(c)


func cell_of(world_pos: Vector2) -> Vector2i:
	return terrain.local_to_map(terrain.to_local(world_pos))


func center_of(cell: Vector2i) -> Vector2:
	return terrain.to_global(terrain.map_to_local(cell))


func map_rect() -> Rect2:
	return Rect2(global_position, Vector2.ONE * WorldGen.SIZE * TILE)


func deposit_at(cell: Vector2i) -> Dictionary:
	return gen.deposits.get(cell, {})


func is_water(cell: Vector2i) -> bool:
	return gen.is_water(cell)


## One hit on a deposit. Returns the item it drops, or "" if nothing is there.
func hit_deposit(cell: Vector2i) -> String:
	var d: Dictionary = gen.deposits.get(cell, {})
	if d.is_empty():
		return ""
	var item: String = Items.DEPOSITS[d.type].item
	d.hits -= 1
	deposit_mined.emit(cell, item)
	if d.hits <= 0:
		gen.deposits.erase(cell)
		deposit_layer.erase_cell(cell)
		deposit_depleted.emit(cell)
	return item


func _process(delta: float) -> void:
	power.update(buildings.values(), GameClock.scaled(delta))
	if terrain_view:
		var light := GameClock.daylight()
		terrain_view.set_daylight(light)
		atmosphere.set_daylight(light)


func find_building(id: String) -> Building:
	for b in buildings.values():
		if b.id == id:
			return b
	return null


func building_at(cell: Vector2i) -> Building:
	return buildings.get(cell)


## Returns "" if the building can go here, otherwise the reason it can't.
func placement_error(id: String, cell: Vector2i) -> String:
	if not gen.in_bounds(cell) or gen.is_water(cell):
		return "Can't build on water"
	if buildings.has(cell):
		return "Something is already here"
	var needs_deposit: bool = Buildings.DEFS[id].get("needs_deposit", false)
	if needs_deposit and not gen.deposits.has(cell):
		return "Place it on a deposit"
	if not needs_deposit and gen.deposits.has(cell):
		return "Clear the deposit first"
	var rect := Rect2(center_of(cell) - Vector2.ONE * TILE / 2.0, Vector2.ONE * TILE).grow(-2)
	for p in get_tree().get_nodes_in_group("players"):
		if rect.has_point(p.global_position):
			return "Step out of the way"
	return ""


func place_building(id: String, cell: Vector2i) -> Building:
	var b: Building = load(Buildings.DEFS[id].script).new()
	b.position = (objects_parent if objects_parent else self).to_local(center_of(cell))
	if Buildings.DEFS[id].get("needs_deposit", false):
		b.set("deposit_type", gen.deposits[cell].type)
		gen.deposits.erase(cell)
		deposit_layer.erase_cell(cell)
	b.setup(id, cell, self)
	buildings[cell] = b
	(objects_parent if objects_parent else self).add_child(b)
	building_placed.emit(b)
	return b


func remove_building(cell: Vector2i) -> Building:
	var b: Building = buildings.get(cell)
	if b == null:
		return null
	buildings.erase(cell)
	if "deposit_type" in b:
		var t: String = b.get("deposit_type")
		gen.deposits[cell] = {"type": t, "hits": Items.DEPOSITS[t].hits}
		_set_deposit_tile(cell)
	building_removed.emit(b)
	b.queue_free()
	return b


func _set_deposit_tile(c: Vector2i) -> void:
	var idx: int = Items.DEPOSIT_ORDER.find(gen.deposits[c].type)
	deposit_layer.set_cell(c, _deposit_source_id, Vector2i(idx, 0))


# --- Placeholder art -------------------------------------------------------

func _make_terrain_tileset() -> TileSet:
	var ts := TileSet.new()
	ts.tile_size = Vector2i(TILE, TILE)
	ts.add_physics_layer()
	var rows := REGION_COLORS.size()
	var img := Image.create(TILE * VARIANTS, TILE * rows, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.06
	for region in REGION_COLORS:
		for v in VARIANTS:
			noise.seed = region * 31 + v
			_paint_ground(img, Vector2i(v * TILE, region * TILE), REGION_COLORS[region], noise)
	var src := TileSetAtlasSource.new()
	src.texture = ImageTexture.create_from_image(img)
	src.texture_region_size = Vector2i(TILE, TILE)
	ts.add_source(src, 0)
	var half := TILE / 2.0
	var square := PackedVector2Array([Vector2(-half, -half), Vector2(half, -half), Vector2(half, half), Vector2(-half, half)])
	for region in REGION_COLORS:
		for v in VARIANTS:
			var coords := Vector2i(v, region)
			src.create_tile(coords)
			if region == WorldGen.Region.OCEAN or region == WorldGen.Region.LAKE:
				var td := src.get_tile_data(coords, 0)
				td.add_collision_polygon(0)
				td.set_collision_polygon_points(0, 0, square)
	return ts


func _paint_ground(img: Image, origin: Vector2i, base: Color, noise: FastNoiseLite) -> void:
	for y in TILE:
		for x in TILE:
			# Noise sampled in world-ish space so neighbouring variants still blend.
			var n := noise.get_noise_2d(x + origin.x * 0.37, y)
			var c := base.lightened(n * 0.12) if n > 0 else base.darkened(-n * 0.12)
			img.set_pixel(origin.x + x, origin.y + y, c)


func _make_deposit_tileset() -> TileSet:
	var ts := TileSet.new()
	ts.tile_size = Vector2i(TILE, TILE)
	ts.add_physics_layer()
	var count := Items.DEPOSIT_ORDER.size()
	var img := Image.create(TILE * count, DEPOSIT_HEIGHT, false, Image.FORMAT_RGBA8)
	for i in count:
		var type: String = Items.DEPOSIT_ORDER[i]
		_paint_deposit(img, i * TILE, type, Items.DEPOSITS[type].color)
	var src := TileSetAtlasSource.new()
	src.texture = ImageTexture.create_from_image(img)
	src.texture_region_size = Vector2i(TILE, DEPOSIT_HEIGHT)
	_deposit_source_id = ts.add_source(src)
	var blob := PackedVector2Array()
	for k in 8:
		blob.append(Vector2.from_angle(k * TAU / 8.0) * Vector2(24, 16) + Vector2(0, 0))
	for i in count:
		var coords := Vector2i(i, 0)
		src.create_tile(coords)
		var td := src.get_tile_data(coords, 0)
		# Region is 96 px tall; shift it so its bottom sits at the bottom of the cell.
		td.texture_origin = Vector2i(0, (DEPOSIT_HEIGHT - TILE) / 2)
		td.y_sort_origin = 12
		td.add_collision_polygon(0)
		td.set_collision_polygon_points(0, 0, blob)
	return ts


## Soft shaded blob with a shadow, so deposits read as standing up from the ground.
func _paint_deposit(img: Image, ox: int, type: String, base: Color) -> void:
	var cx := TILE / 2.0
	var ground_y := DEPOSIT_HEIGHT - 20.0
	var light_dir := Vector2(-0.6, -0.8).normalized()
	for y in DEPOSIT_HEIGHT:
		for x in TILE:
			var p := Vector2(x + 0.5, y + 0.5)
			var col := Color(0, 0, 0, 0)
			# shadow
			var s := (p - Vector2(cx + 4, ground_y + 4)) / Vector2(26, 10)
			if s.length() < 1.0:
				col = Color(0, 0, 0, 0.28 * (1.0 - s.length()))
			# body: ellipsoid, taller for crystal and plants
			var radius := Vector2(24, 26)
			var top := ground_y - 26
			match type:
				"crystal": radius = Vector2(16, 36); top = ground_y - 40
				"plant": radius = Vector2(22, 30); top = ground_y - 32
				"iron": radius = Vector2(26, 24)
			var center := Vector2(cx, top + radius.y * 0.5 + 6)
			var q := (p - center) / radius
			var dist := q.length()
			if dist < 1.0:
				var normal := q.normalized() if dist > 0.001 else Vector2.ZERO
				var shade := 0.75 + 0.35 * normal.dot(light_dir) * dist + 0.15 * (1.0 - dist)
				var body := base * shade
				body.a = 1.0
				if type == "iron" and fmod(x * 0.37 + y * 0.61, 5.0) < 0.8:
					body = body.lerp(Color(0.85, 0.5, 0.35), 0.6)  # rusty streaks
				if type == "crystal" and abs(q.x) < 0.15:
					body = body.lightened(0.35)  # facet highlight
				col = body if dist < 0.95 else body.darkened(0.3)
			img.set_pixel(ox + x, y, col)
