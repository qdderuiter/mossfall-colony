extends "res://tests/test_base.gd"
## Geothermal vents, the tap and the hot spring (#242).

const SEEDS := 20
const TAP_POWER := 4.0
const VENT_MESHES := 2  # the stone and the melt
const WARM_THOUGHT := "warm_spring"
const WARM_MOOD := 2
const WARM_REACH := 3  # cells from the pool's footprint


func run() -> bool:
	await _test_geothermal()
	return true


func _test_geothermal() -> void:
	print("Geothermal vents and hot springs")
	_check_placement_over_seeds()
	var confirm_before := GameSettings.confirm_remove
	var main := await _fresh_run()
	var world: World = main.world
	world.seen_items["frame"] = true
	world.seen_items["glass"] = true
	var anchors := world.vents.spots.keys()
	var vent: Vector2i = anchors[0]
	_check_vent_view(main, vent)
	_check_tap(main, vent)
	_check_models(main, vent)
	_check_mood(main, vent)
	_check_map_and_journal(main, vent)
	await _check_save(main)
	GameSettings.confirm_remove = confirm_before


func _check_placement_over_seeds() -> void:
	var fewest := 999
	var most := 0
	var nearest := INF
	var bad := 0
	for map_size: int in GameRules.MAP_SIZES:
		for seed_value in range(1, SEEDS + 1):
			var gen := WorldGen.new().generate(seed_value, map_size)
			var placed := Vents.place(gen)
			fewest = mini(fewest, placed.size())
			most = maxi(most, placed.size())
			if placed != Vents.place(gen):
				bad += 1
			for anchor: Vector2i in placed:
				for c in Vents.cells_of(anchor):
					nearest = minf(nearest, c.distance_to(gen.spawn_cell))
					if not gen.is_walkable(c):
						bad += 1
	check(fewest >= 3 and most <= 8 and nearest >= WorldGen.SPAWN_CLEAR and nearest >= Vents.MIN_POD_CELLS and bad == 0,
		"3 to 8 vents per map and none within SPAWN_CLEAR over %d seeds and 3 map sizes (%d to %d vents, nearest cell %.1f)"
		% [SEEDS, fewest, most, nearest])


## Every vent draws the model, sharing one mesh; the tap covers its vent and removing the tap brings it back.
func _check_vent_view(main: Node, vent: Vector2i) -> void:
	var world: World = main.world
	var view: VentView = main.vent_view
	var meshes := {}
	var glowing := 0
	var steaming := 0
	for root in view.get_children():
		for mi in ModelLoader.mesh_instances(root):
			meshes[mi.mesh] = true
		glowing += root.find_children("emit_lava", "MeshInstance3D", true, false).size()
		steaming += root.find_children("*", "CPUParticles3D", true, false).size()
	var vents := world.vents.spots.size()
	check(view.get_child_count() == vents and glowing == vents and steaming == vents and meshes.size() == VENT_MESHES,
		"all %d vents draw the model with a glowing crack and steam, sharing %d meshes" % [vents, meshes.size()])
	var bare := view.shows(vent)
	var tap := world.place_building("geothermal_tap", vent)
	var covered := not view.shows(vent)
	world.remove_building(tap.cell)
	check(bare and covered and view.shows(vent), "a vent hides under a tap and shows again when the tap is removed")


## The tap goes on a vent and nowhere else, makes 4 power in any weather, and survives copy/paste and removal rules.
func _check_tap(main: Node, vent: Vector2i) -> void:
	var world: World = main.world
	var player: Player = main.get_node("Logic/Objects/Player1")
	var meadow := _open_block(world, Vector2i(2, 2), 8)
	var off_vent := world.placement_error("geothermal_tap", meadow)
	var half_off := world.placement_error("geothermal_tap", vent + Vector2i.RIGHT)
	var other := world.placement_error("crate", vent)
	var on_vent := world.placement_error("geothermal_tap", vent)
	player.placing_id = "geothermal_tap"
	player.cursor_cell = vent + Vector2i.ONE  # the far corner of the vent
	var snapped := player.ghost_anchor()
	player.placing_id = ""
	var tap := world.place_building("geothermal_tap", vent) as GeothermalTap
	world.power.update(world.buildings.values(), 0.0)
	var noon := (0.5 - GameClock.START_TIME) * GameClock.DAY_LENGTH
	var outputs: Array[float] = []
	var clock := GameClock.elapsed
	for at: float in [noon, noon + GameClock.DAY_LENGTH / 2.0]:  # noon, then midnight
		GameClock.elapsed = at
		outputs.append(tap.power_output())
	var storm_hour := Weather.start_hour("dust_storm", Weather.first_day_of(Weather.world_seed, "dust_storm")) + 6.0
	GameClock.elapsed = (storm_hour / Weather.HOURS_PER_DAY - GameClock.START_TIME) * GameClock.DAY_LENGTH
	var stormy := Weather.storm_now()
	outputs.append(tap.power_output())
	GameClock.elapsed = clock
	check(off_vent == "Place it on a vent" and half_off != "" and other == World.VENT_HINT and on_vent == ""
		and snapped == vent and stormy > 0.99 and outputs == [TAP_POWER, TAP_POWER, TAP_POWER] and tap.is_power_source()
		and world.power.net_of(tap).supply >= TAP_POWER,
		"the tap only places on a vent and outputs 4 power at noon, at midnight and in a dust storm")

	var copied := Blueprint.copy(world, Rect2i(vent, Vector2i(2, 2)))
	var piece: Dictionary = copied.pieces[0] if not copied.pieces.is_empty() else {}
	check(piece.get("id", "") == "geothermal_tap" and world.placement_error(piece.id, meadow, piece.rot) != "",
		"a copied tap is refused when pasted off a vent")
	GameSettings.confirm_remove = true
	player.request_removal(vent)
	var asked := player.removal_cell == vent and world.building_at(vent) == tap
	player.confirm_removal()
	check(asked and world.building_at(vent) == null and world.placement_error("geothermal_tap", vent) == "",
		"removing a tap asks first and frees the vent")


## The real models are driven by the game: fans turn, lamps light their lights and steam starts at `emit_steam`.
func _check_models(main: Node, vent: Vector2i) -> void:
	var world: World = main.world
	var view: BuildingView = main.views.buildings
	var tap := world.place_building("geothermal_tap", vent)
	var pool := world.place_building("hot_spring", _spot_near(world, "hot_spring", vent))
	var fans: Array[Node3D] = []
	var steams := 0
	var lamps := 0
	for b: Building in [tap, pool]:
		var model: Node3D = view._buildings[b]  # by name could find a removed one still waiting to be freed
		var steam := model.find_child("emit_steam", true, false)
		steams += steam.find_children("*", "CPUParticles3D", false, false).size()
		lamps += model.find_child("lamp_*", true, false).find_children("*", "OmniLight3D", false, false).size()
		for fan in model.find_children("anim_fan*", "Node3D", true, false):
			fans.append(fan as Node3D)
	var before := fans.map(func(f: Node3D) -> float: return f.rotation.y)
	view._turn_spinners(tap, 0.1)
	var turned := range(fans.size()).filter(func(i: int) -> bool: return fans[i].rotation.y != before[i])
	check(fans.size() == 2 and turned.size() == 2 and steams == 2 and lamps == 2 and tap.emission_scale("emit_status") == 1.0 and not pool.can_paint(),
		"the tap's two fans turn while it produces, and both models get their lamp light and steam")
	world.remove_building(tap.cell)
	world.remove_building(pool.cell)


## A settler near a hot spring gets the +2 thought; one a cell further does not; the player can sit in it.
func _check_mood(main: Node, vent: Vector2i) -> void:
	var world: World = main.world
	var spot := _spot_near(world, "hot_spring", vent)
	var far_error := world.placement_error("hot_spring", _open_block(world, Vector2i(3, 3), 8))
	var home := world.place_building("habitat", _open_block(world, Vector2i(2, 2), 4)) as Habitat
	var settler := world.colony.spawn_settler(home)
	var pool := world.place_building("hot_spring", spot)
	var edge := pool.cell + pool.size - Vector2i.ONE
	settler.global_position = world.center_of(edge + Vector2i(WARM_REACH, 0))
	var near_thoughts := Mood.thoughts(settler)
	var near_score := Mood.score(settler)
	settler.global_position = world.center_of(edge + Vector2i(WARM_REACH + 1, 0))
	var far_thoughts := Mood.thoughts(settler)
	var warm := near_thoughts.filter(func(t: Dictionary) -> bool: return t.id == WARM_THOUGHT)
	check(spot.x >= 0 and far_error == HotSpring.NO_VENT_HINT and warm.size() == 1 and warm[0].value == WARM_MOOD
		and not far_thoughts.any(func(t: Dictionary) -> bool: return t.id == WARM_THOUGHT)
		and near_score == Mood.score(settler) + WARM_MOOD,
		"a mood thought of +2 applies within 3 cells of a hot spring, which only goes near a vent")
	var player: Player = main.get_node("Logic/Objects/Player1")
	var said := pool.interact(player)
	check(player.is_sitting() and said.begins_with("Sitting by the hot spring"), "the player can sit in the hot spring")
	player.stand()
	world.remove_building(pool.cell)


func _check_map_and_journal(main: Node, vent: Vector2i) -> void:
	var world: World = main.world
	var minimap: Minimap = main.hud.minimap
	var unseen: int = minimap.marker_counts().vents
	world.vents.see([vent])
	var lines := VentJournal.lines(world)
	check(unseen == 0 and minimap.marker_counts().vents == world.vents.mapped_cells().size()
		and world.vents.mapped_cells().has(vent) and lines.size() == world.vents.mapped_cells().size()
		and lines[0].begins_with("Vent 1:"),
		"a vent walked close to gets a map pin and a line in the journal (%s)" % ", ".join(lines))


## A joined client gets no vent messages, so it marks the vents its mirrored colonists walk up to itself.
func _check_coop_client(main: Node) -> void:
	var world: World = main.world
	var unseen: Vector2i = world.vents.spots.keys()[1]
	var player: Player = main.get_node("Logic/Objects/Player1")
	var before := world.vents.mapped_cells().has(unseen)
	world.mirror_mode = true
	player.global_position = world.center_of(unseen + Vector2i.DOWN * Vents.SIZE_CELLS)
	world._process(0.0)
	world.mirror_mode = false
	check(not before and world.vents.mapped_cells().has(unseen), "a co-op client maps the vents its colonists walk up to")


func _check_save(main: Node) -> void:
	var world: World = main.world
	var vent: Vector2i = world.vents.mapped_cells()[0]
	world.place_building("geothermal_tap", vent)
	var spots := world.vents.spots.duplicate()
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	var deposits := JSON.stringify(parsed.deposits)
	main.queue_free()
	await get_tree().process_frame
	var fresh := await _fresh_run()
	var loaded: World = fresh.world
	loaded.restore(parsed)
	_check_coop_client(fresh)
	var round_trip := loaded.vents.spots == spots and loaded.vents.mapped_cells().has(vent) \
		and loaded.building_at(vent) is GeothermalTap and SnapshotShape.fits(parsed, SnapshotShape.SAVE.world)
	var old: Dictionary = parsed.duplicate(true)
	old.erase("vents")
	old["buildings"] = old.buildings.filter(func(b: Dictionary) -> bool: return b.id != "geothermal_tap")
	loaded.restore(old)
	var again: Dictionary = JSON.parse_string(JSON.stringify(loaded.snapshot()))
	check(round_trip and not loaded.vents.enabled and loaded.vents.mapped_cells().is_empty()
		and loaded.placement_error("geothermal_tap", vent) == "Place it on a vent" and not again.has("vents")
		and JSON.stringify(again.deposits) == deposits,
		"vents, seen flags and tap survive a save round trip; a save from before vents has none and moves no deposit")
	fresh.queue_free()
	await get_tree().process_frame
