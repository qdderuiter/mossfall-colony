extends "res://tests/test_base.gd"
## Colony yard, trails, meadow, deposits and visibility.

## Lattice point -> byte that hash() in terrain3d.gdshader gives for it, read back from the GPU. The corners of the baked
## window, one point near its middle, and one that wraps to 255 when a step is not rounded to 32 bits.
const GROUND_HASHES := {Vector2i(-1408, -256): 129, Vector2i(639, 1791): 215, Vector2i(1, 0): 176, Vector2i(18, -25): 0}
const YARD_FRAMES := 3000  # most frames the background soil may take; headless frames are short
const MIN_DENSE_SAMPLES := 50  # sampled open cells that must carry dense cover
## Clearings are about 1.5% of the sampled open cells: 52 on seed 42 before the big lake (#951) took an eighth of the
## open land, 44 since. The floor only has to show that they are not a stray cell or two.
const MIN_CLEARING_SAMPLES := 20


func run() -> bool:
	await _test_terrain_shader()
	await _test_colony_capture()
	await _test_colony_yard()
	await _test_yard_trails()
	await _test_meadow_scatter()
	await _test_deposit_models()
	await _test_player_visibility()
	await _test_edge_cover()
	await _test_meadow_and_yard_bounds()
	await _test_highlands_scatter()
	await _test_shore_scatter()
	await _test_plants_off_vents()
	return true


## #358: terrain3d.gdshader loads and binds to terrain chunks.
func _test_terrain_shader() -> void:
	print("Terrain shader")
	var shader := load("res://scripts/world/terrain3d.gdshader") as Shader
	var main := await _fresh_run()
	var tv: TerrainView = main.world.terrain_view
	check(shader != null and tv.material != null and tv.material.shader == shader and not tv.chunks.is_empty()
		and tv.chunks.all(func(m: MeshInstance3D) -> bool: return m.material_override == tv.material),
		"terrain shader loads and binds to terrain chunks")
	var others: Array[Material] = []
	for root: Node3D in [main.views, main.meadow]:
		for mi: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
			others.append_array(_opaque_materials(mi))
	check(not others.is_empty() and others.all(func(m: Material) -> bool: return m.render_priority < tv.material.render_priority),
		"the ground is drawn after all %d opaque prop and plant surfaces, so its shader skips what they hide" % others.size())
	var noise := (tv.material.get_shader_parameter("noise_tex") as Texture2D).get_image()
	check(noise.get_size() == Vector2i.ONE * int(tv.material.get_shader_parameter("noise_size")), "the ground shader knows the size of its baked noise")
	for point: Vector2i in GROUND_HASHES:
		var texel := Vector2i(posmod(point.x, GroundNoise.SIZE), posmod(point.y, GroundNoise.SIZE))
		var baked := roundi(noise.get_pixelv(texel).r * 255.0)
		check(baked == GROUND_HASHES[point], "baked ground noise at %s is the shader's hash (%d)" % [point, baked])
	main.queue_free()
	await get_tree().process_frame


## The materials a mesh or batch is drawn with, without the alpha-blended ones (those are drawn after all opaque ones).
func _opaque_materials(node: GeometryInstance3D) -> Array[Material]:
	var mesh: Mesh = null
	if node is MeshInstance3D:
		mesh = (node as MeshInstance3D).mesh
	elif node is MultiMeshInstance3D and (node as MultiMeshInstance3D).multimesh != null:
		mesh = (node as MultiMeshInstance3D).multimesh.mesh
	var out: Array[Material] = []
	for i in mesh.get_surface_count() if mesh != null else 0:
		var material := node.material_override if node.material_override != null else mesh.surface_get_material(i)
		var blended := material is BaseMaterial3D and (material as BaseMaterial3D).transparency == BaseMaterial3D.TRANSPARENCY_ALPHA
		if material != null and not blended:
			out.append(material)
	return out


## #99: the reference colony layout used by tests/screenshot.gd colony=1 places its buildings and the player.
func _test_colony_capture() -> void:
	print("Colony capture layout")
	var main := await _fresh_run()
	var shot: GDScript = load("res://tests/screenshot.gd")
	var player: Player = main.get_node("Logic/Objects/Player1")
	var placed: Array[Building] = shot.place_colony(main.world, player)
	var counts := {}
	for b in placed:
		counts[b.id] = counts.get(b.id, 0) + 1
	for entry: Array in shot.COLONY_LAYOUT:
		check(Buildings.DEFS.has(entry[0]), "colony layout uses an existing building: " + str(entry[0]))
		check(not str(entry[0]).contains("oxygen"), "colony layout has no oxygen building: " + str(entry[0]))
	check(counts.get("silo", 0) == 1, "colony layout places the silo")
	check(counts.get("solar", 0) == 2, "colony layout places two solar panels")
	check(counts.get("battery", 0) == 1, "colony layout places the battery")
	check(counts.get("drone_hub", 0) == 1, "colony layout places the drone hub")
	var silo: Building = main.world.find_building("silo")
	check(silo != null and player.global_position.x < silo.global_position.x, "the player stands left of the silo")
	main.queue_free()
	await get_tree().process_frame


## The shared colony yard: soil under and between buildings, none on water, identical after rebuild, remove, load.
func _test_colony_yard() -> void:
	print("Colony yard")
	var main := await _fresh_run()
	var world: World = main.world
	var views: StopgapViews = main.views
	var yard := views.yard
	check(yard != null and yard.get_parent() == views, "the views own one colony yard")
	check(views.find_children("SoilPatch", "Decal", true, false).is_empty(), "the per-drill soil patch is gone")
	var spawn := world.gen.spawn_cell
	var a_spot := _spot_near(world, "crate", spawn + Vector2i(-6, 0))
	var a := world.place_building("crate", a_spot)
	var b_spot := _spot_near(world, "crate", a_spot + Vector2i(3, 0))
	var b := world.place_building("crate", b_spot)
	yard.rebuild_dirty()
	check(yard.tile_count() > 0 and yard.soil_at(a.cell) > 0.5, "soil lies under a placed building")
	check(yard.soil_at(b.cell) > 0.5, "the neighbour has soil too")
	var between := Vector2i((a.cell.x + b.cell.x) / 2, a.cell.y)
	check(world.building_at(between) != null or yard.soil_at(between) > 0.3, "the gap between close buildings is soil (one shared yard)")
	var decals := yard.find_children("Yard_*", "Decal", false, false)
	check(not decals.is_empty() and decals.all(func(d: Decal) -> bool: return d.cull_mask == TerrainView.RENDER_LAYER_MASK), "yard decals only cull the terrain layer")
	check(views.terrain.chunks.all(func(m: MeshInstance3D) -> bool: return m.layers == TerrainView.RENDER_LAYER_MASK), "terrain chunks sit on the decal layer")
	var model: Node3D = views.buildings._buildings[a]
	check(ModelLoader.mesh_instances(model).all(func(m: MeshInstance3D) -> bool: return (m.layers & TerrainView.RENDER_LAYER_MASK) == 0), "building models are not on the decal layer")
	var h0 := yard.image_hash()
	var far := yard.soil_at(spawn + Vector2i(20, 20))
	check(far == 0.0, "no soil far from any building")
	# Remove and place again: identical image.
	world.remove_building(b.cell)
	yard.rebuild_dirty()
	check(yard.image_hash() != h0 and yard.soil_at(b.cell) < 0.2, "removing a building takes its soil away")
	world.place_building("crate", b_spot)
	yard.rebuild_dirty()
	check(yard.image_hash() == h0, "remove then place gives the identical yard")
	await _test_yard_in_background(world, yard, b_spot)
	# Restoring a snapshot, and a from-scratch rebuild, give the same yard.
	var snap: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	world.restore(snap)
	yard.rebuild_dirty()
	check(yard.image_hash() == h0, "restore gives the identical yard")
	yard.rebuild_all()
	check(yard.image_hash() == h0, "a full rebuild gives the identical yard")
	# No soil on water: a footprint-free check over every water cell near built tiles.
	var painted_water := 0
	for t: Vector2i in yard._images.keys():
		for cy in ColonyYard.TILE_CELLS:
			for cx in ColonyYard.TILE_CELLS:
				var c: Vector2i = t * ColonyYard.TILE_CELLS + Vector2i(cx, cy)
				if world.gen.in_bounds(c) and world.gen.is_water(c) and yard.soil_at(c) > 0.0:
					painted_water += 1
	check(painted_water == 0, "no soil on water cells")
	main.queue_free()
	await get_tree().process_frame


## Building must not stall a frame (#525): the soil textures are joined on another thread. The old soil shows until then,
## the tiles are reported once, and the picture equals the one a direct rebuild gives.
func _test_yard_in_background(world: World, yard: ColonyYard, spot: Vector2i) -> void:
	var picture := func() -> Dictionary:  # position -> size and texture; not the node name, which two rebuilds in one frame change
		var out := {}
		for d in yard._decals:
			out[d.position] = [d.size, hash(d.texture_albedo.get_image().get_data())]
		return out
	var direct: Dictionary = picture.call()
	world.remove_building(spot)
	yard.rebuild_dirty()
	var bare: Dictionary = picture.call()
	var reports: Array[int] = [0]
	var count := func(_rects: Array[Rect2i]) -> void: reports[0] += 1
	yard.tiles_rebuilt.connect(count)
	world.place_building("crate", spot)
	var joined_apart := false
	for _i in YARD_FRAMES:
		await get_tree().process_frame
		if not yard._compose.is_empty():
			joined_apart = joined_apart or (yard.is_busy() and reports[0] == 0 and picture.call() == bare)
		if not yard.is_busy():
			break
	yard.tiles_rebuilt.disconnect(count)
	check(joined_apart, "the old soil shows while the new textures are joined on another thread")
	check(not yard.is_busy() and reports[0] == 1, "then the tiles are reported once (%d)" % reports[0])
	check(bare != direct and picture.call() == direct, "and the soil is the same as after a direct rebuild")


## The meadow plant scatter: clusters and clearings, open ground only, rebuilt around buildings and deposits.
func _test_meadow_scatter() -> void:
	print("Meadow scatter")
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.world_seed = 42
	add_child(main)
	await get_tree().process_frame
	var world: World = main.world
	var scatter: MeadowScatter = main.meadow
	check(scatter != null and scatter.instance_count() > 1000, "seed 42 grows meadow plants (%d)" % scatter.instance_count())
	# setup scatters on worker threads (#689); rebuild_all() does the same work on this one
	var threaded := hash([scatter._data, scatter._edge_data])
	scatter.rebuild_all()
	check(hash([scatter._data, scatter._edge_data]) == threaded, "the threaded scatter matches a rebuild on the main thread")
	var dense := 0
	var clear := 0
	for y in range(0, WorldGen.BASE_GRID, 2):
		for x in range(0, WorldGen.BASE_GRID, 2):
			var c := Vector2i(x, y)
			if scatter.cell_is_open(c):
				var d := scatter.density_at(c)
				dense += 1 if d > 0.6 else 0
				clear += 1 if d <= 0.0 else 0
	check(dense > MIN_DENSE_SAMPLES and clear > MIN_CLEARING_SAMPLES, "dense patches (%d) and open clearings (%d) both exist" % [dense, clear])
	var planted := scatter.planted_cells()
	var bad := 0
	for c: Vector2i in planted:
		if world.gen.is_water(c) or world.gen.deposits.has(c) or world.building_at(c) != null:
			bad += 1
	check(bad == 0, "no plant on water, deposits or buildings (%d)" % bad)
	var near := 0
	for c in [world.gen.spawn_cell + Vector2i(1, 1), world.gen.spawn_cell + Vector2i(-2, 0)]:
		near += 1 if planted.has(c) else 0
	check(near == 0, "the colony site stays open")
	# Build on a planted spot: the cover goes away, then comes back when it is removed.
	var spot := Vector2i(-1, -1)
	var best := 0.0
	for y in range(world.gen.spawn_cell.y - 30, world.gen.spawn_cell.y + 30):
		for x in range(world.gen.spawn_cell.x - 30, world.gen.spawn_cell.x + 30):
			var c := Vector2i(x, y)
			if scatter.cell_is_open(c) and scatter.cell_is_open(c + Vector2i(1, 0)) and world.placement_error("crate", c) == "" \
					and scatter.density_at(c) > best:
				best = scatter.density_at(c)
				spot = c
	check(spot.x >= 0, "found a planted spot to build on")
	var before := scatter.instance_count()
	var crate := world.place_building("crate", spot)
	var after_place := scatter.instance_count()
	var planted2 := scatter.planted_cells()
	check(crate != null and after_place < before and not planted2.has(spot), "building removes the cover (%d -> %d)" % [before, after_place])
	check(not scatter.cell_is_open(spot + Vector2i(1, 0)), "the margin around a building stays open")
	world.remove_building(spot)
	check(scatter.instance_count() == before, "removing the building restores the same cover (%d)" % scatter.instance_count())
	# Mining a deposit out frees its cell; restoring it blocks the cell again.
	var dep := Vector2i(-1, -1)
	for c: Vector2i in world.gen.deposits:
		var r: Vector2i = c - world.gen.spawn_cell
		if world.gen.region_at(c) == WorldGen.Region.RED_PLAINS and maxi(absi(r.x), absi(r.y)) > 8 \
				and world.building_at(c) == null and not world.is_water(c + Vector2i(1, 0)) and not world.is_water(c + Vector2i(-1, 0)) \
				and not world.is_water(c + Vector2i(0, 1)) and not world.is_water(c + Vector2i(0, -1)):
			dep = c
			break
	check(dep.x >= 0 and not scatter.cell_is_open(dep), "a deposit cell holds no cover")
	var saved: Dictionary = world.gen.deposits[dep].duplicate()
	while world.gen.deposits.has(dep):
		world.hit_deposit(dep)
	check(scatter.cell_is_open(dep), "mining a deposit out opens its cell")
	world.gen.deposits[dep] = saved
	world.deposit_restored.emit(dep)
	check(not scatter.cell_is_open(dep) and not scatter.planted_cells().has(dep), "a restored deposit holds no cover again")
	check(main.get_node("MeadowScatter").get_child_count() > 0, "meadow is a node under the game scene")
	var all_plain := true
	for chunk: Array in scatter._chunks.values():
		for m: MultiMeshInstance3D in chunk:
			all_plain = all_plain and m.get_child_count() == 0 and m.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	check(all_plain, "meadow instances carry no collision or pick bodies")
	var unshadowed := true
	for chunk: Array in scatter._chunks.values():
		for m: MultiMeshInstance3D in chunk:
			unshadowed = unshadowed and m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	check(unshadowed, "no meadow plant casts a shadow (#498)")
	main.queue_free()
	await get_tree().process_frame


## Deposits are lit glTF models grounded on the terrain; mining, covering and restoring leave no residue.
func _test_deposit_models() -> void:
	print("Deposit models")
	var main := await _fresh_run()
	var world: World = main.world
	var views: StopgapViews = main.views
	var cell := Vector2i(-1, -1)
	var tree_cell := Vector2i(-1, -1)
	for c: Vector2i in world.gen.deposits:
		var kind: String = world.gen.deposits[c].type
		if cell.x < 0 and kind == "iron" and world.building_at(c) == null:
			cell = c
		if tree_cell.x < 0 and Items.is_tree(kind) and kind != "tree_palm":  # palms are models (#111)
			tree_cell = c
	check(cell.x >= 0, "seed 42 has an iron deposit")
	check(views.props.has_model_prop(cell) and views.props.batch_count() > 0, "a deposit cell has a batched model prop")
	if views.props.has_model_prop(cell):
		var ground := world.terrain_view.height_at_px((Vector2(cell) + Vector2(0.5, 0.5)) * float(World.TILE) + (world.sprite_info(cell).jitter as Vector2))
		check(views.props.model_transform(cell).origin.y <= ground + 0.001, "the model never floats above the ground under its centre")
		for mmi in views.props.find_children("Props_*", "MultiMeshInstance3D", false, false):
			check((mmi as MultiMeshInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "deposit models cast real shadows")
			break
	check(views.props.batch_count() * 4 < world.gen.deposits.size(), "deposit models are batched: %d MultiMeshes for %d deposits" % [views.props.batch_count(), world.gen.deposits.size()])
	check(main.meadow.get_child_count() < 1200 and main.meadow.instance_count() > 0, "meadow draws from a bounded number of MultiMeshes (%d)" % main.meadow.get_child_count())
	var plant_cell := Vector2i(-1, -1)
	for c: Vector2i in world.gen.deposits:
		if world.gen.deposits[c].type == "plant":
			plant_cell = c
			break
	if plant_cell.x >= 0:
		check(views.props.has_model_prop(plant_cell), "plants are models too")
	if tree_cell.x >= 0:
		check(views.props._props[tree_cell] is Sprite3D, "trees without a model keep the sprite fallback")
	var models_before := views.props.batched_count() - views.props.batched_count(true)
	var children_before := views.props.get_child_count()
	for i in 20:
		if world.gen.deposits.has(cell):
			world.hit_deposit(cell)
	await get_tree().process_frame
	check(not views.props.has_prop(cell), "mining a deposit out removes its prop")
	check(views.props.batched_count() - views.props.batched_count(true) == models_before - 1, "no model is left behind after mining")
	world.gen.deposits[cell] = {"type": "iron", "hits": 3, "size": 1, "jitter": 0}
	world.deposit_restored.emit(cell)
	check(views.props.has_model_prop(cell), "restoring the deposit brings the model back")
	check(views.props.batched_count() - views.props.batched_count(true) == models_before, "exactly one model after restore")
	var crate := world.place_building("crate", cell)
	if crate != null:
		check(not views.props.has_prop(cell), "covering a deposit hides its model")
		world.remove_building(cell)
		check(views.props.has_model_prop(cell), "removing the building shows the model again")
	check(views.props.get_child_count() >= children_before - 1, "child count stays sane")
	main.queue_free()


## Tag layout never overlaps and keeps clear of heads; the colonist carries the see-through outline.
func _test_player_visibility() -> void:
	var bounds := Rect2(0, 0, 1600, 900)
	var a := Rect2(700, 400, 90, 24)
	var wanted: Array[Rect2] = [a, a, Rect2(705, 410, 90, 24), Rect2(40, 2, 90, 24)]
	var head: Array[Rect2] = [Rect2(690, 300, 44, 78)]
	var laid := TagLayout.resolve(wanted, head, bounds)
	check(laid.size() == wanted.size(), "layout returns one rect per tag")
	var overlap := false
	for i in laid.size():
		check(bounds.encloses(laid[i]), "tag %d stays on screen" % i)
		check(not laid[i].intersects(head[0]), "tag %d clears the head box" % i)
		for j in range(i + 1, laid.size()):
			if laid[i].intersects(laid[j]):
				overlap = true
	check(not overlap, "stacked tags do not overlap")
	check(laid[0].position.y < a.position.y + 0.1 or not laid[0].intersects(head[0]), "first tag has priority")
	var free := TagLayout.resolve([Rect2(10, 10, 50, 20)] as Array[Rect2], [] as Array[Rect2], bounds)
	check(free[0] == Rect2(10, 10, 50, 20), "a free tag does not move")
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	await get_tree().process_frame
	var views: StopgapViews = main.find_child("StopgapViews", true, false)
	var p: Player = main.get_node("Logic/Objects/Player1")
	var model: Node3D = views._players[p].model
	var with_overlay := 0
	for mi in ModelLoader.mesh_instances(model):
		if mi.material_overlay is ShaderMaterial and not mi.name.begins_with(StopgapViews.PICK_PREFIX):
			with_overlay += 1
	check(with_overlay > 0, "the player model has the see-through outline overlay")
	check(StopgapViews.XRAY_SHADER.code.contains("hint_depth_texture"), "outline shader reads the depth texture")
	main.queue_free()
	await get_tree().process_frame


## #107: small stones and wildflowers along the yard rim and grass patch borders.
func _test_edge_cover() -> void:
	print("Edge cover")
	var main := await _fresh_run()
	var world: World = main.world
	var scatter: MeadowScatter = main.meadow
	check(scatter.yard == main.views.yard, "the scatter reads the colony yard")
	var spawn := world.gen.spawn_cell
	var spots: Array[Vector2i] = []
	for off: Vector2i in [Vector2i(-7, 0), Vector2i(-7, 4), Vector2i(-11, 2), Vector2i(-4, -6)]:
		var spot := _spot_near(world, "crate", spawn + off)
		if world.place_building("crate", spot) != null:
			spots.append(spot)
	await get_tree().process_frame
	await get_tree().process_frame
	var yard: ColonyYard = main.views.yard
	check(scatter.edge_count("stone") > 20 and scatter.edge_count("blossom") > 5,
		"seed 42 has stones (%d) and wildflowers (%d)" % [scatter.edge_count("stone"), scatter.edge_count("blossom")])
	# Keep-out: nothing on water, deposits, buildings or beside a building.
	var bad := 0
	for id in ["stone", "blossom"]:
		for item: Dictionary in scatter.edge_items(id):
			var c: Vector2i = item.cell
			if world.gen.is_water(c) or world.gen.deposits.has(c) or not scatter.edge_cell_open(c):
				bad += 1
			for d in [Vector2i.ZERO, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				if world.building_at(c + d) != null:
					bad += 1
	check(bad == 0, "no edge cover on water, deposits or beside buildings (%d)" % bad)
	# Stones cluster near the yard edge: a much higher density within 5 cells of a building than far away.
	var near_cells := 0
	var far_cells := 0
	for y in range(spawn.y - 40, spawn.y + 40):
		for x in range(spawn.x - 40, spawn.x + 40):
			var c := Vector2i(x, y)
			if not scatter.edge_cell_open(c):
				continue
			if _near_any(c, spots, 5):
				near_cells += 1
			elif not _near_any(c, spots, 9):
				far_cells += 1
	var near_stones := 0
	var far_stones := 0
	var rim_stones := 0
	for item: Dictionary in scatter.edge_items("stone"):
		var c: Vector2i = item.cell
		if absi(c.x - spawn.x) > 40 or absi(c.y - spawn.y) > 40:
			continue
		if _near_any(c, spots, 5):
			near_stones += 1
			var touches := yard.soil_at(c) > 0.03
			for d: Vector2i in World.NEIGHBOURS:
				touches = touches or yard.soil_at(c + d) > 0.03
			rim_stones += 1 if touches else 0
		elif not _near_any(c, spots, 9):
			far_stones += 1
	var near_d := float(near_stones) / maxi(near_cells, 1)
	var far_d := float(far_stones) / maxi(far_cells, 1)
	check(near_stones > 10 and near_d > 3.0 * far_d, "stones gather at the yard (%.2f per cell vs %.2f far away)" % [near_d, far_d])
	check(rim_stones * 2 > near_stones, "most yard stones lie on or beside the soil (%d of %d)" % [rim_stones, near_stones])
	# Deterministic: a rebuild, and a save and restore, give identical positions.
	var h0 := scatter.edge_hash()
	var n0 := scatter.edge_count()
	scatter._build_edge_chunk(scatter._chunk_of(spots[0]))
	check(scatter.edge_hash() == h0, "rebuilding a chunk gives the same positions")
	var snap: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	world.restore(snap)
	await get_tree().process_frame
	await get_tree().process_frame
	check(scatter.edge_hash() == h0 and scatter.edge_count() == n0, "same edge cover after restore")
	# Removing a building moves its edge cover; placing it again brings the same back.
	world.remove_building(spots[0])
	await get_tree().process_frame
	await get_tree().process_frame
	check(scatter.edge_hash() != h0, "removing a building changes the edge cover")
	world.place_building("crate", spots[0])
	await get_tree().process_frame
	await get_tree().process_frame
	check(scatter.edge_hash() == h0, "placing it again restores the same edge cover")
	var plain := true
	for chunk: Array in scatter._edge_chunks.values():
		for m: MultiMeshInstance3D in chunk:
			plain = plain and m.get_child_count() == 0
	check(plain, "edge cover has no collision or pick bodies")
	var blossoms_unshadowed := true
	for chunk: Array in scatter._edge_chunks.values():
		for m: MultiMeshInstance3D in chunk:
			if m.name.ends_with("_blossom"):
				blossoms_unshadowed = blossoms_unshadowed and m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	check(blossoms_unshadowed, "edge blossoms cast no shadow (#498)")
	main.queue_free()
	await get_tree().process_frame


func _near_any(c: Vector2i, spots: Array[Vector2i], r: int) -> bool:
	for s in spots:
		if maxi(absi(c.x - s.x), absi(c.y - s.y)) <= r:
			return true
	return false


## Yard trails (#108): deterministic from the buildings, branching, never over water.
func _test_yard_trails() -> void:
	print("Yard trails")
	var main := await _fresh_run()
	var world: World = main.world
	var yard: ColonyYard = main.views.yard
	var spawn := world.gen.spawn_cell
	var spot := _spot_near(world, "crate", spawn + Vector2i(-6, 0))
	var a := world.place_building("crate", spot)
	var spot2 := _spot_near(world, "crate", spot + Vector2i(4, 2))
	var b := world.place_building("crate", spot2)
	yard.rebuild_dirty()
	check(yard.trail_segment_count() > 4, "the yard grows trails towards deposits and the crash site (%d)" % yard.trail_segment_count())
	var water := 0
	for p in yard.trail_points():
		var c := Vector2i(floori(p.x), floori(p.y))
		if not world.gen.in_bounds(c) or world.gen.is_water(c):
			water += 1
	check(water == 0, "no trail point on water or off the map")
	var painted_water := 0
	for t: Vector2i in yard._images.keys():
		for cy in ColonyYard.TILE_CELLS:
			for cx in ColonyYard.TILE_CELLS:
				var c: Vector2i = t * ColonyYard.TILE_CELLS + Vector2i(cx, cy)
				if world.gen.in_bounds(c) and world.gen.is_water(c) and yard.soil_at(c) > 0.0:
					painted_water += 1
	check(painted_water == 0, "no soil from trails on water cells")
	var h0 := yard.image_hash()
	var pts0 := yard.trail_points()
	world.remove_building(b.cell)
	yard.rebuild_dirty()
	check(yard.image_hash() != h0, "removing a building changes the trails and yard")
	world.place_building("crate", spot2)
	yard.rebuild_dirty()
	check(yard.image_hash() == h0 and yard.trail_points() == pts0, "demolish and rebuild gives the identical trails")
	var snap: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	world.restore(snap)
	yard.rebuild_dirty()
	check(yard.image_hash() == h0, "load gives the identical trails")
	yard.rebuild_all()
	check(yard.image_hash() == h0 and yard.trail_points() == pts0, "a full rebuild gives the identical trails")
	# a trail reaches soil outside the packed yard: some trail point lies more than the yard reach from every building
	var far := 0
	for p in pts0:
		var near := false
		for bb: Building in world.buildings.values():
			var r := ColonyYard._rect_of(bb)
			if r.grow(ColonyYard.REACH_OUT + 1.0).has_point(p):
				near = true
		far += 0 if near else 1
	check(far > 0, "trails run out past the packed yard")
	main.queue_free()
	await get_tree().process_frame


## #359: meadow cluster density bounds, intra-cell hash spread, and tightened colony yard/stone sizing.
func _test_meadow_and_yard_bounds() -> void:
	print("Meadow and yard bounds (#359)")
	check(ColonyYard.REACH_IN <= 0.25 and ColonyYard.REACH_OUT <= 1.0 and ColonyYard.DIST_WOBBLE <= 0.35,
		"colony yard reach/wobble stay tight (in=%.2f out=%.2f wobble=%.2f)" % [ColonyYard.REACH_IN, ColonyYard.REACH_OUT, ColonyYard.DIST_WOBBLE])
	check(MeadowScatter.STONE_SCALE.y <= 0.18 and MeadowScatter.STONE_SCALE.x < MeadowScatter.STONE_SCALE.y,
		"yard stones stay pebble-sized (%.2f..%.2f)" % [MeadowScatter.STONE_SCALE.x, MeadowScatter.STONE_SCALE.y])
	for s in [42, 7]:
		var main: Node = load("res://scenes/main.tscn").instantiate()
		main.world_seed = s
		add_child(main)
		await get_tree().process_frame
		var world: World = main.world
		var scatter: MeadowScatter = main.meadow
		var planted := scatter.planted_cells()
		var spawn := world.gen.spawn_cell
		var open_near := 0
		var planted_near := 0
		var sum_d := 0.0
		for dy in range(-14, 15):
			for dx in range(-14, 15):
				var c := spawn + Vector2i(dx, dy)
				if scatter.cell_is_open(c):
					open_near += 1
					sum_d += scatter.density_at(c)
					if planted.has(c):
						planted_near += 1
		var avg_d := sum_d / maxf(open_near, 1)
		var share := float(planted_near) / maxf(open_near, 1)
		check(open_near > 100 and share >= 0.70 and avg_d >= 0.30,
			"seed %d meadow near spawn stays well-covered (%.0f%% planted, avg density %.2f)" % [s, share * 100.0, avg_d])
		var centre_planted := 0
		for dy in range(-MeadowScatter.SPAWN_CLEAR, MeadowScatter.SPAWN_CLEAR + 1):
			for dx in range(-MeadowScatter.SPAWN_CLEAR, MeadowScatter.SPAWN_CLEAR + 1):
				if planted.has(spawn + Vector2i(dx, dy)):
					centre_planted += 1
		check(centre_planted == 0, "seed %d keeps the colony centre clear (%d)" % [s, centre_planted])
		var unique_buckets := {}
		var sample_cell := spawn + Vector2i(10, 10)
		for i in 10:
			var k := 10 + i * 7
			var bx := int(scatter._hash01(sample_cell, k) * 16.0)
			var by := int(scatter._hash01(sample_cell, k + 1) * 16.0)
			unique_buckets[Vector2i(bx, by)] = true
		check(unique_buckets.size() >= 7, "seed %d scatter hash spreads plants across the cell (%d/10 buckets)" % [s, unique_buckets.size()])
		main.queue_free()
		await get_tree().process_frame


## #360: highlands use clustered jittered pebbles and sparse flora with keep-out and determinism.
func _test_highlands_scatter() -> void:
	print("Highlands scatter (#360)")
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.world_seed = 42
	add_child(main)
	await get_tree().process_frame
	var world: World = main.world
	var scatter: MeadowScatter = main.meadow
	var pebbles := scatter.highland_count("pebbles")
	var stones := scatter.highland_count("stone")
	var flora := scatter.highland_count() - pebbles - stones
	check(pebbles > 500 and stones > 50 and flora > 500,
		"seed 42 highlands grow clustered pebbles (%d), scree (%d) and sparse flora (%d)" % [pebbles, stones, flora])
	var open_cells := 0
	var dense_pebble := 0
	var bare_pebble := 0
	var bare_flora := 0
	var build_spot := Vector2i(-1, -1)
	for y in range(8, WorldGen.BASE_GRID - 8):
		for x in range(8, WorldGen.BASE_GRID - 8):
			var c := Vector2i(x, y)
			if not scatter.highland_cell_open(c):
				continue
			open_cells += 1
			var pd := scatter.highland_pebble_density(c)
			var fd := scatter.highland_flora_density(c)
			dense_pebble += 1 if pd > 0.6 else 0
			bare_pebble += 1 if pd <= 0.0 else 0
			bare_flora += 1 if fd <= 0.0 else 0
			if build_spot.x < 0 and pd > 0.5 and world.placement_error("crate", c) == "":
				build_spot = c
	check(dense_pebble > 100 and bare_pebble > 100 and bare_flora > open_cells / 4,
		"highlands form pebble drifts (%d dense / %d open) with sparse flora (%d bare of %d)" % [dense_pebble, bare_pebble, bare_flora, open_cells])
	var highland_density := float(flora) / maxi(open_cells, 1)
	check(highland_density < MeadowScatter.MAX_PER_CELL * 0.35,
		"highlands flora stays sparser than meadow (%.2f/cell)" % highland_density)
	# Non-grid placement: fractional coordinates of pebbles spread across many sub-cell buckets.
	var fx_buckets := {}
	var fy_buckets := {}
	var bad := 0
	for item: Dictionary in scatter.highland_items():
		var c: Vector2i = item.cell
		if world.gen.region_at(c) != WorldGen.Region.HIGHLANDS or world.gen.is_water(c) \
				or world.gen.deposits.has(c) or not scatter.highland_cell_open(c):
			bad += 1
		if item.id == "pebbles" and fx_buckets.size() < 20:
			var f := (item.pos as Vector2) - Vector2(c)
			fx_buckets[int(f.x * 20.0)] = true
			fy_buckets[int(f.y * 20.0)] = true
	check(bad == 0, "no highland scatter on water, deposits, buildings or outside highlands (%d)" % bad)
	check(fx_buckets.size() >= 12 and fy_buckets.size() >= 12,
		"highland pebbles use jittered non-grid positions (%d x / %d y buckets)" % [fx_buckets.size(), fy_buckets.size()])
	check(scatter.get_child_count() < 1200, "meadow and highlands keep bounded MultiMeshes (%d)" % scatter.get_child_count())
	# Determinism and building keep-out.
	var h0 := scatter.highland_hash()
	scatter.rebuild_all()
	check(scatter.highland_hash() == h0, "rebuilding highlands gives the exact same positions")
	check(build_spot.x >= 0, "found a rocky highland cell to test building keep-out")
	if build_spot.x >= 0:
		world.place_building("crate", build_spot)
		check(scatter.highland_hash() != h0 and not scatter.highland_cell_open(build_spot),
			"placing a building clears surrounding highland scatter")
		world.remove_building(build_spot)
		check(scatter.highland_hash() == h0, "removing the building restores highland scatter exactly")
	main.queue_free()
	await get_tree().process_frame


## #337: reeds, cattails and lily pads along the coast, without touching what can be walked on.
func _test_shore_scatter() -> void:
	print("Shore scatter (#337)")
	for id in ShoreScatter.KIT_IDS:
		var model := ModelLoader.instance(MeadowScatter.KIT_DIR + id + ".glb")
		var meshes := ModelLoader.mesh_instances(model)
		check(meshes.size() == 1 and meshes[0].mesh.get_surface_count() == 1
			and absf(meshes[0].mesh.get_aabb().position.y) < 0.001, id + " loads as one surface standing on the ground")
		model.free()
	var main := await _fresh_run()
	await get_tree().physics_frame
	var world: World = main.world
	var scatter: ShoreScatter = main.shore_scatter
	var shore: Array[Vector2i] = []
	var coast: Array[Vector2i] = []  # the shore and the water cells beside it
	for y in world.gen.grid:
		for x in world.gen.grid:
			var cell := Vector2i(x, y)
			if world.gen.region_at(cell) == WorldGen.Region.SHORE:
				shore.append(cell)
				coast.append(cell)
				for side in ShoreScatter.SIDES:
					if world.gen.is_water(cell + side):
						coast.append(cell + side)
	var items := scatter.items()
	var clumped := {}  # shore cell -> true
	var floating := 0
	var misplaced := 0
	var blocked := 0
	for item: Dictionary in items:
		var origin: Vector3 = item.xform.origin
		var ground := world.terrain_view.height_at_px(Space.to_2d(origin))
		var on_water: bool = item.id == ShoreScatter.PADS
		floating += 1 if origin.y > ground + (ShoreScatter.PAD_LIFT_M if on_water else 0.0) + 0.001 else 0
		misplaced += 1 if world.gen.is_water(item.cell) != on_water else 0
		if not on_water:
			clumped[item.cell] = true
			blocked += 1 if _is_solid(world, item.cell) or not world.gen.is_walkable(item.cell) else 0
	check(not shore.is_empty() and clumped.size() >= shore.size() * 0.6,
		"reeds or cattails stand on %d of %d shore cells (%.0f%%, at least 60%%)" % [clumped.size(), shore.size(), 100.0 * clumped.size() / shore.size()])
	check(floating == 0 and misplaced == 0, "none of %d plants floats (%d) and only lily pads are on water (%d misplaced)" % [items.size(), floating, misplaced])
	var with_plants := coast.map(func(c: Vector2i) -> bool: return _is_solid(world, c))
	scatter.free()
	await get_tree().physics_frame
	var without_plants := coast.map(func(c: Vector2i) -> bool: return _is_solid(world, c))
	scatter = ShoreScatter.new()
	main.add_child(scatter)
	scatter.setup(world, world.terrain_view)
	main.shore_scatter = scatter
	await get_tree().physics_frame
	var replanted := coast.map(func(c: Vector2i) -> bool: return _is_solid(world, c))
	check(blocked == 0 and with_plants == without_plants and replanted == without_plants and true in replanted and false in replanted
		and scatter.find_children("*", "CollisionObject3D", true, false).is_empty(),
		"walkable collision on %d coast cells is the same with and without the scatter, and no clump blocks its cell (%d)" % [coast.size(), blocked])
	check(hash(scatter.items()) == hash(items), "a fresh scatter of the same seed places the same plants")
	var spot := Vector2i(-1, -1)
	for c: Vector2i in clumped:
		if world.placement_error("crate", c) == "":
			spot = c
			break
	var crate := world.place_building("crate", spot)
	var near := scatter.items().filter(func(item: Dictionary) -> bool:
		return maxi(absi(item.cell.x - spot.x), absi(item.cell.y - spot.y)) <= ShoreScatter.BUILDING_GAP).size()
	world.remove_building(spot)
	check(crate != null and near == 0 and hash(scatter.items()) == hash(items),
		"a building on the shore clears the plants beside it (%d left) and removing it brings them back" % near)
	main.queue_free()
	await get_tree().process_frame


## #955: no plant grows on or beside a vent, and a map without vents keeps every plant.
func _test_plants_off_vents() -> void:
	print("Plants keep off vents (#955)")
	var main := await _fresh_run()
	var world: World = main.world
	var shore: ShoreScatter = main.shore_scatter
	var meadow: MeadowScatter = main.meadow
	world.vents.from_save(null)  # what loading a save from before vents does
	var bare_shore := shore.items()
	var bare_meadow := meadow.planted_cells()
	var bare_highland := meadow.highland_items()
	# one vent on each kind of ground, on a cell that holds a plant without it
	var shore_vent := _vent_spot(world, bare_shore.map(func(item: Dictionary) -> Vector2i: return item.cell))
	var meadow_vent := _vent_spot(world, bare_meadow.keys())
	var highland_vent := _vent_spot(world, bare_highland.map(func(item: Dictionary) -> Vector2i: return item.cell))
	check(shore_vent.x >= 0 and meadow_vent.x >= 0 and highland_vent.x >= 0, "found planted ground for a vent on the shore, the meadow and the highlands")
	var beside: Array[Vector2i] = []  # the vent cells and the ring around them
	for spot: Vector2i in [shore_vent, meadow_vent, highland_vent]:
		for y in range(-MeadowScatter.BUILDING_GAP, Vents.SIZE_CELLS + MeadowScatter.BUILDING_GAP):
			for x in range(-MeadowScatter.BUILDING_GAP, Vents.SIZE_CELLS + MeadowScatter.BUILDING_GAP):
				beside.append(spot + Vector2i(x, y))
	var bare_edge_open := beside.filter(meadow.edge_cell_open).size()
	var bare_palm_open := beside.filter(meadow.palm_cell_open).size()
	world.vents.spots = {shore_vent: true, meadow_vent: true, highland_vent: true}
	world.vents.from_save({})
	var off_shore := func(item: Dictionary) -> bool: return not world.vents.near([item.cell] as Array[Vector2i], ShoreScatter.BUILDING_GAP)
	var off_highland := func(item: Dictionary) -> bool: return not world.vents.near([item.cell] as Array[Vector2i], MeadowScatter.BUILDING_GAP)
	var off_meadow := func(cell: Vector2i) -> bool: return not world.vents.near([cell] as Array[Vector2i], MeadowScatter.BLOCK_MARGIN)
	check(shore.items().all(off_shore) and hash(shore.items()) == hash(bare_shore.filter(off_shore)) and shore.items().size() < bare_shore.size(),
		"shore plants keep off a vent (%d -> %d) and the others stay put" % [bare_shore.size(), shore.items().size()])
	var kept := meadow.planted_cells()
	check(kept.keys().all(off_meadow) and kept.size() == bare_meadow.keys().filter(off_meadow).size() and kept.size() < bare_meadow.size()
		and kept.keys().all(func(cell: Vector2i) -> bool: return bare_meadow.has(cell)),
		"meadow plants keep off a vent (%d -> %d cells) and the others stay put" % [bare_meadow.size(), kept.size()])
	var highland := meadow.highland_items()
	check(hash(highland) == hash(bare_highland.filter(off_highland)) and highland.size() < bare_highland.size(),
		"highland plants keep off a vent (%d -> %d) and the others stay put" % [bare_highland.size(), highland.size()])
	var edge := meadow.edge_items("stone") + meadow.edge_items("blossom")
	check(edge.all(off_highland) and bare_edge_open > 0 and bare_palm_open > 0
		and not beside.any(meadow.edge_cell_open) and not beside.any(meadow.palm_cell_open),
		"edge cover and palms keep off a vent (%d and %d cells were open to them)" % [bare_edge_open, bare_palm_open])
	var threaded := hash([meadow._data, meadow._edge_data])
	meadow.rebuild_all()
	check(hash([meadow._data, meadow._edge_data]) == threaded, "a full rebuild keeps the same plants off the vents")
	world.vents.from_save(null)
	check(hash(shore.items()) == hash(bare_shore) and meadow.planted_cells().size() == bare_meadow.size()
		and hash(meadow.highland_items()) == hash(bare_highland), "loading a save from before vents brings every plant back")
	main.queue_free()
	await get_tree().process_frame


## The first of the planted `cells` where a vent fits on open ground, or (-1, -1).
func _vent_spot(world: World, cells: Array) -> Vector2i:
	for cell: Vector2i in cells:
		if Vents.cells_of(cell).all(func(c: Vector2i) -> bool: return world.gen.is_walkable(c) and world.building_at(c) == null):
			return cell
	return Vector2i(-1, -1)


## True if a physics body covers the middle of `cell`.
func _is_solid(world: World, cell: Vector2i) -> bool:
	var query := PhysicsPointQueryParameters2D.new()
	query.position = world.center_of(cell)
	return not world.terrain.get_world_2d().direct_space_state.intersect_point(query, 1).is_empty()
