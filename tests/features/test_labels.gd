extends "res://tests/test_base.gd"
## #251 and #720: names a player writes on sign posts, crates, silos and beacons. One function per acceptance bullet.

const KINDS: Array[String] = ["sign_post", "crate", "silo", "beacon"]
const LONG_TEXT := "North iron ore overflow store"  # 29 characters
const CUT_TEXT := "North iron ore overflow"  # its first 24, without the trailing space
const NAME_ZOOM := 1.25
const PAD := 0  # player 1's pad
const OTHER_PAD := 1
const PAD_STEPS := 30  # more D-pad presses than any two controls of the field are apart
const HOTKEYS: Array[Key] = [KEY_N, KEY_H, KEY_M, KEY_P, KEY_G, KEY_K, KEY_Z, KEY_B, KEY_Q, KEY_E]


func run() -> bool:
	print("Signs and labels")
	await _test_saved_and_loaded()
	await _test_max_length()
	await _test_name_tags()
	await _test_beacon_list()
	await _test_typing()
	await _test_pad_writes()
	await _test_menu_over_field()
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
	var main := await _fresh_run(["world", "players", "goals"])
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


## The texts of `player`'s building panel once it has been drawn again.
func _panel_labels(player: Player) -> Array:
	for i in 2:
		await get_tree().process_frame
	return player.building_panel.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)


func _test_beacon_list() -> void:
	var main := await _fresh_run()
	var world: World = main.world
	for item: String in Items.ITEMS:
		world.note_item(item)  # the beacon is locked until its parts were seen
	var near := world.place_building("beacon", _spot_near(world, "beacon", world.find_building("crash_pod").cell)) as Beacon
	var far := world.place_building("beacon", _spot_near(world, "beacon", near.cell + Vector2i(6, 0))) as Beacon
	var player: Player = main.get_node("Logic/Objects/Player1")
	BeaconScreen.open(player, near)
	var before := await _panel_labels(player)
	far.set_given_name("Frost camp")
	var after := await _panel_labels(player)
	player.screen = null
	main.hud.world_map.open(world, main.get_node("Logic/Objects/Player1"))
	var listed: Array = near.destinations().map(func(b: Beacon) -> String: return b.given_name())
	var on_map: Array = main.hud.world_map.named_places().map(func(p: Dictionary) -> String: return p.text)
	check(before.has("Beacon 2") and listed == ["Frost camp"] and after.has("Frost camp") and on_map.has("Frost camp"),
		"a new beacon name shows at once in the travel list and on the map (%s)" % [after])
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
	(hud.name_dialog.keypad.get_child(0) as Control).grab_focus()  # as after a click on a key: still types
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


## With pad events only: each kind gets a name, then that name is changed.
func _test_pad_writes() -> void:
	var main := await _fresh_run()
	var world: World = main.world
	var places := _named_places(world)
	var dialog: NameDialog = main.hud.name_dialog
	var p: Player = main.get_node("Logic/Objects/Player1")
	main.coop.pads.assign([PAD])  # as if plugged in before the run: headless runs have no real pads
	main.coop.devices.erase(1)
	main.coop.adopt(p)
	GameClock.set_speed_index(1)  # paused, a player does not turn to the building
	var written: Array[String] = []
	for b in places:
		p.global_position = world.center_of(b.cell + Vector2i.LEFT)
		p.facing = Vector2.RIGHT
		for i in 3:
			await get_tree().physics_frame
		# A new name over the old one, then one more letter on the next visit.
		for keys: Array in [[Keypad.CLEAR_KEY, NameDialog.SHIFT_KEY, "a"], [NameDialog.SPACE_KEY, "b"]]:
			if b is SignPost:
				await _pad_press(JOY_BUTTON_A)
			else:
				await _pad_left_trigger()
			for key: String in keys:
				await _pad_to(dialog, _key_of(dialog, key))
				await _pad_press(JOY_BUTTON_A)
			await _pad_to(dialog, dialog.find_children("*", "Button", true, false).filter(
				func(button: Button) -> bool: return button.text == "Save")[0])
			await _pad_press(JOY_BUTTON_A)
			written.append(b.given_name())
	var wanted: Array[String] = []
	for b in places:
		wanted.append_array(["A", "A b"])  # the shift key is back off on the next visit
	check(written == wanted and not dialog.visible and not GameSession.typing,
		"with only a gamepad a name is written and changed on a sign post, crate, silo and beacon (%s)" % [written])
	main.queue_free()
	await get_tree().process_frame


## A pad unplugged with the field open brings up the pause menu over it, which then has the input: A from another pad
## and Enter press RESUME, and the field under it neither moves nor saves.
func _test_menu_over_field() -> void:
	var main := await _fresh_run()
	var post: Building = _named_places(main.world)[0]
	var dialog: NameDialog = main.hud.name_dialog
	var p: Player = main.get_node("Logic/Objects/Player1")
	var menu: PauseMenu = main.pause_menu
	main.coop.pads.assign([PAD, OTHER_PAD])
	main.coop.devices.erase(1)
	main.coop.adopt(p)
	var resumed: Array[bool] = []
	for press: Callable in [_pad_press.bind(JOY_BUTTON_A, OTHER_PAD), _type.bind(KEY_ENTER)]:
		p.open_name_editor(post)
		for i in 3:
			await get_tree().physics_frame
		dialog.input.text = "Not saved"
		Input.joy_connection_changed.emit(PAD, false)
		for i in 3:
			await get_tree().physics_frame
		var was_open := menu.is_open
		await press.call()
		for i in 3:
			await get_tree().physics_frame
		resumed.append(was_open and not menu.is_open and dialog.visible and GameSession.typing)
		Input.joy_connection_changed.emit(PAD, true)
		dialog.cancel()
		for i in 3:
			await get_tree().physics_frame
	check(resumed == [true, true] and post.given_name() == "My sign_post",
		"a pause menu over the field keeps its input: another pad's A and Enter resume, nothing is saved (%s)" % [[resumed, post.given_name()]])
	main.queue_free()
	await get_tree().process_frame


## The keypad button that reads `key`, in either case.
func _key_of(dialog: NameDialog, key: String) -> Button:
	for button: Button in dialog.keypad.get_children():
		if button.text.to_lower() == key.to_lower():
			return button
	return null


## Walks the focus to `target` with the D-pad.
func _pad_to(dialog: NameDialog, target: Control) -> void:
	for i in PAD_STEPS:
		var focused := get_viewport().gui_get_focus_owner()
		if focused == target:
			return
		var button := JOY_BUTTON_DPAD_DOWN  # also what leaves the field
		if focused != null and focused != dialog.input and dialog.is_ancestor_of(focused):
			var gap := target.get_global_rect().get_center() - focused.get_global_rect().get_center()
			if absf(gap.y) < target.size.y / 2.0:  # same row
				button = JOY_BUTTON_DPAD_RIGHT if gap.x > 0.0 else JOY_BUTTON_DPAD_LEFT
			elif gap.y < 0.0:
				button = JOY_BUTTON_DPAD_UP
		await _pad_press(button)


func _pad_press(index: JoyButton, device := PAD) -> void:
	for down: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = device
		event.button_index = index
		event.pressed = down
		Input.parse_input_event(event)
		for i in 3:
			await get_tree().physics_frame


func _pad_left_trigger() -> void:
	for value: float in [1.0, 0.0]:
		var event := InputEventJoypadMotion.new()
		event.device = PAD
		event.axis = JOY_AXIS_TRIGGER_LEFT
		event.axis_value = value
		Input.parse_input_event(event)
		for i in 3:
			await get_tree().physics_frame


func _type(code: Key, unicode := 0) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.unicode = unicode
		event.pressed = down
		get_viewport().push_input(event)
