extends "res://tests/test_base.gd"
## #251: names a player writes on sign posts, crates, silos and beacons. One function per acceptance bullet.

const KINDS: Array[String] = ["sign_post", "crate", "silo", "beacon"]
const LONG_TEXT := "North iron ore overflow store"  # 29 characters
const CUT_TEXT := "North iron ore overflow"  # its first 24, without the trailing space
const NAME_ZOOM := 1.25
const HOTKEYS: Array[Key] = [KEY_N, KEY_H, KEY_M, KEY_P, KEY_G, KEY_K, KEY_Z, KEY_B, KEY_Q, KEY_E]


func run() -> bool:
	print("Signs and labels")
	await _test_saved_and_loaded()
	await _test_max_length()
	await _test_name_tags()
	await _test_beacon_list()
	await _test_typing()
	_clear_test_saves()
	return true


## One of each of KINDS near the pod, named after its kind, e.g. "My silo".
func _named_places(world: World) -> Array[Building]:
	for item: String in Items.ITEMS:
		world.note_item(item)
	var out: Array[Building] = []
	var pod := world.find_building("crash_pod")
	for id in KINDS:
		var b := world.place_building(id, _spot_near(world, id, pod.cell))
		b.set_given_name("My " + id)
		out.append(b)
	return out


func _test_saved_and_loaded() -> void:
	var main := await _fresh_run()
	var world: World = main.world
	var cells: Array = _named_places(world).map(func(b: Building) -> Vector2i: return b.cell)
	var blank := world.place_building("sign_post", _spot_near(world, "sign_post", world.find_building("crash_pod").cell))
	var blank_cell := blank.cell
	world.restore(JSON.parse_string(JSON.stringify(world.snapshot())))
	var names: Array = cells.map(func(c: Vector2i) -> String: return world.building_at(c).given_name())
	check(names == KINDS.map(func(id: String) -> String: return "My " + id) and world.building_at(blank_cell).given_name() == "",
		"names on a sign post, crate, silo and beacon survive save and load (%s)" % [names])
	main.queue_free()
	await get_tree().process_frame


func _test_max_length() -> void:
	var main := await _fresh_run()
	var world: World = main.world
	var cut := true
	for b in _named_places(world):
		b.set_given_name(LONG_TEXT)
		var written := b.given_name()
		var record := b.to_save()
		record["name"] = LONG_TEXT  # an edited save
		b.from_save(record)
		cut = cut and written == CUT_TEXT and b.given_name() == CUT_TEXT
	var field: LineEdit = main.hud.name_dialog.input
	check(cut and Building.NAME_MAX == 24 and field.max_length == 24,
		"a name is at most 24 characters in the field, when written and when loaded")
	main.queue_free()
	await get_tree().process_frame


func _test_name_tags() -> void:
	var saved := GameSettings.always_names
	var main := await _fresh_run()
	var world: World = main.world
	var places := _named_places(world)
	var hud = main.hud
	main.camera.base_zoom = NAME_ZOOM
	main.camera.snap_to_target()
	await get_tree().process_frame
	GameSettings.always_names = true
	hud._near_age = 1.0e9
	hud._queued_tags.clear()
	hud._queue_near_names(main.camera, world, {})
	var shown: Array = hud._queued_tags.map(func(t: Dictionary) -> String: return t.text)
	var hovered: Array = places.map(func(b: Building) -> String: return hud._name_at(world, b.cell).name)
	var wanted: Array = KINDS.map(func(id: String) -> String: return "My " + id)
	check(wanted.all(func(n: String) -> bool: return shown.has(n)) and hovered == wanted,
		"the written names are the name tags at zoom 1.25, always on and pointed at (%s)" % [shown])
	hud._queued_tags.clear()
	GameSettings.always_names = saved
	main.queue_free()
	await get_tree().process_frame


func _test_beacon_list() -> void:
	var main := await _fresh_run()
	var world: World = main.world
	for item: String in Items.ITEMS:
		world.note_item(item)  # the beacon is locked until its parts were seen
	var near := world.place_building("beacon", _spot_near(world, "beacon", world.find_building("crash_pod").cell)) as Beacon
	var far := world.place_building("beacon", _spot_near(world, "beacon", near.cell + Vector2i(6, 0))) as Beacon
	var before := near.info_text()
	far.set_given_name("Frost camp")
	main.hud.world_map.open(world, main.get_node("Logic/Objects/Player1"))
	var listed: Array = near.destinations().map(func(b: Beacon) -> String: return b.given_name())
	var on_map: Array = main.hud.world_map.named_places().map(func(p: Dictionary) -> String: return p.text)
	check("Beacon 2" in before and listed == ["Frost camp"] and "Frost camp" in near.info_text() and on_map.has("Frost camp"),
		"a new beacon name shows at once in the travel list and on the map (%s)" % near.info_text())
	main.hud.world_map.close()
	main.queue_free()
	await get_tree().process_frame


func _test_typing() -> void:
	var saved := GameSettings.always_names
	var main := await _fresh_run()
	var world: World = main.world
	var hud = main.hud
	var p: Player = main.get_node("Logic/Objects/Player1")
	var post := world.place_building("sign_post", _spot_near(world, "sign_post", world.find_building("crash_pod").cell))
	var field: LineEdit = hud.name_dialog.input
	p.press_on(post, "use")
	await get_tree().process_frame
	await get_tree().process_frame
	var yaw: float = main.camera.target_yaw_deg
	var typed := ""
	for code in HOTKEYS:
		var letter := OS.get_keycode_string(code).to_lower()
		typed += letter
		_type(code, letter.unicode_at(0))
	Input.action_press("p1_build")
	for i in 3:
		await get_tree().physics_frame
	Input.action_release("p1_build")
	var held_off: bool = GameSettings.always_names == saved and not hud._help.visible and not hud.world_map.is_open \
		and GameClock.pause_reason == "" and not hud.stats_panel.is_open() and not hud.recipe_book.is_open \
		and main.camera.target_yaw_deg == yaw and p.build_state == Player.BuildState.NONE
	var text := field.text
	_type(KEY_ENTER)
	for i in 3:
		await get_tree().physics_frame
	var after_enter := post.given_name()
	_type(KEY_N, "n".unicode_at(0))
	var hotkey_back := GameSettings.always_names != saved
	p.press_on(post, "use")
	await get_tree().process_frame
	await get_tree().process_frame
	_type(KEY_X, "x".unicode_at(0))
	_type(KEY_ESCAPE)
	for i in 3:
		await get_tree().physics_frame
	check(held_off and text == typed and after_enter == typed and hotkey_back and post.given_name() == typed
			and not hud.name_dialog.visible and not GameSession.typing and not main.pause_menu.is_open,
		"hotkey letters go into the field and do nothing else; Enter saves, Esc leaves it and the hotkeys work again (%s)" % [[held_off, text, after_enter, hotkey_back, post.given_name(), hud.name_dialog.visible, GameSession.typing, main.pause_menu.is_open]])
	await _test_pad_leaves(p, post, hud.name_dialog)
	GameSettings.always_names = saved
	GameSettings.save()
	main.queue_free()
	await get_tree().process_frame


## A pad opens the field with A but cannot type, so B has to give the player back.
func _test_pad_leaves(p: Player, post: Building, dialog: NameDialog) -> void:
	var before := post.given_name()
	p.press_on(post, "use")
	await get_tree().process_frame
	await get_tree().process_frame
	var opened := dialog.visible and GameSession.typing
	for down: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = 1  # not only the first pad
		event.button_index = JOY_BUTTON_B
		event.pressed = down
		get_viewport().push_input(event)
	for i in 3:
		await get_tree().physics_frame
	check(opened and not dialog.visible and not GameSession.typing and post.given_name() == before,
		"a pad's B closes the field, keeps the name and gives the player back")


func _type(code: Key, unicode := 0) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.unicode = unicode
		event.pressed = down
		get_viewport().push_input(event)
