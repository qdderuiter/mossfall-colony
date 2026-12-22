extends Node
## The joining game of tests/features/test_net_session.gd, which starts this scene as a second process:
##   godot --headless --path . res://tests/net_client.tscn -- port=<port> out=<file> [block_ms=<ms>] [refused=1]
## Joins 127.0.0.1 and writes what it got to `out` with store_var. `refused=1` tries every mismatch instead.
## While `out` exists, a file `<out>.ask` is answered in `<out>.reply`: "movers" with what moves here
## (tests/features/test_mover_stream.gd), "built" and "meddle" with what is built and what time it is
## (tests/features/test_building_stream.gd), "world" with the map and what lies on it
## (tests/features/test_world_events.gd), "sections" with the records and toasts and "open_stats" after opening the
## statistics panel (tests/features/test_section_stream.gd).

const TEST_SAVE_DIR := "user://test_saves"
const LOOPBACK := "127.0.0.1"
const WATCHDOG_SECONDS := 150.0  # the test kills this process; this is for a test run that died itself
const WARM_UP_SECONDS := 3.0  # before a block; see PING_MS in the test
const SETTLE_SECONDS := 2.0  # a dropped connection shows within this time after a block


## What moves in a run; the test asks the host's and the client's the same way.
class Movers:
	## Everything that moves in the run of `main`, under names that are the same on a host and on its client:
	## {at: name -> position, cargo: drone name -> item, visitor: its name or "", drone_models: drones the view draws}.
	static func of(main: Node) -> Dictionary:
		var world: World = main.world
		var at := {}
		var cargo := {}
		for p: Player in main.coop.players():
			at["player %d" % p.player_index] = p.global_position
			if p.buddy != null:
				at["buddy %d" % p.player_index] = p.buddy.global_position
		for d: Drone in main.get_tree().get_nodes_in_group("drones"):
			if d.is_queued_for_deletion():
				continue
			var label := str(d.name)  # a copy without a hub is named after it
			if d.hub != null:
				label = "Drone_%d_%d_%d" % [d.hub.cell.x, d.hub.cell.y, d.hub.drones.find(d)]
			at[label] = d.global_position
			cargo[label] = d.cargo_id if d.cargo > 0 else ""
		for s: Settler in main.get_tree().get_nodes_in_group("settlers"):
			if not s.is_queued_for_deletion():
				at["settler " + s.settler_name] = s.global_position
		for i in world.fauna.animals.size():
			at["animal %d" % i] = world.fauna.position_of(world.fauna.animals[i])
		var visitor := world.colony.visitor
		return {"at": at, "cargo": cargo, "visitor": visitor.settler_name if visitor != null else "",
			"residents": world.colony.settlers.size(), "drone_models": main.views._drones.size()}


## What is built in a run and what its power networks hold; the test asks the host's and the client's the same way.
class Built:
	## Anchor cell -> to_save() without the running timers.
	static func of(world: World) -> Dictionary:
		var out := {}
		for cell: Vector2i in world.buildings:
			var record: Dictionary = (world.buildings[cell] as Building).to_save()
			for key: String in Building.CLOCKS:
				record.erase(key)
			out[cell] = record
		return out

	## First member cell -> [member cells, supply, demand, stored, capacity, ratio].
	static func nets(world: World) -> Dictionary:
		var out := {}
		for net: PowerGrid.Net in world.power.nets:
			var cells: Array = net.members.map(func(b: Building) -> Vector2i: return b.cell)
			cells.sort()
			out[cells[0]] = [cells, net.supply, net.demand, net.stored, net.capacity, net.ratio]
		return out


## The map's state in a run; the test asks the host's and the client's the same way.
class Map:
	## {snapshot: World.snapshot(), drops: Pickup.to_stream() of each, falling: the meteor in the air,
	## bags: how many of `item` each player carries}.
	static func of(main: Node, item := "regolith") -> Dictionary:
		var world: World = main.world
		var drops: Array = []
		for p: Pickup in main.get_tree().get_nodes_in_group("pickups"):
			if not p.is_queued_for_deletion():
				drops.append(p.to_stream())
		var bags: Array = main.coop.players().map(func(p: Player) -> int: return p.inventory.count(item))
		return {"snapshot": world.snapshot(), "drops": drops, "falling": world.falling_meteor(), "bags": bags}


## The records of a run; the test asks the host's and the client's the same way.
class Sections:
	## {players: index -> bag, gear, hotbar and bot, goals, daily, letters, colony: to_save() with the settlers by name,
	## activities: name -> what a settler card says, seen, fish, prospected, stats}.
	static func of(main: Node) -> Dictionary:
		var world: World = main.world
		var players := {}
		for p: Player in main.coop.players():
			var kit := p.to_save()
			for key: String in ["x", "y", "facing", "character", "name"]:
				kit.erase(key)
			for key: String in ["x", "y", "hold"]:
				(kit.buddy as Dictionary).erase(key)
			players[p.player_index] = kit
		var colony := world.colony.to_save()
		(colony.settlers as Array).sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.name < b.name)
		var activities := {}
		for s: Settler in world.colony.settlers:
			activities[s.settler_name] = s.activity_text()
		var seen := world.seen_items.keys()
		seen.sort()
		var fish := world.caught_fish.keys()
		fish.sort()
		return {"players": players, "goals": main.goals.to_save(), "daily": world.daily.to_save(),
			"letters": world.letters.to_save(), "colony": colony, "activities": activities, "seen": seen, "fish": fish,
			"prospected": world.prospected.duplicate(), "stats": main.stats.to_save()}

	## Everything that puts a toast on the screen of the run of `main`, appended to `log` as it happens.
	static func note_toasts(main: Node, log: Array) -> void:
		var world: World = main.world
		main.goals.goal_done.connect(func(g: Dictionary, _reward: Dictionary) -> void: log.append("goal " + str(g.id)))
		main.goals.medal_earned.connect(func(m: Dictionary) -> void: log.append("medal " + str(m.id)))
		world.colony.visitor_arrived.connect(func(s: Settler) -> void: log.append("arrival " + s.settler_name))
		world.colony.visitor_asked.connect(func(s: Settler) -> void: log.append("still waiting " + s.settler_name))
		world.item_picked_up.connect(func(p: Player, item: String, count: int) -> void:
			log.append("pickup %d %s %d" % [p.player_index, item, count]))


## A client that can lie about itself and freeze while it loads.
class FakeClient extends NetSession:
	var fake_info := {}
	var seed_shift := 0  # builds another map than the seed says, like a generator that differs
	var block_ms := 0

	func local_info() -> Dictionary:
		return super().merged(fake_info, true)

	func _generate(world_seed: int) -> WorldGen:
		return super(world_seed + seed_shift)

	func _load(save: Dictionary) -> void:
		if block_ms > 0:
			await get_tree().create_timer(WARM_UP_SECONDS).timeout
			OS.delay_msec(block_ms)
		await super(save)


## Survives the scene change into the joined run.
class Driver extends Node:
	var args := {}
	var session := FakeClient.new()
	var joined := false
	var ended := ""  # why the session closed
	var updates: Array = []  # this side's networks after each update of the building stream
	var times: Array = []  # [unix seconds, GameClock.elapsed] each frame
	var toasts: Array = []

	func _ready() -> void:
		get_tree().root.add_child.call_deferred(session)
		await session.ready
		session.joined.connect(func() -> void:
			joined = true
			Sections.note_toasts(get_tree().current_scene, toasts))
		session.closed.connect(func(reason: String) -> void: ended = reason)
		session.buildings.applied.connect(func() -> void: updates.append(Built.nets(get_tree().current_scene.world)))
		get_tree().process_frame.connect(func() -> void: times.append([Time.get_unix_time_from_system(), GameClock.elapsed]))
		get_tree().create_timer(WATCHDOG_SECONDS).timeout.connect(get_tree().quit.bind(1))
		if args.has("refused"):
			_write(await _try_mismatches())
		else:
			_write(await _join())
		while FileAccess.file_exists(str(args.out)):  # stays connected until the test has read it
			if FileAccess.file_exists(str(args.out) + ".ask"):
				_answer()
			await get_tree().process_frame
		session.close()
		get_tree().quit()

	func _join() -> Dictionary:
		session.block_ms = int(args.get("block_ms", 0))
		var started := Time.get_ticks_msec()
		session.join(LOOPBACK, int(args.port))
		while not joined and ended.is_empty():
			await get_tree().process_frame
		var load_ms := Time.get_ticks_msec() - started
		if not joined:
			return {"ended": ended, "load_ms": load_ms}
		var main := get_tree().current_scene
		await get_tree().create_timer(SETTLE_SECONDS).timeout
		return {"ended": ended, "load_ms": load_ms, "mirror": main.world.mirror_mode, "players": main.coop.players().size(), "snapshot": main.world.snapshot()}

	## Joins once per mismatch; returns what each attempt was told.
	func _try_mismatches() -> Dictionary:
		var reasons := {}
		for info: Dictionary in [{"version": "v0.0.0"}, {"protocol": 999}, {"save_version": 998}]:
			reasons[info.keys()[0]] = await _refusal(info, 0)
		reasons["map_hash"] = await _refusal({}, 1)
		return reasons

	func _refusal(info: Dictionary, seed_shift: int) -> String:
		session.fake_info = info
		session.seed_shift = seed_shift
		session.join(LOOPBACK, int(args.port))
		return await session.closed

	func _answer() -> void:
		var ask := FileAccess.open(str(args.out) + ".ask", FileAccess.READ)
		var question: String = ask.get_var()
		ask.close()
		DirAccess.remove_absolute(str(args.out) + ".ask")
		var main := get_tree().current_scene
		if question == "meddle":  # everything this side could do to the clock
			GameClock.set_speed_index(2)
			GameClock.set_speed_override(4.0, 2)
			GameClock.pause_for_event("Mine")
			GameClock.request_auto_pause(GameSettings.AUTO_PAUSE_ARRIVAL, "", "Mine")
		if question == "open_stats":
			main.hud.stats_panel.toggle()
		var reply: Dictionary
		match question:
			"movers":
				reply = Movers.of(main)
			"world":
				reply = Map.of(main)
			"sections", "open_stats":
				reply = Sections.of(main)
				reply["toasts"] = toasts
			_:
				reply = {"buildings": Built.of(main.world), "updates": updates, "times": times,
					"clock": [GameClock.speed_index, GameClock.speed(), GameClock.pause_reason]}
		_write(reply, str(args.out) + ".reply")

	## Under its final name only when complete, because the test reads it as soon as it exists.
	func _write(result: Dictionary, out := str(args.out)) -> void:
		var file := FileAccess.open(out + ".tmp", FileAccess.WRITE)
		file.store_var(result)
		file.close()
		DirAccess.rename_absolute(out + ".tmp", out)


func _ready() -> void:
	SaveSystem.dir = TEST_SAVE_DIR  # on top of the user folder of its own the test gives this process
	GameSettings.path = TEST_SAVE_DIR + "/settings.cfg"
	var driver := Driver.new()
	for arg: String in OS.get_cmdline_user_args():
		driver.args[arg.get_slice("=", 0)] = arg.trim_prefix(arg.get_slice("=", 0) + "=")
	get_tree().root.add_child.call_deferred(driver)
