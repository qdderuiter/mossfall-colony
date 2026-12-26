extends "res://tests/test_base.gd"
## Tests boot the same few worlds hundreds of times and reuse what was made for an earlier boot (#966).

const SEED := 9661  # no other area uses it, so the first boot here is really the first
const SMALL := 128
const PLACED: Array[String] = ["forage", "finds", "poi", "vents", "fauna luminant_hart"]
const MEADOW: Array[String] = ["meadow plants", "meadow edge"]
const PROPS: Array[String] = ["props", "prop meshes"]


## Notes the boot step lines printed since the last `clear`, and when a boot printed its world seed.
class PrintLog extends Logger:
	var steps: Array[String] = []
	var seeded_usec := 0
	var _lock := Mutex.new()  # the engine may log from any thread

	func _log_message(message: String, _error: bool) -> void:
		_lock.lock()
		if message.begins_with("World seed:"):
			seeded_usec = Time.get_ticks_usec()
		for line in message.split("\n"):
			if line.begins_with(BootClock.LINE):
				steps.append(line.trim_prefix(BootClock.LINE))
		_lock.unlock()


func run() -> bool:
	print("World reuse")
	_test_copy_is_complete()
	_test_same_map()
	_test_other_inputs()
	_test_take_cells_framing_palms()
	_test_least_recent_dropped()
	_test_off()
	await _test_boots()
	await _test_mined_boot()
	await _test_prop_inputs()
	await _test_boot_steps()
	await _test_build_only()
	return true


func _made(seed_value := SEED, map_size := SMALL, richness := 1.0, version := WorldGen.VERSION) -> WorldGen:
	return WorldGen.made(seed_value, map_size, richness, version)


## Every script field of `object` with its value; a field added later is in it too.
func _fields(object: Object) -> Dictionary:
	var out := {}
	for property: Dictionary in object.get_property_list():
		var field: String = property.name
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and not field.begins_with("_"):
			var value: Variant = object.get(field)
			out[field] = _fields(value) if value is Object else value
	return out


func _test_copy_is_complete() -> void:
	for version: int in [WorldGen.FIRST_VERSION, WorldGen.VERSION]:
		var fresh := WorldGen.new().generate(SEED, SMALL, 2.0, version)
		fresh.flat_purity = true  # not its default, so a copy that forgets it differs
		var fields := _fields(fresh)
		check(fields.size() >= 14 and fields == _fields(fresh.copy()), "a copy of a version %d world has every field of it" % version)
	var world := WorldGen.new().generate(SEED, SMALL)
	var copy := world.copy()
	check(copy.big_water.part_at(copy.big_water.island) == BigWater.Part.ISLAND
		and copy.big_water.is_mainland(copy.spawn_cell), "the copy's water answers for its cells")


func _test_same_map() -> void:
	var first := _made()
	var runs := WorldReuse.runs("map")
	var again := _made()
	check(WorldReuse.runs("map") == runs and again != first, "the same seed, map size, richness and version does not generate again")
	var fresh := WorldGen.new().generate(SEED, SMALL)
	var fresh_hash := NetSession.map_hash(fresh)
	check(NetSession.map_hash(again) == fresh_hash, "the reused world has the map hash of a freshly generated one")

	again.regions.fill(WorldGen.Region.OCEAN)
	again.zone_id.fill(-1)
	again.zones[0]["name"] = "changed"
	again.zones.clear()
	again.deposits.values()[0]["hits"] = -1
	again.deposits.erase(again.deposits.keys()[1])
	again.purity.clear()
	again.rare_veins.clear()
	again.flat_purity = true
	again.big_water.parts.fill(BigWater.Part.NONE)
	again.big_water.mainland.fill(0)
	again.big_water.river.clear()
	check(_fields(_made()) == _fields(fresh), "changing a world a test received does not change the next one")


func _test_other_inputs() -> void:
	var others := {
		"seed": _made.bind(SEED + 1),
		"map size": _made.bind(SEED, 192),
		"richness": _made.bind(SEED, SMALL, 2.0),
		"version": _made.bind(SEED, SMALL, 1.0, WorldGen.FIRST_VERSION),
	}
	for input: String in others:
		_made()
		var runs := WorldReuse.runs("map")
		var other: WorldGen = others[input].call()
		check(WorldReuse.runs("map") == runs + 1 and _fields(other) != _fields(_made()), "another %s generates a new world" % input)


func _test_take_cells_framing_palms() -> void:
	var gen := _made()
	var make := func() -> Dictionary: return {"count": gen.framing_palms.size()}
	var first: Dictionary = WorldReuse.take_cells("test framing palms", gen, {}, make)
	var runs := WorldReuse.runs("test framing palms")
	gen.framing_palms[Vector2i(1, 1)] = "palm_tall"
	var second: Dictionary = WorldReuse.take_cells("test framing palms", gen, {}, make)
	check(WorldReuse.runs("test framing palms") == runs + 1 and second.count == first.count + 1,
		"changing framing_palms invalidates WorldReuse.take_cells (%d -> %d)" % [first.count, second.count])


func _test_least_recent_dropped() -> void:
	var made: Array[int] = []
	var ask := func(key: int) -> int:
		return WorldReuse.take("test", [key], func() -> int:
			made.append(key)
			return key)
	for key in WorldReuse.KEEP:
		ask.call(key)
	ask.call(0)
	ask.call(WorldReuse.KEEP)  # one too many: 1 is now the least recently used
	made.clear()
	ask.call(0)
	ask.call(1)
	check(made == [1], "the store stays small by dropping what was used longest ago %s" % [made])


func _test_off() -> void:
	_made()
	var runs := WorldReuse.runs("map")
	WorldReuse.on = false
	var made := [0]
	for i in 2:
		WorldReuse.take("test off", [], func() -> void: made[0] += 1)
	var off := _made()
	WorldReuse.on = true
	check(made[0] == 2 and WorldReuse.runs("map") == runs and _fields(off) == _fields(_made()), "with reuse off, as in the game, every world is made anew")


func _boot() -> Node:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.world_seed = SEED
	add_child(main)
	await get_tree().process_frame
	return main


func _runs() -> Array:
	return (["map", "ground"] + PLACED).map(WorldReuse.runs)


## What the boot placed on the map, per kind.
func _placed(world: World) -> Array:
	return [world.forage.plants, world.finds.spots, world.poi.spots, world.vents.spots,
		world.fauna.animals.map(func(a: Fauna.Animal) -> Vector2i: return a.home)]


func _meadow_runs() -> Array:
	return MEADOW.map(WorldReuse.runs)


## Every plant and stone of the boot's meadow, as placed and as drawn.
func _cover(main: Node) -> Array:
	var meadow: MeadowScatter = main.meadow
	return [meadow._data, meadow._planted, meadow._highland_data, meadow._highland_items, meadow._palm_data,
		meadow._palm_items, meadow._edge_data, meadow._edge_items]


## Every deposit model, grass clump and tree sprite of a view, as placed and as batched.
func _props(props: PropView) -> Array:
	var sprites := {}
	for cell: Vector2i in props._props:
		var sprite: Sprite3D = props._props[cell]
		sprites[cell] = [sprite.position, sprite.region_rect, sprite.offset, sprite.pixel_size]
	var batches := {}
	for mmi in props.find_children("*", "MultiMeshInstance3D", false, false):
		batches[mmi.name] = (mmi as MultiMeshInstance3D).multimesh.instance_count
	return [props._models.duplicate(true), props._clumps.duplicate(true), props._batch_cells.duplicate(true), sprites, batches]


func _test_boots() -> void:
	var first := await _boot()
	var runs := _runs()
	var meadow_runs := _meadow_runs()
	var prop_runs := PROPS.map(WorldReuse.runs)
	var world: World = first.world
	var struck: Vector2i = first.gen.deposits.keys()[0]
	while not world.deposit_at(struck).is_empty():
		world.hit_deposit(struck)
	first.views.set_view(1.0, Vector3.RIGHT)  # moves its models to their far tier
	first.meadow.finish_pending()
	world.forage.plants.clear()
	world.finds.spots.clear()
	world.poi.spots.clear()
	first.free()

	var second := await _boot()
	check(_runs() == runs, "a second boot of the same world makes no map, ground or placement again %s" % [_runs()])
	check(_meadow_runs() == meadow_runs and meadow_runs.min() > 0,
		"a second boot of the same world does not scatter its meadow again %s" % [_meadow_runs()])
	check(PROPS.map(WorldReuse.runs) == prop_runs and prop_runs.min() > 0,
		"a second boot of the same world does not place its deposit models and clumps or read their files again %s" % [prop_runs])
	var got := [NetSession.map_hash(second.gen), _placed(second.world).duplicate(true)]
	var heights: PackedByteArray = second.world.terrain_view._height_img.get_data()
	var cover := _cover(second)
	var props := _props(second.views.props)
	await _test_meadow_inputs(second)  # frees it

	runs = _runs()
	meadow_runs = _meadow_runs()
	prop_runs = PROPS.map(WorldReuse.runs)
	WorldReuse.on = false
	var plain := await _boot()
	WorldReuse.on = true
	check(got == [NetSession.map_hash(plain.gen), _placed(plain.world)]
		and plain.world.terrain_view._height_img.get_data() == heights,
		"it gets the world of a boot without reuse, whatever the first boot did to its own")
	var plain_cover := _cover(plain)
	check(cover == plain_cover and not cover.any(func(part: Dictionary) -> bool: return part.is_empty()),
		"and the meadow of a boot without reuse (%d planted chunks)" % cover[0].size())
	var chunk: Vector2i = cover[0].keys()[0]
	check(_runs() == runs and _meadow_runs() == meadow_runs and not is_same(plain_cover[0][chunk], cover[0][chunk]),
		"with reuse off, as in the game, a boot scatters its meadow anew")
	check(props == _props(plain.views.props) and not props.any(func(part: Dictionary) -> bool: return part.is_empty()),
		"a second boot has the props of a boot without reuse, whatever the first boot did to its own (%d models)" % props[0].size())
	check(PROPS.map(WorldReuse.runs) == prop_runs, "with reuse off, as in the game, a boot places its props anew and keeps none")
	plain.free()


## Boots the world of `main` with one thing more on a planted cell, which the stored scatter has a plant on.
func _test_meadow_inputs(main: Node) -> void:
	var world: World = main.world
	var planted: Array = main.meadow.planted_cells().keys()
	var lot: Vector2i = planted.filter(func(c: Vector2i) -> bool: return world.placement_error("crate", c) == "")[0]
	var lane: Vector2i = planted.filter(func(c: Vector2i) -> bool: return world.roads.placement_error(c) == "")[0]

	var runs := _meadow_runs()
	var paved := MeadowScatter.new()
	paved.set_paved([lane])  # by hand: MilestoneDecor lays its paths after the meadow of a boot is done
	add_child(paved)
	paved.setup(world, world.terrain_view, main.views.yard)
	check(_one_more(runs) and not _is_planted(paved, lane), "a meadow with one stone path does not get the stored scatter")
	paved.free()

	world.place_building("crate", lot)
	var with_building: Dictionary = main.save_data()
	world.remove_building(lot)
	world.roads.lay(lane)
	var with_road: Dictionary = main.save_data()
	main.free()

	runs = _meadow_runs()
	var built := await _load(with_building)
	check(_one_more(runs) and built.world.building_at(lot) != null and not _is_planted(built.meadow, lot),
		"a boot with one building more does not get the stored scatter")
	built.free()

	runs = _meadow_runs()
	var laid := await _load(with_road)
	check(_one_more(runs) and laid.world.roads.cells.keys() == [lane] and not _is_planted(laid.meadow, lane),
		"a boot with one road does not get the stored scatter")
	laid.free()


## Boots a save of a world with one deposit mined out.
func _test_mined_boot() -> void:
	var main := await _fresh_run(["views"])
	var world: World = main.world
	var mined: Vector2i = main.views.props._models.keys()[0]
	while not world.deposit_at(mined).is_empty():
		world.hit_deposit(mined)
	var save: Dictionary = main.save_data()
	main.free()
	var runs := WorldReuse.runs("props")
	GameSession.pending_load = JSON.parse_string(JSON.stringify(save))
	var loaded := await _fresh_run(["views"])
	check(WorldReuse.runs("props") == runs + 1 and not loaded.views.props.has_prop(mined),
		"a boot with one deposit mined out does not get the stored props")
	loaded.free()


## Sets up prop views of one world with one input changed at a time. The world keeps few deposits, so that is quick.
func _test_prop_inputs() -> void:
	const PER_TYPE := 12
	var main := await _fresh_run(["world"])
	var world: World = main.world
	var gen := world.gen
	var kept := {}
	var counts := {}
	for cell: Vector2i in gen.deposits:
		var type: String = gen.deposits[cell].type
		var in_plains := gen.region_at(cell) == PropView.CLUMP_REGION
		if counts.get(type, 0) < PER_TYPE and (type != PropView.CLUMP_TYPE or in_plains):
			counts[type] = counts.get(type, 0) + 1
			kept[cell] = gen.deposits[cell]
	gen.deposits = kept
	var rock: Vector2i = kept.keys().filter(func(c: Vector2i) -> bool: return kept[c].type == PropView.CLUMP_TYPE)[0]
	var ground: Image = world.terrain_view._height_img

	var before := WorldReuse.runs("props")
	var plain := _props_of(world)
	var changed := _prop_view(world)
	changed.set_view(1.0, Vector3.RIGHT)
	changed._models[rock].path = ""
	changed._clumps.clear()
	changed._batch_cells.clear()
	var paint := changed._prop_meshes[Items.model_path("rock", 0)].surface_get_material(0) as StandardMaterial3D
	var colour := paint.albedo_color
	paint.albedo_color = Color.MAGENTA
	changed.free()
	check(_props_of(world) == plain and WorldReuse.runs("props") == before + 1, "changing the props a test received does not change the next ones")
	var next := _prop_view(world)
	paint = next._prop_meshes[Items.model_path("rock", 0)].surface_get_material(0)
	check(paint.albedo_color == colour and colour != Color.MAGENTA, "nor does painting one of their models")
	next.free()

	var region_at := rock.y * gen.grid + rock.x
	var region := gen.regions[region_at]
	var size: int = kept[rock].size
	var raised: Image = ground.duplicate()
	raised.fill(Color(5.0, 0.0, 0.0))
	# input -> [change it, change it back]
	var others := {
		"seed": [func() -> void: gen.seed_value += 1, func() -> void: gen.seed_value -= 1],
		"grid": [func() -> void: gen.grid -= 1, func() -> void: gen.grid += 1],
		"region": [func() -> void: gen.regions[region_at] = WorldGen.Region.OCEAN, func() -> void: gen.regions[region_at] = region],
		"deposit": [func() -> void: kept[rock].size = (size + 1) % 3, func() -> void: kept[rock].size = size],
		"height": [func() -> void: world.terrain_view._height_img = raised, func() -> void: world.terrain_view._height_img = ground],
		"covered deposit": [func() -> void: world._occupied[rock] = world.find_building("crash_pod"),
			func() -> void: world._occupied.erase(rock)],
	}
	for input: String in others:
		_props_of(world)
		var runs := WorldReuse.runs("props")
		others[input][0].call()
		var other := _props_of(world)
		others[input][1].call()
		check(WorldReuse.runs("props") == runs + 1 and other != plain, "props with another %s are placed again" % input)
	for view: Array in [[1.0, Vector3.FORWARD], [1.0, Vector3.RIGHT]]:
		_props_of(world)
		var runs := WorldReuse.runs("props")
		check(_props_of(world, view[0], view[1]) != plain and WorldReuse.runs("props") == runs + 1,
			"props for a view of %s px per metre along %s are placed again" % view)
	main.free()


func _prop_view(world: World, px_per_m := 0.0, forward := Vector3.FORWARD) -> PropView:
	var props := PropView.new()
	props.set_view(px_per_m, forward)
	add_child(props)
	props.setup(world, world.terrain_view)
	return props


func _props_of(world: World, px_per_m := 0.0, forward := Vector3.FORWARD) -> Array:
	var props := _prop_view(world, px_per_m, forward)
	var out := _props(props)
	props.free()
	return out


func _load(save: Dictionary) -> Node:
	GameSession.pending_load = JSON.parse_string(JSON.stringify(save))  # as read from a file
	return await _boot()


## Did both parts of the meadow scatter run once since `before`?
func _one_more(before: Array) -> bool:
	return _meadow_runs() == before.map(func(runs: int) -> int: return runs + 1)


## Whether the scatter put a plant on `cell`, without doing the rebuilds that wait.
func _is_planted(meadow: MeadowScatter, cell: Vector2i) -> bool:
	return meadow._planted[meadow._chunk_of(cell)].has(cell)


func _test_boot_steps() -> void:
	const STEPS_IN_BUILD := ["world parts", "deposit tiles"]
	const STEPS_IN_READY := ["map", "terrain", "views", "meadow", "photo mode"]
	var was_on := BootClock.on
	var printed := PrintLog.new()
	OS.add_logger(printed)

	BootClock.on = false
	var reads := BootClock.clock_reads
	var plain := await _fresh_run()  # also makes the next boot of seed 42 a repeat
	check(BootClock.clock_reads == reads and printed.steps.is_empty(),
		"with the switch off a boot prints no step and reads the clock %d times" % (BootClock.clock_reads - reads))
	plain.free()

	BootClock.on = true
	var began := Time.get_ticks_usec()
	var timed := await _fresh_run()
	var whole := (printed.seeded_usec - began) / 1e6
	OS.remove_logger(printed)
	BootClock.on = was_on
	timed.free()

	var names: Array[String] = []
	var seconds := 0.0
	for line in printed.steps:
		names.append(line.get_slice(" s  ", 1))
		seconds += line.to_float()
	check((STEPS_IN_BUILD + STEPS_IN_READY).all(func(what: String) -> bool: return names.count(what) == 1),
		"with it on a repeat boot of seed 42 prints one line per step of the main scene and the world %s" % [names])
	check(seconds >= 0.9 * whole and seconds < whole + 0.01, "the steps add up to %.3f s of the %.3f s until the world seed line" % [seconds, whole])


## A boot builds the steps it is asked for (#1057).
func _test_build_only() -> void:
	const ORDER: Array[String] = ["WorldLight", "AutoQuality", "StopgapViews", "RoadView", "TruckView",
		"TradeShipView", "CableView", "MeadowScatter", "ShoreScatter", "FootprintView", "ForageView", "FindsView", "PoiView", "SurveyCaseView",
		"VentView", "SkyDropsView", "ForestryView", "FaunaView", "MilestoneDecor", "Juice", "VeinSparkle", "Player", "Stats",
		"GoalTracker", "NightSleep", "CameraRig", "StatusLamps", "SettlerBubbles", "WeatherFx", "BeaconFade", "Ambience",
		"Music", "PauseMenu", "Coop", "SleepFade", "DawnCard", "CreativePanel", "TuningPanel", "PhotoMode"]
	var small := await _fresh_run(["world", "players"])
	var world: World = small.world
	var crate := world.place_building("crate", _free_cell_near(world, world.gen.spawn_cell, []))
	var left_out: Array = [small.views, small.meadow, small.shore_scatter, small.camera, small.pause_menu]
	check(world.find_building("crash_pod") != null and small.get_node_or_null("Logic/Objects/Player1") is Player and crate != null
		and left_out.all(func(part: Node) -> bool: return part == null),
		"a boot that names the world and the players has the pod, player 1 and room for a crate, and no views, cover, camera or pause menu")
	small.free()

	var filmed := await _fresh_run(["camera"])
	check(filmed.camera != null and filmed.camera.player == filmed.get_node_or_null("Logic/Objects/Player1") and filmed.camera.player != null,
		"a boot that names only the camera also has the player it follows")
	filmed.free()

	var built: Array[String] = []
	var note := func(node: Node) -> void:
		var script: Script = node.get_script()
		if script != null and script.get_global_name() != "" and not node is Building:  # not the nodes of the scene file
			built.append(script.get_global_name())
	var whole: Node = load("res://scenes/main.tscn").instantiate()
	whole.world_seed = 42
	whole.child_entered_tree.connect(note)
	whole.get_node("Logic/Objects").child_entered_tree.connect(note)
	add_child(whole)
	await get_tree().process_frame
	GameClock.set_speed_index(0)
	check(built == ORDER, "a boot with no names builds every step, in this order: %s" % [built])
	whole.free()
