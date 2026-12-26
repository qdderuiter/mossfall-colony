extends "res://tests/test_base.gd"
## Trade pad and ship (#199, models #330 and #331): the unlock, the visit days, the offers, trading, the upgrade,
## saving and the screens.

const HOURS_PER_DAY := 24.0

var _elapsed_before := 0.0


func run() -> bool:
	_elapsed_before = GameClock.elapsed
	_test_models()
	await _test_unlock()
	await _test_visits_and_offers()
	await _test_trading()
	await _test_one_screen()
	await _test_upgrade_and_save()
	GameClock.elapsed = _elapsed_before
	return true


func _jump(day: int, hour: float) -> void:
	GameClock.jump_to_hours((day - 1) * HOURS_PER_DAY + hour)


func _test_models() -> void:
	print("Trade: models")
	var pad := ModelLoader.instance("res://assets/models/buildings/trade_pad.glb")
	check(pad.find_children("lamp_beacon_*", "Node3D", true, false).size() == 4 and _materials(pad).has("emit_beacon"),
		"the pad has four lamp_ beacons and emit_beacon")
	var ship := ModelLoader.instance("res://assets/models/vehicles/trade_ship.glb")
	var player := ModelLoader.find_animation_player(ship)
	var length := player.get_animation("anim_land").length if player != null and player.has_animation("anim_land") else 0.0
	check(ship.find_child("anim_ramp", true, false) != null and _materials(ship).has("emit_thruster")
		and length >= 4.0 and length <= 6.0, "the ship has anim_ramp, emit_thruster and a %.1f s anim_land clip" % length)
	pad.free()
	ship.free()


func _materials(model: Node3D) -> Array[String]:
	var names: Array[String] = []
	for mi in ModelLoader.mesh_instances(model):
		for i in mi.mesh.get_surface_count():
			names.append(mi.mesh.surface_get_material(i).resource_name)
	return names


## A run with a pad on open land, at noon of day 2.
func _padded_run() -> Node:
	var main := await _fresh_run()
	var world: World = main.world
	world.note_item(Buildings.SIGNAL_SENT)
	world.place_building("trade_pad", _find_block(world, world.gen.spawn_cell, 4, 4))
	_jump(2, 12.0)
	return main


func _test_unlock() -> void:
	print("Trade: unlock")
	var main := await _fresh_run()
	var world: World = main.world
	var at := _find_block(world, world.gen.spawn_cell, 4, 4)
	var locked := world.placement_error("trade_pad", at)
	var spire := world.place_building("signal_spire", _find_block(world, at + Vector2i(30, 0), 3, 3)) as SignalSpire
	spire.from_save({"signal_sent": true})
	var open := world.placement_error("trade_pad", at)
	var pad := world.place_building("trade_pad", at) as TradePad
	var second := world.placement_error("trade_pad", _find_block(world, at + Vector2i(-30, 0), 4, 4))
	check(locked == "Send the signal to unlock" and open == "" and pad != null and pad.size == Vector2i(4, 4) and second != "",
		"the pad unlocks once the Signal spire has sent its signal, and only one can stand (%s)" % second)
	await _end(main)


func _test_visits_and_offers() -> void:
	print("Trade: visits and offers")
	var main := await _padded_run()
	var world: World = main.world
	var trade := world.trade
	var seen: Array[bool] = []
	for when: Array in [[2, 12.0], [2, 19.9], [2, 20.1], [3, 12.0], [4, 7.9], [4, 8.1]]:
		_jump(when[0], when[1])
		seen.append(trade.is_visiting())
	check(seen == ([true, true, false, false, false, true] as Array[bool]),
		"the ship is down from 08:00 to 20:00 every second day %s" % [seen])
	var first := trade.offers()
	var again := trade.offers()
	var counts := {}
	for day in range(6, 40, 2):
		_jump(day, 12.0)
		counts[trade.offers().size()] = true
	var other := Trade.new()
	other.setup(world)
	check(first == again and other.offers() == trade.offers() and counts.keys().all(func(n: int) -> bool: return n == 4 or n == 5),
		"each visit has 3 or 4 offers and one from the ship only, the same for a day and seed (%s)" % [counts.keys()])
	await _end(main)


func _test_trading() -> void:
	print("Trade: accepting and declining")
	var main := await _padded_run()
	var world: World = main.world
	var player: Player = main.get_node("Logic/Objects/Player1")
	var trade := world.trade
	var offers := trade.offers()
	var index := offers.find_custom(func(o: Dictionary) -> bool: return not o.has("upgrade"))
	var offer := offers[index]
	player.inventory.clear()
	var short := trade.accept(index, player.inventory)
	var item: String = offer.give.keys()[0]
	var got: String = offer["get"].keys()[0]
	player.inventory.add(item, int(offer.give[item]) + 3)
	TradeScreen.open(player)
	player.screen.close()
	var declined := player.inventory.count(item) == int(offer.give[item]) + 3 and not trade.is_taken(offer.id)
	trade.accept(index, player.inventory)
	check(short.begins_with("Not enough") and declined and player.inventory.count(item) == 3
		and player.inventory.count(got) == int(offer["get"][got]),
		"declining costs nothing and accepting moves exactly what is listed (%s)" % Trade.amounts_text(offer.give))
	check(trade.offers() == offers and trade.accept(index, player.inventory) == "Already traded",
		"the offers stay the same all visit and each can be taken once")

	var pad := trade.pad()
	pad.interact(player)
	await get_tree().process_frame
	await get_tree().process_frame
	var dialog: TradeDialog = main.hud.trade_dialog
	var shown := dialog.visible and dialog.rows.size() == offers.size()
	player.log_open = true
	await get_tree().process_frame
	await get_tree().process_frame
	var logged: bool = main.hud.colony_log.find_children("*", "Label", true, false).any(
		func(l: Label) -> bool: return l.text == "TRADE SHIP AT THE PAD")
	check(shown and logged, "using the pad lists the offers, and the colony log shows them")
	player.log_open = false
	pad.interact(player)  # the log took the offers' place
	check(main.pause_menu._something_open(), "Esc goes to the open trade screen, not the pause menu")
	_jump(2, 21.0)
	player.screen.process(PlayerInput.new())
	check(not player.trade_open and trade.accept(index, player.inventory) == "The trade ship has left",
		"the screen closes when the ship leaves and nothing can be taken")
	await _end(main)


func _test_one_screen() -> void:
	print("Trade: the one open screen")
	var main := await _padded_run()
	GameClock.set_speed_index(1)  # players only walk while game time runs
	var world: World = main.world
	var player: Player = main.get_node("Logic/Objects/Player1")
	var trade := world.trade
	var first: Dictionary = trade.offers()[0]
	for item: String in first.give:
		player.inventory.add(item, int(first.give[item]))  # the highlighted offer can be paid, so a stray accept would show
	var bag := str(player.inventory.to_save())
	player.global_position = world.center_of(trade.pad().cell + Vector2i.LEFT)
	player.facing = Vector2.RIGHT
	var states: Array[bool] = [player.trade_open, player.screen is TradeScreen]
	await _press(player, "use")
	states.append_array([player.trade_open, player.screen is TradeScreen])
	var opened := player.trade_open and not trade.is_taken(first.id) and str(player.inventory.to_save()) == bag
	var stood := await _walked(player) == 0.0
	await _press(player, "cancel")
	states.append_array([player.trade_open, player.screen is TradeScreen])
	var closed := not player.trade_open
	var walks_again := await _walked(player) > 0.0
	check(opened and stood and closed and walks_again,
		"one cancel press closes the offers, a held direction moves nobody while they are open, and the opening press accepts nothing (%s)"
		% [[opened, stood, closed, walks_again]])
	var source: String = (load("res://scripts/player/player.gd") as GDScript).source_code
	var named: Array[String] = []
	for function: String in ["_physics_process", "_process_in_place"]:
		var from := source.find("\nfunc %s(" % function)
		var body := source.substr(from, source.find("\nfunc ", from + 1) - from)
		if from < 0 or body.containsn("trade"):
			named.append(function)
	check(states == ([false, false, true, true, false, false] as Array[bool]) and named.is_empty(),
		"trade_open is true exactly while the one field holds the trade screen %s, and no branch of the frame loop names it %s"
		% [states, named])
	await _end(main)


## One frame with `key` pressed for `player`, as the keyboard gives it.
func _press(player: Player, key: String) -> void:
	var frame := PlayerInput.new()
	frame.pressed.append(key)
	frame.held.append(key)
	player.inject_input(frame)
	await get_tree().physics_frame
	await get_tree().physics_frame


## How far a frame with left held moves `player`.
func _walked(player: Player) -> float:
	var from := player.global_position
	var frame := PlayerInput.new()
	frame.direction = Vector2.LEFT
	player.inject_input(frame)
	await get_tree().physics_frame
	await get_tree().physics_frame
	return from.distance_to(player.global_position)


func _test_upgrade_and_save() -> void:
	print("Trade: upgrade and save")
	var main := await _padded_run()
	var world: World = main.world
	var trade := world.trade
	var bag := Inventory.new(8)
	bag.add("circuit", 6)
	bag.add("power_cell", 2)
	var day := 2
	var index := -1
	while index < 0 and day < 200:
		_jump(day, 12.0)
		index = trade.offers().find_custom(func(o: Dictionary) -> bool: return o.has("upgrade"))
		day += 2
	var before := trade.drone_speed_mult()
	trade.accept(index, bag)
	var saved := world.snapshot()
	world.trade.from_save({})
	world.restore(saved)
	_jump(day, 12.0)
	var offered_again := trade.offers().any(func(o: Dictionary) -> bool: return o.has("upgrade"))
	check(before == 1.0 and is_equal_approx(world.trade.drone_speed_mult(), 1.2) and not offered_again,
		"the drone upgrade saves, speeds drones by 20% and is not offered again")
	await _end(main)


func _end(main: Node) -> void:
	main.queue_free()
	await get_tree().process_frame
