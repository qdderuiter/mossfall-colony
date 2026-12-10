class_name World
extends Node2D
## Builds the map from WorldGen data and answers questions about it
## (what is at this cell, mine this deposit, can I collect water here).
## Terrain is still placeholder art painted in code; deposits and trees are Blender renders.

signal deposit_mined(cell: Vector2i, item_id: String)
signal deposit_depleted(cell: Vector2i)
signal building_placed(b: Building)
signal building_removed(b: Building)

const TILE := 64
const VARIANTS := 4
## Deposits and trees are Blender renders (tools/blender/resource_sprites.py),
## drawn at the colonist's scale: render pixels x 0.4 = world pixels.
const RES_SCALE := 0.4
const RES_TILE := 160  # TILE / RES_SCALE
const DEPOSIT_SHEET := preload("res://assets/resources/deposits.png")
const TREE_SHEET := preload("res://assets/resources/trees.png")
const DEPOSIT_CELL := Vector2i(224, 256)
const DEPOSIT_ANCHOR := Vector2i(112, 196)  # ground point under the deposit, in its cell
const TREE_CELL := Vector2i(448, 640)
const TREE_ANCHOR := Vector2i(224, 560)
const GROUND_DROP := 20  # render px the ground point sits below the cell centre
const RESOURCE_SHADER := preload("res://scripts/world/resource_sprite.gdshader")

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
var _tree_source_id := 1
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
	deposit_layer.scale = Vector2.ONE * RES_SCALE
	deposit_layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	deposit_layer.tile_set = _make_deposit_tileset()
	var res_mat := ShaderMaterial.new()
	res_mat.shader = RESOURCE_SHADER
	deposit_layer.material = res_mat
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
		terrain_view.update_deposit(cell)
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
	if needs_deposit and Items.is_tree(gen.deposits[cell].type):
		return "Chop the tree instead"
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
		terrain_view.update_deposit(cell)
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
		terrain_view.update_deposit(cell)
	building_removed.emit(b)
	b.queue_free()
	return b


func _set_deposit_tile(c: Vector2i) -> void:
	var type: String = gen.deposits[c].type
	var variant := posmod(hash(c), Items.VARIANTS)
	if Items.is_tree(type):
		deposit_layer.set_cell(c, _tree_source_id, Vector2i(Items.TREE_SHEET.find(type), variant))
	else:
		deposit_layer.set_cell(c, _deposit_source_id, Vector2i(Items.DEPOSIT_SHEET.find(type), variant))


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
	ts.tile_size = Vector2i(RES_TILE, RES_TILE)
	ts.add_physics_layer()
	# Rocks block most of their cell; trees only at the trunk.
	var blob := PackedVector2Array()
	var trunk := PackedVector2Array()
	for k in 8:
		var dir := Vector2.from_angle(k * TAU / 8.0)
		blob.append(dir * Vector2(60, 40) + Vector2(0, GROUND_DROP - 8))
		trunk.append(dir * Vector2(30, 20) + Vector2(0, GROUND_DROP))
	_deposit_source_id = _add_sheet(ts, DEPOSIT_SHEET, Items.DEPOSIT_SHEET.size(), DEPOSIT_CELL, DEPOSIT_ANCHOR, blob)
	_tree_source_id = _add_sheet(ts, TREE_SHEET, Items.TREE_SHEET.size(), TREE_CELL, TREE_ANCHOR, trunk)
	return ts


## Adds one sheet (columns = types, rows = variants) as an atlas source.
## Each tile is shifted so the rendered ground point lands just below the cell centre.
func _add_sheet(ts: TileSet, tex: Texture2D, cols: int, cell: Vector2i, anchor: Vector2i, shape: PackedVector2Array) -> int:
	var src := TileSetAtlasSource.new()
	src.texture = tex
	src.texture_region_size = cell
	var id := ts.add_source(src)
	var origin := Vector2i(0, anchor.y - cell.y / 2 - GROUND_DROP)
	for col in cols:
		for row in Items.VARIANTS:
			var coords := Vector2i(col, row)
			src.create_tile(coords)
			var td := src.get_tile_data(coords, 0)
			td.texture_origin = origin
			td.y_sort_origin = GROUND_DROP
			td.add_collision_polygon(0)
			td.set_collision_polygon_points(0, 0, shape)
	return id
