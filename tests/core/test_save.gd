extends "res://tests/test_base.gd"
## Snapshots, save files and changed deposits.


const PART_KEYS: Array[String] = ["forage", "finds", "poi", "forestry", "roads", "vents", "trucks", "fauna", "daily",
	"letters", "trade", "charter"]
const SETUP_BEFORE_MAP: Array[String] = ["roads", "trucks", "colony", "trade", "daily", "letters", "sky_drops", "charter"]
const SETUP_ON_WORKER: Array[String] = ["forage", "finds", "poi", "vents", "survey_map", "forestry", "fauna"]
const TICK_EVERYWHERE: Array[String] = ["sky_drops"]
const TICK_ON_HOST: Array[String] = ["trucks", "trade", "colony", "forage", "forestry", "fauna", "daily", "letters"]
const FRAME := 0.016
const STUB_PARTS := "res://tests/fixtures/world_parts"
const EARLY_PART := preload("res://tests/fixtures/world_parts/early_part.gd")
const LATE_PART := preload("res://tests/fixtures/world_parts/late_part.gd")


func run() -> bool:
	await _test_save()
	await _test_save_files()
	await _test_failed_load_keeps_the_save()
	await _test_save_deposits()
	await _test_world_parts()
	await _test_stub_world_parts()
	await _test_part_setup()
	await _test_part_tick()
	await _test_fog()
	return true


## One of every building id, with some state in each: snapshot, JSON text, clear, restore, same again.
func _test_save() -> void:
	print("Save-ready state")
	var main := await _fresh_run(["world", "players", "goals"])
	var world: World = main.world
	for item: String in Items.ITEMS:
		world.note_item(item)
	var spawn := world.gen.spawn_cell
	var iron := Vector2i(-1, -1)
	var best := 1e9
	for c in world.gen.deposits:
		if world.gen.deposits[c].type == "iron" and c.distance_to(spawn) < best:
			best = c.distance_to(spawn)
			iron = c
	var vein_centre := spawn
	for z in world.gen.zones:
		if z.type == "vein" and z.ore == "iron":
			vein_centre = z.centre
			break
	world.note_item(Buildings.SIGNAL_SENT)  # the trade pad waits for the spire's signal
	var placed := {}
	for id: String in Buildings.DEFS:
		if id == Roads.ID:
			continue  # a cell set, not a building (test_roads saves it)
		if Buildings.is_reward(id):
			world.colony.wishes.rewards[id] = 1  # only granted wishes earn a copy to place
		if id in ["crash_pod", DailyTasks.BOARD_ID, Letters.MAILBOX_ID, SignalSpire.ID]:  # already standing
			placed[id] = world.find_building(id)
			continue
		var near := spawn + Vector2i(-6, -4)
		if Buildings.place_rule(id) == "deposit":
			near = iron
		elif Buildings.place_rule(id) == "zone_vein":
			near = vein_centre
		elif Buildings.place_rule(id) in ["vent", "near_vent"]:
			near = world.vents.spots.keys()[0]
		var spot := _spot_near(world, id, near)
		check(spot.x >= 0, "a spot for %s to save" % id)
		if spot.x >= 0:
			placed[id] = world.place_building(id, spot)
	check(placed.size() == Buildings.DEFS.size() - 1, "every building id is on the map for the save test")
	# Give them some state.
	var smelter := placed.smelter as Machine
	smelter.set_recipe("copper_wire")
	smelter.inputs["copper_ore"] = 3
	smelter.progress = 1.5
	smelter.storage.add("copper_wire", 4)
	(placed.burner_gen as BurnerGen).deliver("coal", 5)
	(placed.burner_gen as BurnerGen)._tick(7.0)
	(placed.crate as Building).storage.add("regolith", 33)
	(placed.silo as Building).storage.add("iron_plate", 12)
	placed.silo.filters = ["iron_plate"] as Array[String]
	(placed.drill as Building).storage.add((placed.drill as Drill).item_id(), 6)
	(placed.signal_spire as SignalSpire).repaired = true
	(placed.signal_spire as SignalSpire).deliver("frame", 7)
	(placed.signal_spire as SignalSpire).charge = 12.5
	var hab := placed.habitat as Habitat
	hab.pantry = 8
	world.colony.arrivals = 0
	var settler := world.colony.spawn_settler(hab)
	var appearance := Characters.settler_model(settler.settler_name)
	settler.hungry = true
	world.power.stored = 42.0
	var before := world.snapshot()
	var text := JSON.stringify(before)
	var parsed = JSON.parse_string(text)
	check(parsed is Dictionary and parsed.buildings.size() == world.buildings.size(), "the snapshot is JSON-safe and keeps every building")
	var ok_each := true
	for b: Building in world.buildings.values():
		var d := b.to_save()
		var again = JSON.parse_string(JSON.stringify(d))
		ok_each = ok_each and again is Dictionary and again.id == b.id and Vector2i(int(again.cell[0]), int(again.cell[1])) == b.cell
		if not ok_each:
			printerr("    save round-trip broke for ", b.id)
	check(ok_each, "to_save of every building id survives JSON with id and cell")
	world.restore(parsed)
	var after := JSON.stringify(world.snapshot())
	check(after == text, "snapshot, clear, restore gives the same snapshot" + ("" if after == text else "\n    before: %s\n    after:  %s" % [text.substr(0, 400), after.substr(0, 400)]))
	check(world.buildings.size() == Buildings.DEFS.size() - 1, "the same number of buildings after restore (%d)" % world.buildings.size())
	var sm2 := world.find_building("smelter") as Machine
	check(sm2.recipe == "copper_wire" and sm2.inputs.get("copper_ore") == 3 and is_equal_approx(sm2.progress, 1.5) and sm2.storage.count("copper_wire") == 4, "the smelter keeps recipe, inputs, progress and output")
	check(world.find_building("crate").storage.count("regolith") == 33 and world.find_building("silo").storage.count("iron_plate") == 12, "crate and silo keep their stacks")
	check(world.find_building("silo").filters == (["iron_plate"] as Array[String]), "the silo keeps its filter")
	var bg := world.find_building("burner_gen") as BurnerGen
	check(bg.fuel_count() == 4 and bg._left > 0.0, "the burner keeps its fuel and the burning unit")
	check((world.find_building("signal_spire") as SignalSpire).delivered.get("frame") == 7 and is_equal_approx((world.find_building("signal_spire") as SignalSpire).charge, 12.5), "the spire keeps its parts and charge")
	check(world.seen_items.size() == Items.ITEMS.size() + 1 and is_equal_approx(world.power.stored, 42.0), "unlocks and stored power come back")
	var drill2 := world.find_building("drill") as Drill
	check(world.deposit_at(drill2.cell).is_empty() and drill2.storage.count(drill2.item_id()) == 6, "the drill is back on its deposit with its ore")
	check(world.colony.settlers.size() == 1 and world.colony.settlers[0].settler_name == settler.settler_name and world.colony.settlers[0].hungry \
		and (world.find_building("habitat") as Habitat).residents.size() == 1 and world.colony.settlers[0].at_home, "the settler comes back asleep in its habitat, still hungry")
	check(Characters.settler_model(world.colony.settlers[0].settler_name) == appearance, "settler species survives JSON round-trip")
	check(world.colony.settlers[0].suit_color.to_html(false) == Characters.SETTLER_TINTS[0].suit.to_html(false), "the settler keeps its tint (8-bit)")
	main.queue_free()
	await get_tree().process_frame


## A save with a format field reads back as written; one without it (older build) reads as layout 1.
func _test_format_field(data: Dictionary) -> void:
	var with_format := data.duplicate()
	with_format["format"] = SaveSystem.FORMAT
	_write_raw(1, with_format)
	check(SaveSystem.read(1).get("format") == SaveSystem.FORMAT, "a save with a format version loads")
	_write_raw(1, data)
	var legacy := SaveSystem.read(1)
	check(not legacy.is_empty() and legacy.format == SaveSystem.FORMAT and legacy.world.seed == 7, "a save without a format version loads as layout 1")
	SaveSystem.delete(1)


func _write_raw(slot: int, content: Dictionary) -> void:
	var file := FileAccess.open(SaveSystem.slot_path(slot), FileAccess.WRITE)
	file.store_string(JSON.stringify(content))
	file.close()


## SaveSystem: slot files, summaries, newest slot, damaged files.
func _test_save_files() -> void:
	print("Save files")
	_clear_test_saves()
	check(not SaveSystem.has_any() and SaveSystem.newest_slot() == -1, "no saves at the start")
	check(SaveSystem.summary(1).empty and SaveSystem.summary(1).text == "Empty", "an empty slot says Empty")
	var data := {"world": {"seed": 7}, "players": [], "summary": {"day": 4, "minutes": 14 * 60 + 20, "buildings": 23, "settlers": 3}}
	check(SaveSystem.write(2, data) == OK, "write a slot")
	var back := SaveSystem.read(2)
	check(back.world.seed == 7 and back.format == SaveSystem.FORMAT and back.has("saved_at") and back.has("game_version"), "a slot reads back what was written, plus format and time")
	check(back.game_version == GameVersion.text(), "a slot records the game version")
	_test_format_field(data)
	var info := SaveSystem.summary(2)
	check(not info.empty and info.text.begins_with("Day 4, 14:20 \u00b7 23 buildings \u00b7 3 settlers \u00b7 saved "), "summary line: " + info.text)
	check(not FileAccess.file_exists(SaveSystem.slot_path(2) + ".tmp"), "no .tmp file is left behind")
	SaveSystem.write(SaveSystem.AUTOSAVE, data)
	SaveSystem.write(2, data)  # overwriting a used slot works
	check(SaveSystem.has_any(), "has_any with saves")
	var file := FileAccess.open(SaveSystem.slot_path(3), FileAccess.WRITE)
	file.store_string("{ this is not json")
	file.close()
	check(SaveSystem.read(3).is_empty() and SaveSystem.summary(3).empty, "a damaged file reads as empty")
	file = FileAccess.open(SaveSystem.slot_path(1), FileAccess.WRITE)
	file.store_string("[1, 2]")
	file.close()
	check(SaveSystem.read(1).is_empty(), "JSON that is not a save reads as empty")
	var a := SaveSystem.read(SaveSystem.AUTOSAVE)
	a["saved_at"] = int(a.saved_at) + 100
	file = FileAccess.open(SaveSystem.slot_path(SaveSystem.AUTOSAVE), FileAccess.WRITE)
	file.store_string(JSON.stringify(a))
	file.close()
	check(SaveSystem.newest_slot() == SaveSystem.AUTOSAVE, "newest_slot picks the latest saved_at")
	SaveSystem.delete(SaveSystem.AUTOSAVE)
	check(SaveSystem.newest_slot() == 2, "after deleting it the next newest is found")
	_clear_test_saves()
	await get_tree().process_frame


## A save with a part of the wrong type ends the boot with a script error (#1057). The file has to survive that.
func _test_failed_load_keeps_the_save() -> void:
	var first := await _fresh_run()
	var data: Dictionary = first.save_data()
	first.free()
	data.world["goals"] = []  # GoalTracker.from_save takes a Dictionary
	_write_raw(SaveSystem.AUTOSAVE, data)
	var path := SaveSystem.slot_path(SaveSystem.AUTOSAVE)
	var before := FileAccess.get_file_as_string(path)
	GameSession.pending_load = SaveSystem.read(SaveSystem.AUTOSAVE)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	Engine.print_error_messages = false  # the intended script error would fail the run; without a loading screen the boot ends in this call
	add_child(main)
	Engine.print_error_messages = true
	GameClock.day_started.emit(2)
	var after_dawn := FileAccess.get_file_as_string(path) == before
	var saved: bool = main.autosave()
	var after_autosave := FileAccess.get_file_as_string(path) == before
	main.free()
	_clear_test_saves()
	check(after_dawn and not saved and after_autosave,
		"a save that fails to load is left as it was at dawn and by an autosave %s" % [
		{"after_dawn": after_dawn, "saved": saved, "after_autosave": after_autosave}])


## Changed deposits and ground pickups survive a snapshot into a fresh world; version 1 data still loads.
func _test_save_deposits() -> void:
	print("Save: deposits and pickups")
	var main := await _fresh_run()
	var world: World = main.world
	var cells: Array[Vector2i] = []
	for c in world.gen.deposits:
		if world.gen.deposits[c].type == "iron" and not Items.is_tree("iron"):
			cells.append(c)
			if cells.size() == 2:
				break
	var emptied := cells[0]
	var scratched := cells[1]
	while not world.deposit_at(emptied).is_empty():
		world.hit_deposit(emptied)
	var left: int = world.deposit_at(scratched).hits - 1
	world.hit_deposit(scratched)
	var pickup := preload("res://scripts/world/pickup.gd").new()
	pickup.item_id = "iron_ore"
	pickup.global_position = world.center_of(world.gen.spawn_cell + Vector2i(3, 3))
	main.objects.add_child(pickup)
	var pickup_at := pickup.global_position
	var snap := world.snapshot()
	var parsed = JSON.parse_string(JSON.stringify(snap))
	check(parsed.version == World.SAVE_VERSION and parsed.deposits.size() == 2, "snapshot lists the two changed deposits")
	main.queue_free()
	await get_tree().process_frame
	var fresh := await _fresh_run()
	var w2: World = fresh.world
	check(not w2.deposit_at(emptied).is_empty(), "a fresh world still has the deposit that was used up")
	w2.restore(parsed)
	check(w2.deposit_at(emptied).is_empty(), "restore: the used up deposit is gone")
	check(w2.deposit_at(scratched).get("hits", -1) == left, "restore: the scratched deposit keeps its hits (%d)" % left)
	var again = JSON.parse_string(JSON.stringify(w2.snapshot()))
	check(JSON.stringify(again.deposits) == JSON.stringify(parsed.deposits), "same deposit changes after restore %s %s" % [again.deposits, parsed.deposits])
	var loose := fresh.get_tree().get_nodes_in_group("pickups")
	check(loose.size() == 1 and loose[0].item_id == "iron_ore" and loose[0].global_position.distance_to(pickup_at) < 0.5, "the ground pickup is back where it was")
	w2.restore(parsed)
	await get_tree().process_frame
	check(fresh.get_tree().get_nodes_in_group("pickups").size() == 1, "restoring twice does not duplicate pickups")
	var old: Dictionary = parsed.duplicate()
	old.erase("deposits")
	old.erase("pickups")
	old["version"] = 1
	w2.restore(old)
	check(w2.deposit_at(emptied).is_empty() and w2.buildings.size() == parsed.buildings.size(), "a version 1 snapshot (no deposits) still restores")
	var unchanged: Dictionary = parsed.duplicate()
	unchanged["deposits"] = []
	w2.restore(unchanged)
	check(not w2.deposit_at(emptied).is_empty() and w2.deposit_at(scratched).hits == Items.DEPOSITS.iron.hits, "restoring a snapshot with no changes puts used deposits back")
	var legacy: Dictionary = parsed.duplicate(true)
	var kept: int = legacy.buildings.size()
	var o2_cell := _spot_near(w2, "crate", w2.gen.spawn_cell + Vector2i(-8, 6))
	legacy.buildings.append({"id": "oxygen_gen", "cell": [o2_cell.x, o2_cell.y], "rot": 0, "water": 4, "biomass": 2, "oxygen": 250.0, "pending": 0.0})
	w2.restore(legacy)
	check(w2.buildings.size() == kept and w2.building_at(o2_cell) == null, "a snapshot with an old oxygen generator loads and skips it (%d buildings)" % w2.buildings.size())
	fresh.queue_free()
	await get_tree().process_frame


## The world finds its parts by their rows, which drive the snapshot, the load and the join check (#1029, #1051).
func _test_world_parts() -> void:
	print("World parts")
	var main := await _fresh_run(["world", "players", "goals"])
	var world: World = main.world
	var in_save := func(key: String) -> bool: return key in PART_KEYS
	var with_vents: Array = world.snapshot().keys().filter(in_save)
	world.vents.enabled = false
	var without_vents: Array = world.snapshot().keys().filter(in_save)
	world.vents.enabled = true
	check(with_vents == PART_KEYS and PART_KEYS.filter(func(key: String) -> bool: return key not in without_vents) == ["vents"],
		"the %d world parts are in the snapshot in order, vents only while enabled" % PART_KEYS.size())

	var fields: Array[RefCounted] = [world.forage, world.finds, world.poi, world.forestry, world.roads, world.vents,
		world.haul, world.fauna, world.daily, world.letters, world.trade, world.charter]
	var wrong := range(PART_KEYS.size()).filter(func(i: int) -> bool:
		return fields[i] != world.part(PART_KEYS[i]) or fields[i].get_script().WORLD_PART.key != PART_KEYS[i])
	check(fields.size() == PART_KEYS.size() and wrong.is_empty(),
		"each of the %d typed fields is the instance its row saves (wrong: %s)" % [fields.size(), wrong])
	main.queue_free()
	await get_tree().process_frame


func _test_stub_world_parts() -> void:
	print("World parts of one more folder")
	var own_roots := World.part_roots
	World.part_roots = own_roots + PackedStringArray([STUB_PARTS])
	var main := await _fresh_run(["world", "players", "goals"])
	var world: World = main.world
	var early: EARLY_PART = world.part("test_early")
	var late := LATE_PART.of(world)
	early.world = world
	late.world = world
	var snap := world.snapshot()
	world.restore(snap)
	var bad: Dictionary = snap.merged({"test_late": {"n": "seven"}}, true)
	check(snap.get("test_late") == {"n": 7} and late.loaded == {"n": 7} \
		and SnapshotShape.fits({"world": snap}, SnapshotShape.SAVE) and not SnapshotShape.fits({"world": bad}, SnapshotShape.SAVE),
		"a part in one more folder is saved, loaded and checked on a join")
	var saved: int = snap.buildings.size()
	check(saved > 0 and early.buildings_at_load == 0 and late.buildings_at_load == saved,
		"loading %d buildings: a part before them sees %d, one after them %d" \
		% [saved, early.buildings_at_load, late.buildings_at_load])
	World.part_roots = own_roots
	main.queue_free()
	await get_tree().process_frame


## `build` sets the parts up by their rows (#1052). It gets the frames of a loading screen here, so that `_fill_map`
## runs on a worker thread as in a real start.
func _test_part_setup() -> void:
	print("World part set-up")
	check(World.setup_keys(World.Setup.BEFORE_MAP) == SETUP_BEFORE_MAP and World.setup_keys(World.Setup.ON_WORKER) == SETUP_ON_WORKER,
		"%d parts are set up before the map is filled and %d on the worker, in this order: %s, %s" \
		% [SETUP_BEFORE_MAP.size(), SETUP_ON_WORKER.size(), ", ".join(SETUP_BEFORE_MAP), ", ".join(SETUP_ON_WORKER)])

	var own_roots := World.part_roots
	World.part_roots = own_roots + PackedStringArray([STUB_PARTS])
	var world := World.new()
	world.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(world)
	var early: EARLY_PART = world.part("test_early")
	var late := LATE_PART.of(world)
	await world.build(WorldGen.made(42, GameRules.DEFAULT_MAP_SIZE, 1.0, WorldGen.VERSION), null, get_tree())
	check(early.world == world and early.setups_on_main == 1 and early.setups_on_worker == 0,
		"a part whose row names the first group is set up once in build, on the main thread")
	check(late.world == world and late.setups_on_worker == 1 and late.setups_on_main == 0,
		"a part whose row names the worker group is set up once, not on the main thread")
	World.part_roots = own_roots
	world.queue_free()
	await get_tree().process_frame


## `_process` ticks the parts by their rows (#1053).
func _test_part_tick() -> void:
	print("World part tick")
	check(World.tick_keys(World.Tick.EVERYWHERE) == TICK_EVERYWHERE and World.tick_keys(World.Tick.ON_HOST) == TICK_ON_HOST,
		"%d part ticks in every world and %d only on the host, in this order: %s, %s" \
		% [TICK_EVERYWHERE.size(), TICK_ON_HOST.size(), ", ".join(TICK_EVERYWHERE), ", ".join(TICK_ON_HOST)])

	var own_roots := World.part_roots
	World.part_roots = own_roots + PackedStringArray([STUB_PARTS])
	var main := await _fresh_run(["world", "players", "goals"])
	var world: World = main.world
	world.set_process(false)  # only the frames below count
	var host_only: EARLY_PART = world.part("test_early")
	var everywhere := LATE_PART.of(world)
	var frame := func() -> Array[Array]:
		host_only.ticks.clear()
		everywhere.ticks.clear()
		world._process(FRAME)
		return [host_only.ticks.duplicate(), everywhere.ticks.duplicate()]

	GameClock.set_speed_index(1)
	var at_speed_1: Array[Array] = frame.call()
	GameClock.set_speed_index(2)
	var at_speed_2: Array[Array] = frame.call()
	GameClock.set_speed_index(1)
	world.mirror_mode = true
	var on_mirror: Array[Array] = frame.call()
	world.mirror_mode = false
	check(at_speed_1[0].size() == 1 and on_mirror[0].is_empty() and at_speed_1[1].size() == 1 and on_mirror[1].size() == 1,
		"a part with a host-only tick gets one a frame on the host and none on a mirror, one that ticks everywhere gets one on both")
	check(at_speed_1[0] == [FRAME] and at_speed_2[0] == [2.0 * FRAME] and at_speed_1[1] == [FRAME] and at_speed_2[1] == [FRAME],
		"in a frame of %s s a part on game time gets %s at speed 1 and %s at speed 2, one on real time %s and %s" \
		% [FRAME, at_speed_1[0], at_speed_2[0], at_speed_1[1], at_speed_2[1]])

	var ticking := World.tick_keys(World.Tick.EVERYWHERE) + World.tick_keys(World.Tick.ON_HOST)
	var names := ticking.duplicate()
	for property in world.get_property_list():
		var value: Variant = world.get(property.name)
		if ticking.any(func(key: String) -> bool: return is_same(value, world.part(key))):
			names.append(property.name)
	var script: Script = World
	var body := script.source_code.get_slice("\nfunc _process(", 1).get_slice("\nfunc ", 0)
	var named := names.filter(func(part_name: String) -> bool:
		return RegEx.create_from_string("\\b%s\\b" % part_name).search(body) != null)
	check("_tick_parts" in body and "haul" in names and named.is_empty(),
		"_process names none of the %d parts that have a tick in their row (named: %s)" % [ticking.size(), named])
	World.part_roots = own_roots
	main.queue_free()
	await get_tree().process_frame


## Fog of war (#295): 24-cell reveal around player, buildings and settlers; compact RLE round trip (< 10 KB).
func _test_fog() -> void:
	print("Fog of war (#295)")
	var main := await _fresh_run()
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var fog := Fog.new()
	var spawn := world.gen.spawn_cell
	var hab_cell := _open_block(world, Vector2i(3, 3), 2)
	var hab := world.place_building("habitat", hab_cell) as Habitat
	var far_spot := spawn + Vector2i(80, 0)
	var settler := world.colony.spawn_settler(hab)
	settler.global_position = world.center_of(far_spot)
	p.global_position = world.center_of(spawn + Vector2i(-40, 0))

	var added := fog.reveal_world(world, [p])
	check(added > 0, "reveal_world marks cells around player, buildings and settlers (%d)" % added)
	check(fog.is_revealed(spawn + Vector2i(-40 + Fog.REVEAL_RADIUS, 0)), "player reveals at 24 cells")
	check(not fog.is_revealed(spawn + Vector2i(-40 - Fog.REVEAL_RADIUS - 2, 0)), "beyond 24 cells stays hidden")
	check(fog.is_revealed(hab_cell + Vector2i(0, Fog.REVEAL_RADIUS)), "building reveals at 24 cells")
	check(fog.is_revealed(far_spot + Vector2i(Fog.REVEAL_RADIUS, 0)), "settler reveals at 24 cells")

	# Compact RLE JSON round trip (< 10 KB even with multiple revealed disks).
	var saved_json := JSON.stringify(fog.to_save())
	var byte_len := saved_json.to_utf8_buffer().size()
	check(byte_len < Fog.MAX_SAVE_BYTES, "fog save is compact (%d bytes < %d)" % [byte_len, Fog.MAX_SAVE_BYTES])
	var loaded := Fog.new()
	loaded.from_save(JSON.parse_string(saved_json))
	var match_all := loaded.revealed_count() == fog.revealed_count()
	if match_all:
		for y in range(0, Fog.SIZE, 4):
			for x in range(0, Fog.SIZE, 4):
				if loaded.is_revealed(Vector2i(x, y)) != fog.is_revealed(Vector2i(x, y)):
					match_all = false
					break
	check(match_all, "fog round-trips identically through JSON")
	loaded.from_save({})
	check(loaded.revealed_count() == 0, "empty legacy fog save loads cleared")

	main.queue_free()
	await get_tree().process_frame
