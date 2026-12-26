extends "res://tests/features/test_mover_stream.gd"
## Streamed buildings, power and clock (#592): this process hosts the typical colony on separate power networks and
## tests/net_client.gd shows it. Both sides are compared through `NET_CLIENT.Built`.

const WITHIN := 1.0  # seconds until a change on the host must show on the client
const MAX_DRIFT := 0.1  # seconds the two clocks may differ at 1x
const PLAYED := 10.0  # seconds at 1x
const FREEZE := 1.0  # seconds the host's process stands still, as on a busy PC
const AT_ONCE := 0.2  # seconds, well under BuildingStream.INTERVAL: only a message of its own is this quick
const UPGRADE_BLOCK := Vector2i(5, 5)  # open ground for a habitat that grows


## Counts what the host sends and notes its networks at each update.
class CountingStream extends BuildingStream:
	var world: World
	var updates: Array = []
	var clocks := 0
	var bytes := 0

	func _send_state(peer: int, update: Dictionary) -> void:
		updates.append(NET_CLIENT.Built.nets(world))
		bytes += var_to_bytes(update).size()
		super(peer, update)

	func _send_clock(peer: int, speed: Array) -> void:
		clocks += 1
		super(peer, speed)


func _run_tests() -> bool:
	await _test_building_stream()
	await _test_spire_shared()
	return true


## #854: a co-op client sees the Signal spire as far as the host has it, on joining and after a delivery.
func _test_spire_shared() -> void:
	print("Signal spire online (#854)")
	var main := await _fresh_run()
	var spire := main.world.find_building(SignalSpire.ID) as SignalSpire
	var joined := NetSession.of(get_tree()).host_run(main, 0, LOOPBACK) == OK and not (await _client([])).is_empty()
	var lines: Array[String] = [(await _ask("built")).get("spire_line", "")]
	spire.repaired = true
	spire.deliver("frame", 4)
	GameClock.set_speed_index(1)
	await _run_for(WITHIN)
	GameClock.set_speed_index(0)
	var theirs := await _ask("built")
	lines.append(theirs.get("spire_line", ""))
	var same: bool = theirs.get("buildings", {}).get(spire.cell) == NET_CLIENT.Built.of(main.world).get(spire.cell)
	check(joined and same and lines == ["Signal: 0/33 parts", "Signal: 4/33 parts"], "the client's HUD says %s" % [lines])
	await _end_run(main)

	main = await _fresh_run()  # an old save: the signal was sent and the spire demolished
	main.world.remove_building(main.world.find_building(SignalSpire.ID).cell)
	main.world.colony.signal_sent = true
	SignalSpire.stand_broken(main.world)
	spire = main.world.find_building(SignalSpire.ID) as SignalSpire
	joined = NetSession.of(get_tree()).host_run(main, 0, LOOPBACK) == OK and not (await _client([])).is_empty()
	theirs = await _ask("built")
	same = spire != null and theirs.get("buildings", {}).get(spire.cell) == NET_CLIENT.Built.of(main.world).get(spire.cell)
	check(joined and same and spire.signal_sent and theirs.get("spire_line") == "", "the client sees the sent spire of an old save")
	await _end_run(main)


func _test_building_stream() -> void:
	var main := await _typical_run()
	var world: World = main.world
	world.power.legacy_shared_grid = false  # several networks, some with no source
	world.power.rebuild(world.buildings.values())
	world.remove_building(world.find_building(SignalSpire.ID).cell)  # it stands in the last free way for a cable
	_wire_one_network(world)
	var crate := world.find_building("crate")
	crate.request = {"item": "glass", "count": Building.REQUEST_TARGETS[0]}
	await _play(main, WARM_UP)
	GameClock.set_speed_index(0)
	var session := NetSession.of(get_tree())
	var stream := CountingStream.new()
	stream.world = world
	session.buildings.free()
	session.buildings = stream
	session.add_child(stream)
	var joined: bool = session.host_run(main, 0, LOOPBACK) == OK and not (await _client([])).is_empty()

	var sent_updates := stream.updates.size()
	var sent_bytes := stream.bytes
	var trace := NET_CLIENT.ClockTrace.new()
	add_child(trace)
	GameClock.set_speed_index(1)
	var host_times := await _paced(trace, PLAYED)
	var rate := (stream.bytes - sent_bytes) / PLAYED
	var played := stream.updates.size() - sent_updates
	var freeze_times := await _paced(trace, WITHIN)
	OS.delay_msec(roundi(FREEZE * 1000.0))
	freeze_times.append_array(await _paced(trace, WITHIN))
	GameClock.set_speed_index(0)
	await _paced(trace, WITHIN)
	var theirs := await _ask("built")

	var updates: Array = theirs.get("updates", [])
	var newest: Dictionary = stream.updates.back()
	var supplied := newest.values().filter(func(net: Array) -> bool: return net[1] > 0.0 and net[2] > 0.0).size()
	check(played >= floori(PLAYED / BuildingStream.INTERVAL) - 1 and updates.size() >= stream.updates.size() - 1
		and updates == stream.updates.slice(0, updates.size()) and newest.size() > 1 and supplied > 0,
		"supply, demand, stored and ratio of all %d networks matched after each of %d updates (%.1f kB/s for %d buildings)"
		% [newest.size(), updates.size(), rate / 1000.0, world.buildings.size()])

	var drift := _drift(host_times, theirs.get("times", []))
	var frozen := _drift(freeze_times, theirs.get("times", []))
	check(frozen < MAX_DRIFT, "a host that freezes for %.0f s leaves the client's clock %d ms apart at most (under 100)"
		% [FREEZE, roundi(frozen * 1000.0)])
	var clocks := stream.clocks
	GameClock.set_speed_index(1)
	await _paced(trace, AT_ONCE)
	GameClock.pause_for_event("Meteor shower")
	await _paced(trace, AT_ONCE)
	var paused: Array = (await _ask("built")).get("clock", [])
	GameClock.set_speed_index(3)
	await _paced(trace, AT_ONCE)
	var fast: Array = (await _ask("built")).get("clock", [])
	GameClock.set_speed_override(Player.SIT_TIME_SCALE, 1)
	await _paced(trace, AT_ONCE)
	var seated: Array = (await _ask("meddle")).get("clock", [])
	GameClock.clear_speed_override(1)
	GameClock.set_speed_index(0)
	await _paced(trace, AT_ONCE)
	var mode: int = (BuildingStream as Script).get_rpc_config().clock.transfer_mode
	check(drift < MAX_DRIFT and paused == [0, 0.0, "Meteor shower"] and fast == [3, 3.0, ""] and seated == [3, Player.SIT_TIME_SCALE, ""]
		and stream.clocks - clocks == 5 and mode == MultiplayerPeer.TRANSFER_MODE_RELIABLE,
		"pause, 3x and a seated 4x arrive in %d reliable clock messages and the client can't change them; clocks %d ms apart at most at 1x (under 100)"
		% [stream.clocks - clocks, roundi(drift * 1000.0)])

	_change_buildings(world, crate)
	await _paced(trace, WITHIN)
	theirs = await _ask("built")
	var residents: int = (await _ask("movers")).get("residents", 0)
	var mine := NET_CLIENT.Built.of(world)
	var same: bool = theirs.get("buildings") == mine
	if not same:
		_print_differences(mine, theirs.get("buildings", {}))
	check(joined and same and residents == world.colony.settlers.size(),
		"%d buildings have the host's to_save() on the client %.0f s after placing, removing, upgrading and painting, with %d residents"
		% [mine.size(), WITHIN, residents])

	await _end_run(main)
	session.free()  # the next test gets a session with the real stream


## Cables one machine to one generator, so that a network both makes and draws power. The base is packed, so it
## tries every pair until one has a free way through.
func _wire_one_network(world: World) -> void:
	var all := world.buildings.values()
	for source: Building in all.filter(func(b: Building) -> bool: return b.is_power_source()):
		for user: Building in all.filter(func(b: Building) -> bool: return b.uses_power()):
			var route := CableRoute.plan(world, source, user.cell)
			if route.error == "":
				world.lay_cable(route.cells)
				return


## Places, removes, replaces, upgrades, paints and changes settings.
func _change_buildings(world: World, crate: Building) -> void:
	var near := world.gen.spawn_cell
	crate.request = {}  # a field that disappears
	world.find_building("silo").set_paint("d96c2a")
	(world.find_building("smelter") as Machine).queue_recipe("iron_plate", 3)
	var panel := world.find_building("solar")
	var freed := panel.cell
	world.remove_building(freed)
	world.place_building("crate", freed)  # another building on the same cell
	world.remove_building(world.find_building("fabricator").cell)
	var pole := world.place_building("power_pole", _spot_near(world, "power_pole", near))
	world.lay_cable([_spot_near(world, Buildings.CABLE, pole.cell)])
	var iron: Array = world.gen.deposits.keys().filter(func(c: Vector2i) -> bool:
		return world.gen.deposits[c].type == "iron" and world.placement_error("drill", c) == "")
	world.upgrade_building(world.place_building("drill", iron[0]))
	var block := _find_block(world, near, UPGRADE_BLOCK.x, UPGRADE_BLOCK.y)
	var habitat := world.place_building("habitat", block + Vector2i.ONE) as Habitat
	world.upgrade_building(habitat)
	world.colony.spawn_settler(habitat)  # moves into a home this side gets after it hears of the settler


## `seconds` of real time with the host's game in step with it, however fast the machine renders frames.
## Returns what `trace` noted in those frames.
func _paced(trace: Node, seconds: float) -> Array:
	trace.times.clear()
	await _run_for(seconds)
	return trace.times.duplicate()


## Runs the game for `seconds` of real time.
func _run_for(seconds: float) -> void:
	var next := Time.get_ticks_usec()
	for frame in roundi(seconds * FPS):
		next += roundi(1000000.0 / FPS)
		OS.delay_usec(maxi(0, next - Time.get_ticks_usec()))
		await get_tree().process_frame


## The most the client's clock was off the host's at the same moment, INF without samples to compare.
func _drift(host: Array, client: Array) -> float:
	var worst := 0.0
	var compared := 0
	var i := 1
	for sample: Array in client:
		if sample[0] < host[0][0] or sample[0] > host.back()[0]:
			continue
		while host[i][0] < sample[0]:
			i += 1
		var share := inverse_lerp(host[i - 1][0], host[i][0], sample[0])
		worst = maxf(worst, absf(lerpf(host[i - 1][1], host[i][1], share) - sample[1]))
		compared += 1
	return worst if compared > FPS else INF


func _print_differences(mine: Dictionary, theirs: Dictionary) -> void:
	for cell: Vector2i in mine:
		if mine[cell] != theirs.get(cell):
			print("  host %s %s\n  client %s" % [cell, mine[cell], theirs.get(cell)])
	for cell: Vector2i in theirs:
		if not mine.has(cell):
			print("  only on the client: %s %s" % [cell, theirs[cell]])
