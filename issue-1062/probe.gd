extends "res://tests/test_base.gd"
## Scratch (#1062): what one press of every HUD key does in every state of the panels, and what an event costs.

const KEYS := {"Esc": KEY_ESCAPE, "M": KEY_M, "K": KEY_K, "G": KEY_G, "H": KEY_H, "N": KEY_N, "L": KEY_L}
const PADS := {"B": JOY_BUTTON_B, "Up": JOY_BUTTON_DPAD_UP, "Left": JOY_BUTTON_DPAD_LEFT}
const NAMES := ["work", "card", "map", "book", "stats", "log"]
const CALLS := 20000
var main: Node
var hud: Node
var p: Player
var s: Settler


func _ready() -> void:
	main = await _fresh_run()
	hud = main.hud
	p = main.get_node("Logic/Objects/Player1")
	var world: World = main.world
	world.note_item("frame")
	s = world.colony.spawn_settler(world.place_building("habitat", _spot_near(world, "habitat", world.gen.spawn_cell + Vector2i(8, 6))) as Habitat)
	main.coop.pads.assign([0])
	main.coop.devices.erase(1)
	main.coop.adopt(p)
	var only_bench := "bench=1" in OS.get_cmdline_user_args()
	if not only_bench:
		for mode: String in ["play", "typing", "menu"]:
			for mask in 64:
				for key: String in KEYS.keys() + PADS.keys():
					_reset()
					_open(mask)
					GameSession.typing = mode == "typing"
					GameSession.menu_open = mode == "menu"
					var before := _state()
					_send(key)
					print("PROBE %s | %s | %s -> %s" % [mode, key, before, _state()])
	for open: String in ["none", "map"]:
		_reset()
		_open(0 if open == "none" else 4)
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
	_reset()
	get_tree().quit()


func _reset() -> void:
	main.pause_menu.close()
	hud.work_panel.close()
	hud.settler_card.close()
	hud.world_map.close()
	hud.recipe_book.close()
	hud.stats_panel.close()
	hud._help.visible = false
	p.close_board()
	GameSettings.always_names = false
	GameSession.typing = false
	GameSession.menu_open = false


func _open(mask: int) -> void:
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
	if mask & 32:
		p.log_open = true


func _state() -> String:
	var flags := [hud.work_panel.visible, hud.settler_card.visible, hud.world_map.is_open, hud.recipe_book.is_open, hud.stats_panel.is_open(), p.log_open]
	var out: Array[String] = []
	for i in flags.size():
		if flags[i]:
			out.append(NAMES[i])
	if hud._help.visible:
		out.append("help")
	if GameSettings.always_names:
		out.append("names")
	if main.pause_menu.is_open:
		out.append("PAUSE")
	return "+".join(out) if not out.is_empty() else "-"


func _send(key: String) -> void:
	for down: bool in [true, false]:
		var event: InputEvent
		if KEYS.has(key):
			var k := InputEventKey.new()
			k.keycode = KEYS[key]
			k.physical_keycode = KEYS[key]
			k.pressed = down
			event = k
		else:
			var b := InputEventJoypadButton.new()
			b.button_index = PADS[key]
			b.pressed = down
			event = b
		get_viewport().push_input(event)
