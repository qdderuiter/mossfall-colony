extends "res://tests/features/test_building_panel.gd"
## The panel of a drone hub and its warning sign (#1123), driven with real keys, pad buttons and clicks.
## One test for each acceptance criterion; the co-op presses are in test_requests.

const HUB_AWAY := Vector2i(18, 0)  # from the crash pod: out of the hub's range, so no storage is nearby

var _hub: DroneHub
var _smelter_by_hub: Machine


func run() -> bool:
	print("Drone hub panel")
	_main = await _fresh_run()
	_world = _main.world
	_player = _main.get_node("Logic/Objects/Player1")
	_panel = _player.building_panel
	_main.coop.pads.assign([PAD])
	_main.coop.devices.erase(1)
	_main.coop.adopt(_player)
	_player.message.connect(func(text: String) -> void: _said.append(text))
	for item: String in Items.ITEMS:
		_world.note_item(item)
	_world.power.legacy_shared_grid = true  # everything is linked
	for i in 3:
		_place("solar")
	for s in _world.colony.settlers:
		s.set_job("prospector")  # a hauler would carry the plates away
	await _test_panel()
	await _test_in_front()
	await _test_status_line()
	await _test_sign()
	await _test_hub_upgrade()
	await _test_no_storage()
	await _test_no_batch_setting()
	await _test_old_save()
	await _test_hub_card_gone()
	await _test_hub_inputs()
	_main.queue_free()
	await get_tree().process_frame
	return true


## A new hub with a smelter beside it, away from every storage, and a player with an empty bag facing the hub.
func _fresh_hub() -> void:
	GameClock.set_speed_index(0)  # drones only move when a test makes them
	_player.screen = null
	_player.inventory.clear()
	_player.close_build()
	var near := _world.find_building("crash_pod").cell + HUB_AWAY
	for b: Building in _world.buildings.values().duplicate():
		if b.id != "crash_pod" and b.id != "solar" and Logistics.cell_gap(b.cells(), [near] as Array[Vector2i]) <= DroneHub.RADIUS * 2:
			_world.remove_building(b.cell)
	for p in get_tree().get_nodes_in_group("pickups"):
		p.free()
	_hub = _world.place_building("drone_hub", _spot_near(_world, "drone_hub", near)) as DroneHub
	_smelter_by_hub = _world.place_building("smelter", _spot_near(_world, "smelter", _hub.cell + Vector2i(3, 0))) as Machine
	_smelter_by_hub.queue.clear()
	_said.clear()
	_player._taken_ago = INF
	_face_hub()
	await _frames(3)


func _face_hub() -> void:
	for side: Vector2i in [Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN, Vector2i.RIGHT]:
		if _world.colony.is_open(_hub.cell + side):
			_player.global_position = _world.center_of(_hub.cell + side)
			_player.facing = Vector2(-side)
			_player.target_cell = _hub.cell  # the player does not look again while the game stands still
			return


func _step_away() -> void:
	_player.global_position = _world.center_of(_hub.cell + Vector2i(0, -7))
	_player.target_cell = _hub.cell + Vector2i(0, -7)


func _crate_by_hub() -> Building:
	return _world.place_building("crate", _spot_near(_world, "crate", _hub.cell + Vector2i(0, 3)))


func _fill(crate: Building) -> void:
	crate.storage.add("wood", 100000)


func _show_hub() -> HubPage:
	HubScreen.open(_player, _hub)
	await _frames(1)
	return _panel.page as HubPage


func _shown_buttons() -> Array:
	return _panel._buttons().map(func(b: PanelButton) -> String: return b.text)


func _test_panel() -> void:
	await _fresh_hub()
	GameClock.set_speed_index(1)
	await _tap("use")
	var mk1 := _player.panel_building == _hub and _panel.page is HubPage and _shown_buttons() == ["Upgrade", "Remove", "Close"] \
		and _texts(_panel).has("Drone hub") and _texts(_panel).has(_hub.status_line()) and _panel.focused == _panel.close_button
	var seen := [_shown_buttons(), _texts(_panel)]
	_player.screen = null
	_world.upgrade_building(_hub)
	await _show_hub()
	check(mk1 and _shown_buttons() == ["Remove", "Close"] and _texts(_panel).has("Drone hub Mk2") and _texts(_panel).size() == 2,
		"panel: use opens it with the name, one status line, the upgrade, Remove and Close, and a Mk2 shows no upgrade and no setting (%s; %s)"
		% [seen, _texts(_panel)])
	_player.screen = null


func _test_in_front() -> void:
	var seen := []
	for is_mk2: bool in [false, true]:
		await _fresh_hub()
		if is_mk2:
			_world.upgrade_building(_hub)
		await _frames(2)
		var tag: MachineTag = _main.hud.machine_tags.tag(0)
		var by_key := _texts(tag) == [_key_name("use"), "Open"]
		var was_pad := ControlHints.pad_in_use
		ControlHints.pad_in_use = true
		await _frames(1)
		var by_pad := _texts(tag) == [ControlHints.fill("{use}"), "Open"] and _texts(tag)[0] != _key_name("use")
		ControlHints.pad_in_use = was_pad
		var none_under: bool = _main.hud.prompt_chip(_world, _hub.cell) == "" and _main.hud.should_suppress_status_tag(_hub)
		_smelter_by_hub.storage.add(PLATE, 30)  # nowhere to take them
		await _show_hub()
		await _frames(2)
		var only_sign := _texts(tag).is_empty() and tag.problem.is_visible_in_tree()
		_player.screen = null
		seen.append([by_key, by_pad, none_under, only_sign])
	check(seen == [[true, true, true, true], [true, true, true, true]],
		"in front of the hub: only the use key or pad button with Open above it, no text under it, and with the panel open only the warning sign stays, for Mk1 and Mk2 (%s)"
		% [seen])


func _test_status_line() -> void:
	await _fresh_hub()
	var idle := _hub.status_line()
	_smelter_by_hub.storage.add(PLATE, 30)
	var no_store := _hub.status_line()
	var crate := _crate_by_hub()
	_fill(crate)
	var full := _hub.status_line()
	crate.storage.clear()
	var drones := _hub.drones
	for d: Drone in drones:
		d.job = _hub.request_job()
	var busy := _hub.status_line()
	await _show_hub()
	check(idle == "Nothing to carry right now" and no_store == "Nothing to do, no crate or silo nearby"
		and full == "Nothing to do, storage nearby is full" and busy == "3 drones working" and _texts(_panel).has(busy),
		"status line: busy drones, full storage, no crate or silo, and nothing to carry each say so (%s)" % [[idle, no_store, full, busy]])
	_player.screen = null


func _test_sign() -> void:
	await _fresh_hub()
	var lamps: StatusLamps = _main.status_lamps
	var tile := StatusLamps.icon_tile(StatusLamps.NO_ROOM)
	_step_away()  # no tag is up
	await _frames(2)
	_smelter_by_hub.storage.add(PLATE, 30)
	lamps.refresh()
	var no_store := lamps.sign_tile_for(_hub) == tile and _main.hud.machine_tags.tag(0) == null
	var crate := _crate_by_hub()
	_fill(crate)
	lamps.refresh()
	var full := lamps.sign_tile_for(_hub) == tile
	_face_hub()
	await _frames(3)
	lamps.refresh()
	var tag: MachineTag = _main.hud.machine_tags.tag(0)
	var faced := tag != null and tag.building == _hub and tag.problem.is_visible_in_tree() and lamps.sign_tile_for(_hub) == -2
	await _show_hub()
	await _frames(2)
	lamps.refresh()
	var open := tag.problem.is_visible_in_tree() and lamps.sign_tile_for(_hub) == -2
	_player.screen = null
	crate.storage.clear()
	await _frames(2)
	lamps.refresh()
	var gone := not tag.problem.is_visible_in_tree() and lamps.sign_tile_for(_hub) == -2
	_step_away()
	await _frames(3)
	lamps.refresh()
	check(tile >= 0 and no_store and full and faced and open and gone and lamps.sign_tile_for(_hub) == -2,
		"warning sign: a crate hangs above the hub in both nothing to do cases, with the panel closed or open, one sign only, and goes when storage has room (%s)"
		% [[no_store, full, faced, open, gone]])


func _test_hub_upgrade() -> void:
	await _fresh_hub()
	GameClock.set_speed_index(1)
	var page := await _show_hub()
	var button := page.upgrade.button
	await _press_with_mouse(button)
	var words := _texts(_panel)
	var short: bool = _hub.id == "drone_hub" and button.is_visible_in_tree() and button.why == UpgradeBlock.SHORT_TEXT \
		and words.has("0 / 12 iron plate") and words.has("0 / 3 circuit") and _said.back() == UpgradeBlock.SHORT_TEXT
	_player.inventory.add(PLATE, 12)
	_player.inventory.add("circuit", 3)
	await _frames(2)
	await _press_with_mouse(button)
	await _frames(1)
	check(short and _hub.id == "drone_hub_mk2" and _player.inventory.count(PLATE) == 0 and _player.inventory.count("circuit") == 0
		and _panel.focused == _panel.close_button and _player.panel_building == _hub,
		"upgrade: the button pays 12 iron plate and 3 circuit, and without them it stays and says which (%s, %s)" % [short, words])
	_player.screen = null


func _test_no_storage() -> void:
	await _fresh_hub()
	var drone: Drone = _hub.drones[0]
	drone.cargo_id = PLATE
	drone.cargo = 8
	drone.global_position = _smelter_by_hub.global_position
	for i in 100:
		drone._deliver(0.1)
	var waits := _hub.storage == null and drone.cargo == 8 and drone.global_position == drone.home \
		and _hub.status_line() == DroneHub.NO_STORE
	var crate := _crate_by_hub()
	for i in 100:
		if drone.cargo > 0:
			drone._deliver(0.1)
	check(waits and drone.cargo == 0 and crate.storage.count(PLATE) == 8,
		"no storage: a hub holds nothing, a drone with nowhere to take its cargo waits at home, and delivers once there is room (%s, %d)"
		% [waits, crate.storage.count(PLATE)])


func _test_no_batch_setting() -> void:
	await _fresh_hub()
	_world.upgrade_building(_hub)
	_smelter_by_hub.set_recipe(PLATE)
	var cap := _smelter_by_hub.input_cap(IRON)
	var want := mini(cap, int(_smelter_by_hub.batch_inputs()[IRON]) + cap / 2)
	var said := _hub.prev_interact(_player)
	check(_smelter_by_hub.restock_target(IRON) == want and said == "" and not _hub.to_save().has("restock_batches")
		and not _hub.to_save().has("storage"),
		"no batch setting: a Mk2 always keeps machines stocked for one batch and the buffer, and Q sets nothing (%d, %s)" % [want, said])


## What lies or is stored anywhere of `item`.
func _everywhere(item: String) -> int:
	var n := 0
	for b: Building in _world.buildings.values():
		if b.storage != null:
			n += b.storage.count(item)
	for p in get_tree().get_nodes_in_group("pickups"):
		if p.item_id == item and not p.is_queued_for_deletion():
			n += 1
	return n


func _test_old_save() -> void:
	await _fresh_hub()
	var crate := _crate_by_hub()
	_fill(crate)
	crate.storage.slots[0] = null
	crate.storage.add(PLATE, 100000)
	crate.storage.remove(PLATE, 10)  # room for ten plates, none for coal
	var far := _world.place_building("crate", _spot_near(_world, "crate", _hub.cell + Vector2i(-DroneHub.RADIUS - 5, 0)))
	_world.upgrade_building(_hub)
	var cell := _hub.cell
	var far_cell := far.cell
	var crate_cell := crate.cell
	var before_plate := _everywhere(PLATE)
	var before_coal := _everywhere("coal")
	var snap: Dictionary = JSON.parse_string(JSON.stringify(_world.snapshot()))
	for entry: Dictionary in snap.buildings:
		if Vector2i(int(entry.cell[0]), int(entry.cell[1])) == cell:
			entry["storage"] = [{"id": PLATE, "count": 25}, {"id": "coal", "count": 7}, null, null]
			entry["restock_batches"] = 3
	_world.restore(snap)
	await _frames(1)
	var hub := _world.building_at(cell) as DroneHub
	var dropped := get_tree().get_nodes_in_group("pickups").filter(func(p: Node) -> bool: return p.item_id == PLATE or p.item_id == "coal")
	var beside := dropped.all(func(p: Node2D) -> bool: return p.global_position.distance_to(hub.global_position) < 3 * World.TILE)
	var moved := _world.building_at(crate_cell).storage.count(PLATE) - (crate.storage.count(PLATE) if is_instance_valid(crate) else 0)
	check(hub.storage == null and _everywhere(PLATE) == before_plate + 25 and _everywhere("coal") == before_coal + 7
		and dropped.size() == 15 + 7 and beside and _world.building_at(far_cell).storage.count(PLATE) == 0
		and not hub.to_save().has("restock_batches"),
		"old saves: items in a hub move to storage in range, the rest lies beside the hub, nothing is lost, and a batch setting is ignored (%d, %d, %d)"
		% [_everywhere(PLATE) - before_plate, _everywhere("coal") - before_coal, dropped.size()])
	_hub = hub
	_smelter_by_hub = null


func _test_hub_card_gone() -> void:
	await _fresh_hub()
	var cards: UpgradeCards = _main.hud.upgrade_cards
	_player.target_cell = _hub.cell
	cards.update(get_viewport().get_camera_3d(), _main.hud.players, _main.hud.icons)
	var over_hub := cards.card(0)
	var cottage := _world.place_building("cottage", _spot_near(_world, "cottage", _hub.cell + Vector2i(-3, 0)))
	_player.target_cell = cottage.cell
	cards.update(get_viewport().get_camera_3d(), _main.hud.players, _main.hud.icons)
	check(over_hub == null and cards.card(0) != null,
		"card gone: the upgrade card no longer appears over a drone hub, and a home keeps it")


func _test_hub_inputs() -> void:
	for how: String in ["mouse", "keyboard", "gamepad"]:
		var failed: Array[String] = []
		for id: String in ["upgrade", "remove", "close"]:
			await _fresh_hub()
			GameClock.set_speed_index(1)
			_player.inventory.add(PLATE, 12)
			_player.inventory.add("circuit", 3)
			var page := await _show_hub()
			var button: PanelButton = {"upgrade": page.upgrade.button, "remove": _panel._foot_left.get_child(0),
				"close": _panel.close_button}[id]
			var is_reached := true
			if how == "mouse":
				await _press_with_mouse(button)
			else:
				is_reached = await _press_with_keys(button, how == "gamepad")
			var done: bool = {"upgrade": _hub.id == "drone_hub_mk2", "remove": _player.removal_cell == _hub.cell,
				"close": _player.screen == null}[id]
			if not is_reached or not done:
				failed.append("%s (%s, %s)" % [id, is_reached, _said])
			if _player.removal_cell != Player.NO_CELL:
				await _tap("cancel", how == "gamepad")
		check(failed.is_empty(), "input: upgrade, remove and close each work with the %s (%s)" % [how, failed])
	_player.screen = null
