extends "res://tests/test_base.gd"
## Scratch (#1062): what one press does in every state of the HUD panels and of the player, sent with
## `Input.parse_input_event`, so the player polls it as well. `part=1/4` runs a quarter of the presses.

const KEYS := {"Esc": KEY_ESCAPE, "M": KEY_M, "K": KEY_K, "G": KEY_G, "H": KEY_H, "N": KEY_N, "L": KEY_L}
const PADS := {"B": JOY_BUTTON_B, "Up": JOY_BUTTON_DPAD_UP, "Left": JOY_BUTTON_DPAD_LEFT}
const PANELS := ["work", "card", "map", "book", "stats"]
const PLAYER := ["none", "log", "placing", "dock", "machine", "trade", "mailbox", "removal", "selection", "seat"]
const HOUR := 10.0
const CALLS := 20000
var main: Node
var hud: Node
var p: Player
var s: Settler
var smelter: Machine
var bench: Building


class StubTradeScreen extends TradeScreen:
	func process(_frame: PlayerInput) -> void:
		pass


func _ready() -> void:
	main = await _fresh_run()
	hud = main.hud
	p = main.get_node("Logic/Objects/Player1")
	var world: World = main.world
	world.note_item("frame")
	var c := world.gen.spawn_cell
	s = world.colony.spawn_settler(world.place_building("habitat", _spot_near(world, "habitat", c + Vector2i(8, 6))) as Habitat)
	smelter = world.place_building("smelter", _spot_near(world, "smelter", c + Vector2i(-8, 6))) as Machine
	bench = world.place_building("bench", _spot_near(world, "bench", c + Vector2i(-8, -6)))
	main.coop.pads.assign([0])
	main.coop.devices.erase(1)
	main.coop.adopt(p)
	var args := OS.get_cmdline_user_args()
	if "bench=1" in args:
		_bench()
	else:
		var part := [0, 1]
		for a in args:
			if a.begins_with("part="):
				part = [int(a.get_slice("=", 1).get_slice("/", 0)) - 1, int(a.get_slice("/", 1))]
		var only := ""
		for a in args:
			if a.begins_with("own="):
				only = a.trim_prefix("own=")
		var n := 0
		for mode: String in ["play", "typing", "menu"]:
			for own: String in (PLAYER if only == "" else [only]):
				for key: String in (KEYS.keys() + PADS.keys() if own in ["none", "log"] else ["Esc", "B"]):
					for mask in 32:
						n += 1
						if n % part[1] == part[0]:
							await _press(mode, own, key, mask)
		print("PRESSES %d" % n)
	_reset()
	get_tree().quit()


func _press(mode: String, own: String, key: String, mask: int) -> void:
	_reset()
	await get_tree().physics_frame
	if mask & 1:
		hud.work_panel.open(main.world)
	if mask & 2:
		hud.settler_card.open(s)
	if mask & 4:
		hud.world_map.open(main.world, p, null)
	if mask & 8:
		hud.recipe_book.open({})
	if mask & 16:
		hud.stats_panel.toggle()
	match own:
		"log": p.log_open = true
		"placing": p.start_placing("crate")
		"dock": p.open_menu()
		"machine": p.open_panel(smelter)
		"trade": p.screen = StubTradeScreen.new(p)
		"mailbox": p.mailbox_open = true
		"removal": p.request_removal(smelter.cell)
		"selection":
			_hold_mouse(true)  # a drag ends by itself once the button is up
			p.select_from = p.world.cell_of(p.global_position)
		"seat": p.try_sit(bench)
	GameSession.typing = mode == "typing"
	GameSession.menu_open = mode == "menu"
	var before := _state()
	if own == "selection":
		await get_tree().physics_frame
		before = _state()
	await _send(key)
	print("PROBE %s | %s | %s + %s | %s -> %s" % [mode, key, _names(mask), own, before, _state()])


func _bench() -> void:
	for open: String in ["none", "map"]:
		_reset()
		if open == "map":
			hud.world_map.open(main.world, p, null)
		for kind: String in ["mouse motion", "key"]:
			var event: InputEvent = InputEventMouseMotion.new()
			if kind == "key":
				event = InputEventKey.new()
				event.physical_keycode = KEY_W
				event.pressed = true
			var from := Time.get_ticks_usec()
			for i in CALLS:
				hud._unhandled_input(event)
			print("BENCH %s open, %s: %.3f us" % [open, kind, float(Time.get_ticks_usec() - from) / CALLS])


func _hold_mouse(down: bool) -> void:
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) == down:
		return
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.position = Vector2(4, 4)
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _reset() -> void:
	_hold_mouse(false)
	main.pause_menu.close()
	hud.work_panel.close()
	hud.settler_card.close()
	hud.world_map.close()
	hud.recipe_book.close()
	hud.stats_panel.close()
	hud._help.visible = false
	p.close_board()
	p.close_mailbox()
	p.close_build()
	p.close_panel()
	p.cancel_removal()
	p.screen = null
	p.select_from = Player.NO_CELL
	if p.is_sitting():
		p.stand()
	GameSettings.always_names = false
	GameSession.typing = false
	GameSession.menu_open = false
	GameClock.jump_to_hours(HOUR)
	GameClock.set_speed_index(1)


func _names(mask: int) -> String:
	return "+".join(range(5).filter(func(i: int) -> bool: return mask & (1 << i)).map(func(i: int) -> String: return PANELS[i]))


func _state() -> String:
	var flags := {"work": hud.work_panel.visible, "card": hud.settler_card.visible, "map": hud.world_map.is_open,
		"book": hud.recipe_book.is_open, "stats": hud.stats_panel.is_open(), "log": p.log_open,
		"placing": p.build_state == Player.BuildState.PLACING, "dock": p.build_state == Player.BuildState.MENU,
		"machine": p.panel_machine != null, "trade": p.trade_open, "mailbox": p.mailbox_open,
		"removal": p.removal_cell != Player.NO_CELL, "selection": p.select_from != Player.NO_CELL, "seat": p.is_sitting(),
		"help": hud._help.visible, "names": GameSettings.always_names, "PAUSE": main.pause_menu.is_open}
	var out: Array = flags.keys().filter(func(id: String) -> bool: return flags[id])
	return "+".join(out) if not out.is_empty() else "-"


func _send(key: String) -> void:
	for down: bool in [true, false]:
		var event: InputEvent
		if KEYS.has(key):
			event = InputEventKey.new()
			event.keycode = KEYS[key]
			event.physical_keycode = KEYS[key]
		else:
			event = InputEventJoypadButton.new()
			event.button_index = PADS[key]
		event.pressed = down
		Input.parse_input_event(event)
		for i in (3 if down else 2):
			await get_tree().physics_frame
