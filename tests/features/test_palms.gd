extends "res://tests/test_base.gd"
## Palms framing the meadow clearings (#111): one check() per acceptance bullet.

const SEEDS: Array[int] = [42, 7]  # the reference seed and another one
const PALM_MODELS: Array[String] = ["palm_tall", "palm_leaning", "palm_pup"]
const VIEW_CELLS := 14.0  # cells from the pod that the 1.25 zoom still shows
const MIN_VIEW_PALMS := 8  # framing palms inside that distance, to read as a frame
const PALM_WOOD := 3  # wood from one felled palm


func run() -> bool:
	print("Palm framing (#111)")
	for s in SEEDS:
		var main: Node = load("res://scenes/main.tscn").instantiate()
		main.world_seed = s
		add_child(main)
		await get_tree().process_frame
		GameClock.set_speed_index(0)
		_test_palm_models(main, s)
		_test_framing(main, s)
		_test_clear_colony(main, s)
		_test_tree_rules(main, s)
		main.queue_free()
		await get_tree().process_frame
	return true


func _palm_cells(world: World) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c: Vector2i in world.gen.deposits:
		if world.gen.deposits[c].type == "tree_palm":
			out.append(c)
	return out


func _model_id(views: StopgapViews, cell: Vector2i) -> String:
	return str(views._models.get(cell, {}).get("path", "")).get_file().get_basename()


func _test_palm_models(main: Node, s: int) -> void:
	var views: StopgapViews = main.views
	var cells := _palm_cells(main.world)
	var used := {}
	var all_models := true
	var again := StopgapViews.new()
	again._palm_seed = s
	for c in cells:
		var id := _model_id(views, c)
		used[id] = true
		all_models = all_models and id in PALM_MODELS and not views._props.has(c) \
			and again._model_path_for(c, "tree_palm") == views._models[c].path
	again.free()
	check(not cells.is_empty() and all_models and used.size() == PALM_MODELS.size(),
		"seed %d: all %d tree_palm sprites are seeded palm models, using %s" % [s, cells.size(), used.keys()])


func _test_framing(main: Node, s: int) -> void:
	var world: World = main.world
	var scatter: MeadowScatter = main.meadow
	var items := scatter.palm_items()
	var in_view := 0
	var off_site := 0
	var full: Array = items.filter(func(item: Dictionary) -> bool: return item.id != "palm_pup")
	for item: Dictionary in items:
		if Vector2(item.cell - world.gen.spawn_cell).length() <= VIEW_CELLS:
			in_view += 1
	for item: Dictionary in full:
		off_site += 0 if scatter.palm_site_chance(item.cell) > 0.0 else 1
	var before := hash(items)
	scatter.rebuild_all()
	var same := hash(scatter.palm_items()) == before
	var drawn := scatter.find_children("Palms_*", "MultiMeshInstance3D", false, false).size()
	check(in_view >= MIN_VIEW_PALMS and off_site == 0 and same and drawn > 0,
		"seed %d: %d palms frame the colony view, %d clusters on clearing edges, fringes and tree groups (%d elsewhere), same after a rebuild (%s)"
		% [s, in_view, full.size(), off_site, same])


## No palm near the pod; a building clears the palms around it and removing it brings them back.
func _test_clear_colony(main: Node, s: int) -> void:
	var world: World = main.world
	var scatter: MeadowScatter = main.meadow
	var items := scatter.palm_items()
	var nearest := INF
	for item: Dictionary in items:
		nearest = minf(nearest, Vector2(item.cell - world.gen.spawn_cell).length())
	var before := hash(items)
	var spot := Vector2i(-1, -1)
	for item: Dictionary in items:
		for d: Vector2i in World.NEIGHBOURS:
			if spot.x < 0 and world.placement_error("crate", item.cell + d) == "":
				spot = item.cell + d
	var crate := world.place_building("crate", spot)
	var hiding := 0
	for item: Dictionary in scatter.palm_items():
		var gap: Vector2i = (item.cell - spot).abs()
		hiding += 1 if maxi(gap.x, gap.y) <= MeadowScatter.PALM_BUILDING_GAP else 0
	var fewer := scatter.palm_items().size() < items.size()
	world.remove_building(spot)
	var restored := hash(scatter.palm_items()) == before
	check(nearest >= MeadowScatter.PALM_CLEAR_CELLS and crate != null and fewer and hiding == 0 and restored,
		"seed %d: no palm within %.1f cells of the pod; a building clears its %d-cell surround (%d left) and removal restores it (%s)"
		% [s, nearest, MeadowScatter.PALM_BUILDING_GAP, hiding, restored])


## Palm deposits still block building and movement, give their wood, stump and regrow; regions never change.
func _test_tree_rules(main: Node, s: int) -> void:
	var world: World = main.world
	var fresh := WorldGen.new().generate(s)
	var untouched: bool = world.gen.regions == fresh.regions and world.gen.deposits.keys() == fresh.deposits.keys()
	var cell := _palm_cells(world)[0]
	var region := world.gen.region_at(cell)
	var solid := world.placement_error("drill", cell) != "" and world.tree_layer.get_cell_source_id(cell) != -1
	var id := _model_id(main.views, cell)
	var yielded := 0
	while world.gen.deposits.has(cell):
		yielded += 1 if world.hit_deposit(cell) == "wood" else 0
	var felled: bool = not main.views.has_prop(cell) and world.forestry.stumps.has(cell)
	world.forestry.plant(cell)
	world.forestry.update(Forestry.GROW_DAYS * GameClock.DAY_LENGTH)
	var regrown := _model_id(main.views, cell) == id and world.tree_layer.get_cell_source_id(cell) != -1
	check(untouched and solid and yielded == PALM_WOOD and felled and regrown and world.gen.region_at(cell) == region,
		"seed %d: deposits and regions as generated (%s), a palm blocks its cell (%s), gives %d wood, leaves a stump (%s) and regrows as %s (%s)"
		% [s, untouched, solid, yielded, felled, id, regrown])
