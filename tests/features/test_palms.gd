extends "res://tests/test_base.gd"
## Palms framing the meadow clearings: trees on the map in a new world (#1180), scenery in an older one (#111).

const SEEDS: Array[int] = [42, 7]  # the reference seed and another one
const PALM_MODELS: Array[String] = ["palm_tall", "palm_leaning", "palm_pup"]
const VIEW_HALF := Vector2i(10, 8)  # half the cells the 1.25 zoom shows at 1600x900, round the pod
const MIN_VIEW_PALMS := 6  # framing palms inside that view, to read as a frame
const POI_SEEDS: Array[int] = [5, 7, 31, 42, 55]  # 31 and 55 grew palms on a point of interest
const PALM_WOOD := 3  # wood from one felled palm
const METEOR_SALTS := 5000  # event hours searched for a crystal meteor on a former framing cell
const SCENERY_VERSION := 3  # the last generator whose framing palms are scenery
## Seed -> fingerprint of that scenery (id, cell and hundredths of a cell of each palm), taken before the palms became trees.
const OLD_SCENERY := {42: "82ad414b", 7: "25a29d97"}


func run() -> bool:
	print("Palm framing (#111, #1180)")
	for s in SEEDS:
		var main := await _boot(s)
		_test_palm_models(main, s)
		await _test_framing_blocks(main, s)
		_test_framing(main, s)
		_test_tree_rules(main, s)
		_test_framing_wood(main, s)
		_test_after_framing(main, s)
		main.queue_free()
		await get_tree().process_frame
		main = await _boot_old(s)
		_test_old_scenery(main, s)
		_test_clear_colony(main, s)
		main.queue_free()
		await get_tree().process_frame
	await _test_poi_clear()
	return true


func _boot(s: int) -> Node:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.world_seed = s
	add_child(main)
	await get_tree().process_frame
	GameClock.set_speed_index(0)
	return main


## The run of a save made with generator SCENERY_VERSION, before anything was changed in it.
func _boot_old(s: int) -> Node:
	GameSession.pending_load = {"world": {"seed": s, "gen_version": SCENERY_VERSION, "version": World.SAVE_VERSION,
		"rules": GameSession.rules.duplicate(true), "elapsed": 0.0, "buildings": []}}
	return await _boot(s)


## A point of interest gets the same clearance as a building: nothing on it, beside it or in front of it.
func _test_poi_clear() -> void:
	var hiding := {}  # "seed s, generator v" -> palms in a site's clearance
	var sites := 0
	for s in POI_SEEDS:
		for old: bool in [false, true]:
			var main := await _boot_old(s) if old else await _boot(s)
			var spots: Dictionary = main.world.poi.spots
			sites += spots.size()
			var palms: Array = main.meadow.palm_items().map(func(item: Dictionary) -> Vector2i: return item.cell) if old \
				else main.world.gen.framing_palms.keys()
			for palm: Vector2i in palms:
				for site: Vector2i in spots:
					if _in_clearance(palm, site):
						var key := "seed %d, generator %d" % [s, main.world.gen.version]
						hiding[key] = int(hiding.get(key, 0)) + 1
			main.queue_free()
			await get_tree().process_frame
	check(sites > 0 and hiding.is_empty(),
		"seeds %s, new and old worlds: no framing palm on, beside or in front of any of the %d points of interest (%s)" % [POI_SEEDS, sites, hiding])


## True if a palm in `palm` would stand on or hide what is in `cell`.
func _in_clearance(palm: Vector2i, cell: Vector2i) -> bool:
	var south := palm.y - cell.y
	return absi(palm.x - cell.x) <= PalmFraming.SIDE_GAP and south >= -PalmFraming.SIDE_GAP and south <= PalmFraming.FRONT_GAP


func _palm_cells(world: World) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c: Vector2i in world.gen.deposits:
		if world.gen.deposits[c].type == "tree_palm":
			out.append(c)
	return out


func _model_id(views: StopgapViews, cell: Vector2i) -> String:
	return str(views.props._models.get(cell, {}).get("path", "")).get_file().get_basename()


func _test_palm_models(main: Node, s: int) -> void:
	var views: StopgapViews = main.views
	var cells := _palm_cells(main.world)
	var used := {}
	var all_models := true
	var framing: Dictionary = main.world.gen.framing_palms
	var again := PropView.new()
	again._palm_seed = s
	for c in cells:
		var id := _model_id(views, c)
		used[id] = true
		var seeded: String = framing[c] if framing.has(c) else again._model_path_for(c, "tree_palm").get_file().get_basename()
		all_models = all_models and id in PALM_MODELS and not views.props._props.has(c) and id == seeded
	again.free()
	check(not cells.is_empty() and all_models and used.size() == PALM_MODELS.size(),
		"seed %d: all %d tree_palm sprites are seeded palm models, using %s" % [s, cells.size(), used.keys()])


## The new world is the old generator's plus the framing palms, which stand where a frame belongs and nowhere twice.
func _test_framing(main: Node, s: int) -> void:
	var world: World = main.world
	var framing: Dictionary = world.gen.framing_palms
	var before := WorldGen.new().generate(s, world.gen.map_size, 1.0, SCENERY_VERSION)
	var rest := WorldGen.new().generate(s, world.gen.map_size, 1.0).deposits
	var sites := PalmFraming.new(before)
	var in_view := 0
	var full := 0
	var off_site := 0
	for cell: Vector2i in framing:
		rest.erase(cell)
		var from_pod := (cell - world.gen.spawn_cell).abs()
		in_view += 1 if from_pod.x <= VIEW_HALF.x and from_pod.y <= VIEW_HALF.y else 0
		if framing[cell] != PalmFraming.PUP:
			full += 1
			off_site += 0 if sites.site_chance(cell) > 0.0 else 1
	check(in_view >= MIN_VIEW_PALMS and off_site == 0 and rest == before.deposits and main.meadow.palm_items().is_empty(),
		"seed %d: %d palms frame the start, %d clusters on clearing edges, fringes and tree groups (%d elsewhere), the other deposits stay as they were (%s) and no palm is scenery"
		% [s, in_view, full, off_site, rest == before.deposits])


## Walks the player into a framing palm from every open side; the tile of each palm is as solid as that one's.
func _test_framing_blocks(main: Node, s: int) -> void:
	var world: World = main.world
	var player: Player = main.get_node("Logic/Objects/Player1")
	await get_tree().physics_frame  # the tile bodies reach the physics server a frame after the world is built
	await get_tree().physics_frame
	var walked := 0
	var passed := {}
	for cell: Vector2i in world.gen.framing_palms:
		for side: Vector2i in World.NEIGHBOURS:
			if not world.gen.is_walkable(cell + side):
				continue
			walked += 1
			if not player.test_move(Transform2D(0.0, world.center_of(cell + side)), Vector2(-side * World.TILE)):
				passed[cell] = true
	check(walked > 0 and passed.is_empty() and world.placement_error("crate", world.gen.framing_palms.keys()[0]) != "",
		"seed %d: each of the %d framing palms blocks the player from every open side (%d tried, walked through %s)"
		% [s, world.gen.framing_palms.size(), walked, passed.keys()])


func _test_framing_wood(main: Node, s: int) -> void:
	var world: World = main.world
	var wrong := {}
	for cell: Vector2i in world.gen.framing_palms:
		var wood := 0
		while world.gen.deposits.has(cell):
			wood += 1 if world.hit_deposit(cell) == "wood" else 0
		if wood != PALM_WOOD or main.views.props.has_prop(cell):
			wrong[cell] = wood
	check(wrong.is_empty(), "seed %d: chopping each of the %d framing palms gives %d wood and takes it away (not so: %s)"
		% [s, world.gen.framing_palms.size(), PALM_WOOD, wrong])


## With the framing palms chopped, what comes in their place looks like itself: a jungle tree, a crystal meteor, a palm again.
func _test_after_framing(main: Node, s: int) -> void:
	var world: World = main.world
	var props: PropView = main.views.props
	var framing: Dictionary = world.gen.framing_palms
	var cell: Vector2i = framing.keys()[0]
	world.grow_tree(cell, "tree_jungle", 1)
	var jungle := _model_id(main.views, cell)
	var jungle_drawn := props.has_prop(cell)
	world.remove_tree(cell)
	world.grow_tree(cell, "tree_palm", 1)
	var palm := _model_id(main.views, cell)
	world.remove_tree(cell)
	var hit := Vector2i(-1, -1)
	for salt in METEOR_SALTS:
		var spot := world.spawn_meteor(salt)
		if framing.has(spot) and world._falling.type == "crystal":
			hit = spot
			break
	world.land_meteor()
	var landed: String = world.deposit_at(hit).get("type", "")
	var meteor := _model_id(main.views, hit)
	check(jungle == "" and jungle_drawn and palm == framing[cell],
		"seed %d: where a framing palm stood, a jungle tree is drawn as its own sprite (palm model: '%s') and a palm as %s" % [s, jungle, palm])
	check(landed == "crystal" and meteor.begins_with("crystal"),
		"seed %d: a crystal meteor that lands where a framing palm stood is drawn as %s" % [s, meteor])


## A save from before the palms were trees has the deposits and the scenery of its own generator.
func _test_old_scenery(main: Node, s: int) -> void:
	var world: World = main.world
	var fresh := WorldGen.new().generate(s, world.gen.map_size, 1.0, SCENERY_VERSION)
	var spots: Array = main.meadow.palm_items().map(func(item: Dictionary) -> Array:
		return [item.id, item.cell, Vector2i((item.pos * 100.0).round())])
	var drawn: int = main.meadow.find_children("Palms_*", "MultiMeshInstance3D", false, false).size()
	var same_deposits := world.gen.deposits == fresh.deposits and world.gen.framing_palms.is_empty()
	check(world.gen.version == SCENERY_VERSION and same_deposits and "%08x" % hash(spots) == OLD_SCENERY[s] and drawn > 0,
		"seed %d: an older save loads with the same deposits (%s) and the same %d scenery palms (%08x)" % [s, same_deposits, spots.size(), hash(spots)])


## In an older save: no palm near the pod; a building clears the palms around it and removing it brings them back.
func _test_clear_colony(main: Node, s: int) -> void:
	var world: World = main.world
	var scatter: MeadowScatter = main.meadow
	var shot: GDScript = load("res://tests/screenshot.gd")  # the reference colony: framing must survive a built base
	shot.place_colony(world, main.get_node("Logic/Objects/Player1"))
	var items := scatter.palm_items()
	var nearest := INF
	for item: Dictionary in items:
		nearest = minf(nearest, Vector2(item.cell - world.gen.spawn_cell).length())
	var before := hash(items)
	scatter.rebuild_all()
	var same := hash(scatter.palm_items()) == before
	var spot := Vector2i(-1, -1)
	for item: Dictionary in items:
		for d: Vector2i in World.NEIGHBOURS:
			if spot.x < 0 and world.placement_error("crate", item.cell + d) == "":
				spot = item.cell + d
	var crate := world.place_building("crate", spot)
	var hiding := 0
	for item: Dictionary in scatter.palm_items():
		hiding += 1 if _in_clearance(item.cell, spot) else 0
	var fewer := scatter.palm_items().size() < items.size()
	world.remove_building(spot)
	var restored := hash(scatter.palm_items()) == before
	check(nearest >= PalmFraming.CLEAR_CELLS and same and crate != null and fewer and hiding == 0 and restored,
		"seed %d: no scenery palm within %.1f cells of the pod, same after a rebuild (%s); a building clears the palms in front of and beside it (%d left) and removal restores them (%s)"
		% [s, nearest, same, hiding, restored])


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
	var felled: bool = not main.views.props.has_prop(cell) and world.forestry.stumps.has(cell)
	world.forestry.plant(cell)
	world.forestry.update(Forestry.GROW_DAYS * GameClock.DAY_LENGTH)
	var regrown := _model_id(main.views, cell) == id and world.tree_layer.get_cell_source_id(cell) != -1
	check(untouched and solid and yielded == PALM_WOOD and felled and regrown and world.gen.region_at(cell) == region,
		"seed %d: deposits and regions as generated (%s), a palm blocks its cell (%s), gives %d wood, leaves a stump (%s) and regrows as %s (%s)"
		% [s, untouched, solid, yielded, felled, id, regrown])
