class_name Tutorial
extends Node
## The tutorial level (#794): a small, calm run that teaches the first controls one step at a time. main.gd makes
## this node first in a tutorial run, so its rules are there before the world is, and calls `begin` once the run
## stands. Nothing of the run is saved. Finishing and leaving both lead to the new-game screens.

const CHARACTER_SELECT := "res://scenes/menu/character_select.tscn"
const NOT_SAVED := "The tutorial is not saved"
const SEED := 42  # rocks beside the landing site and open ground to build on
const WALK_CELLS := 2.0
const ITEMS_TO_COLLECT := 3
const PRACTICE_BUILDING := "smelter"
const ORE_TO_LOAD := 3  # iron ore on top of what the smelter costs, for the loading lesson
const NEAR_CELLS := 2  # use this close to the smelter but not facing it, in the loading lesson, says to face it

## In teaching order. Texts name controls as "{action}", see ControlHints.fill. `pad_text` replaces a text that
## names the mouse, or a key no pad button stands for.
const STEPS: Array[Dictionary] = [
	{"id": "move", "title": "Walk around", "text": "Move with {move}."},
	{"id": "turn", "title": "Turn the camera", "text": "Press {camera_rotate_left} or {camera_rotate_right} to turn the camera."},
	{"id": "zones", "title": "Look at the zones",
		"text": "Press {toggle_zones} to see the zones of the ground, such as veins and springs."},
	{"id": "scan", "title": "Scan for deposits",
		"text": "Press {scan} to scan around you. Finds stay marked on your map. Press {scan_ore} to choose one ore to find. Outside the tutorial, make a scanner at the fabricator."},
	{"id": "collect", "title": "Mine some rock", "text": "Walk up to a rock, face it and hold {use} or the left mouse button.",
		"pad_text": "Walk up to a rock, face it and hold {use}."},
	{"id": "open_dock", "title": "Open the build dock", "text": "Press {build} to see what you can build."},
	{"id": "place", "title": "Place a building", "text": "{prev} and {next} switch groups. In {group}, click the {building}, or pick it with {move} and {use}.",
		"pad_text": "{prev} and {next} switch groups. In {group}, pick the {building} with {move} and press {use}."},
	{"id": "cable", "title": "Cable it to the pod",
		"text": "A machine without a cable stops. Press {build} to pick a {cable} for the {building}."},
	{"id": "load", "title": "Load the smelter",
		"text": "Walk up to the {building}, face it and press {use}. Then choose the iron ore."},
	{"id": "take", "title": "Collect your plate",
		"text": "In a few seconds the ore is a plate. Face the {building} and press {use} to take it. Next time, {load} loads it without opening the panel."},
	{"id": "pause", "title": "Pause the world", "text": "Press {game_pause} to stop time whenever you want to think.",
		"pad_text": "Press {cancel} to open the pause menu. Time stops while it is open."},
]
const KEYBOARD_ONLY: Array[String] = ["turn", "zones"]  # no pad button does these, so a pad leaves them out
const TURN_BLOCKED_TEXT := "Step back into the open first. Then press {camera_rotate_left} or {camera_rotate_right}."
const ZONES_OPEN_TEXT := "A vein zone is named after its ore. A vein extractor built there mines it forever. Press {toggle_zones} to go on."
const PLACING := {"text": "Click an open spot near you, or face one and press {use}. {rotate} turns the building.",
	"pad_text": "Face an open spot and press {use} to put it down. {rotate} turns the building."}
const CABLE_MENU_TEXT := "A machine without a cable stops. {prev} and {next} switch groups. In {cable_group}, click the {cable}, or pick it with {move} and {use}."
const CABLE_PAD_MENU_TEXT := "A machine without a cable stops. {prev} and {next} switch groups. In {cable_group}, pick the {cable} with {move} and press {use}."
const CABLE_PUT_AWAY_TEXT := "A machine without a cable stops. First press {cancel} to put the {building} away."
const CABLE_LAYING := {"text": "A machine without a cable stops. Click the crash pod, then the {building}, or face each and press {use}.",
	"pad_text": "A machine without a cable stops. Face the crash pod and press {use}, then do the same at the {building}."}
const REFUND_TEXT := "Face what you built and press {demolish} to get the materials back for the {building}."
const PUT_AWAY_TEXT := "First press {cancel} to put the building away."
const CLOSE_DOCK_TEXT := "First press {cancel} to close the build dock."
const DROP_CABLE_TEXT := "First press {cancel} to drop the cable end you picked."
const STOP_MODE_TEXT := "First press {cancel} to stop."  # painting or pasting
const CLOSE_PANEL_TEXT := "First press {cancel} to close this panel."
const LOAD_PANEL := {"text": "Click the iron ore in your bag, or move to it with {move} and press {use}.",
	"pad_text": "Pick the iron ore in your bag with {move} and press {use}."}
const TAKE_PANEL := {"text": "When the plate is ready, click Take, or move to it with {move} and press {use}. Next time, {load} loads the {building} without opening the panel.",
	"pad_text": "When the plate is ready, pick Take with {move} and press {use}. Next time, {load} loads the {building} without opening the panel."}
const NOT_FACING_TEXT := "Face the {building}, then press {use}"
const PAUSED_TEXT := "Nothing moves now. Press {game_pause} again to go on."

var main: Node  # main.gd
var step := 0  # index into STEPS; STEPS.size() once everything is done
var panel: TutorialPanel
var card: TutorialCard  # null until the last step is done
var _player: Player
var _rules_before := {}  # what the new-game screens had, put back afterwards
var _last_position := Vector2.ZERO
var _walked := 0.0  # px
var _collected := 0
var _has_built := false
var _has_paused := false
var _has_seen_zones := false
var _yaw_before := 0.0  # where the camera looked before the turning lesson
var _is_leaving := false


func _enter_tree() -> void:
	_rules_before = GameSession.rules
	var calm := GameRules.preset(GameRules.DEFAULT_PRESET)
	calm["map_size"] = GameRules.MAP_SIZES[0]  # the smallest loads fastest
	calm["storm_frequency"] = GameRules.STORM_FREQUENCY_MIN
	GameSession.set_rules(calm)


func _exit_tree() -> void:
	GameSession.set_rules(_rules_before)
	GameSession.menu_open = false


## Starts teaching `player`, once the run is built.
func begin(player: Player) -> void:
	_player = player
	_last_position = player.global_position
	# Everything the building, cabling and loading lessons use up, so none of them waits for mining or chopping.
	var gifts: Array[Dictionary] = [Buildings.cost_of(PRACTICE_BUILDING), Buildings.price({Buildings.CABLE: CableRoute.MAX_CELLS}),
		{"iron_ore": ORE_TO_LOAD}]
	for gift in gifts:
		for item: String in gift:
			player.inventory.add(item, int(gift[item]))
	player.inventory.add(Scanner.ITEM, 1)
	var world: World = main.world
	world.item_picked_up.connect(_on_item_picked_up)
	world.building_placed.connect(func(_b: Building) -> void: _has_built = true)
	main.goals.paused = true  # the colony log's goals belong to a real run
	var hud: Node = main.hud
	hud.goal_overlay.visible = false
	panel = TutorialPanel.new()
	hud.goal_overlay.stand_in = panel
	panel.leave_pressed.connect(leave)
	hud.add_child(panel)
	hud.tutorial_panel = panel
	hud.move_child(panel, hud.goal_overlay.get_index())  # under the map and the dialogs, as the goal line is


func is_finished() -> bool:
	return step >= STEPS.size()


## What the player should do now, with the controls of the device in use.
func instruction() -> String:
	if is_finished():
		return ""
	return _filled(_step_text())


## `text` with the names of the buildings and groups it speaks of, and the controls of the device in use.
func _filled(text: String) -> String:
	var building: Dictionary = Buildings.def(PRACTICE_BUILDING)
	var cable: Dictionary = Buildings.def(Buildings.CABLE)
	return ControlHints.fill(text.format({"group": Buildings.CATEGORY_NAMES[building.category],
		"building": String(building.name).to_lower(), "cable_group": Buildings.CATEGORY_NAMES[cable.category],
		"cable": String(cable.name).to_lower()}))


## The steps the device in use can do, as indices into STEPS.
func available_steps() -> Array[int]:
	var out: Array[int] = []
	for i in STEPS.size():
		if not (ControlHints.names_pad() and STEPS[i].id in KEYBOARD_ONLY):
			out.append(i)
	return out


## "1 / 3" while collecting, else "".
func counter() -> String:
	if is_finished() or STEPS[step].id != "collect":
		return ""
	return "%d / %d" % [mini(_collected, ITEMS_TO_COLLECT), ITEMS_TO_COLLECT]


## Ends the tutorial at any step and goes on to the normal new game.
func leave() -> void:
	if _is_leaving:
		return
	_is_leaving = true
	GameSession.menu_open = true  # nobody plays on under the fade
	InputSetup.set_menu_pad(true)  # as the title screen does for the new-game screens
	Transition.go(self, CHARACTER_SELECT)


func _input(event: InputEvent) -> void:
	ControlHints.note(event)
	if event.is_action_pressed("p1_use") and _is_near_but_not_facing():
		_player.message.emit(_filled(NOT_FACING_TEXT))


## In the loading lesson: walking free beside the smelter, with something else than a building in front.
func _is_near_but_not_facing() -> bool:
	if _player == null or is_finished() or STEPS[step].id != "load" or GameClock.is_paused() or GameSession.menu_open \
			or _player.screen != null or _player.build_state != Player.BuildState.NONE:
		return false
	var world: World = main.world
	if world.building_at(_player.target_cell) != null:
		return false
	var here: Array[Vector2i] = [world.cell_of(_player.global_position)]
	return _smelters().any(func(b: Building) -> bool: return Logistics.cell_gap(here, b.cells()) <= NEAR_CELLS)


func _process(_delta: float) -> void:
	if _player == null or is_finished():
		return
	_walked += _player.global_position.distance_to(_last_position)
	_last_position = _player.global_position
	if not step in available_steps():
		step += 1  # silently: there was nothing to learn
	elif _is_step_done():
		step += 1
		Sfx.trigger("goal_chime")
		if is_finished():
			_finish()
			return
	main.hud.pin_vein_name = STEPS[step].id == "zones"
	if STEPS[step].id != "turn":
		_yaw_before = main.camera.target_yaw_deg
	panel.show_step(self)


func _is_step_done() -> bool:
	match STEPS[step].id:
		"move":
			return _walked >= WALK_CELLS * World.TILE
		"turn":
			return main.camera.target_yaw_deg != _yaw_before
		"zones":  # done once the view is closed again, so the key is learned both ways
			_has_seen_zones = _has_seen_zones or _are_zones_open()
			return _has_seen_zones and not _are_zones_open()
		"scan":
			return _player.scanner.cooldown_left > 0.0  # a pulse starts the recharge
		"collect":
			return _collected >= ITEMS_TO_COLLECT
		"open_dock":
			return _player.build_state != Player.BuildState.NONE or _has_built
		"place":
			return not _smelters().is_empty()
		"cable":
			return _smelters().any(_is_on_pod_grid)
		"load":
			return _smelters().any(func(m: Machine) -> bool: return int(m.inputs.get("iron_ore", 0)) > 0)
		"take":  # the smelter is the only place a plate can come from
			return _player.inventory.count("iron_plate") > 0
		"pause":  # done once time runs again, so going on is learned too
			_has_paused = _has_paused or _is_paused_by_player()
			return _has_paused and not GameClock.is_paused()
	return false


## The step's own text, or what is in the way of it right now.
func _step_text() -> String:
	var row := STEPS[step]
	var building := _player.build_state
	if row.id == "turn" and not main.camera.can_rotate():
		return TURN_BLOCKED_TEXT
	if row.id == "zones" and _are_zones_open():
		return ZONES_OPEN_TEXT
	if row.id == "place" and _smelters().is_empty() and not _can_pay_for_practice():
		return REFUND_TEXT  # something else was built with the materials
	if row.id == "place" and building == Player.BuildState.PLACING and _player.placing_id != PRACTICE_BUILDING:
		return PUT_AWAY_TEXT
	if row.id == "place" and building == Player.BuildState.NONE:
		return _text_of("open_dock")
	if row.id == "place" and building == Player.BuildState.PLACING:
		return _wording(PLACING)
	if row.id == "cable":
		return _cable_text(row)
	if row.id in ["load", "take"] and building != Player.BuildState.NONE:
		return _leave_build_text()
	if row.id in ["load", "take"] and _player.screen != null:
		if not _is_smelter_panel():
			return CLOSE_PANEL_TEXT
		return _wording(LOAD_PANEL if row.id == "load" else TAKE_PANEL)
	if row.id == "pause" and _is_paused_by_player():
		return InputSetup.with_keys(PAUSED_TEXT)  # only a key pauses without the menu
	if row.id == "pause" and building != Player.BuildState.NONE:
		return _leave_build_text()
	if row.id == "pause" and ControlHints.names_pad() and _player.screen != null:
		return CLOSE_PANEL_TEXT  # there the cancel button closes the panel before it opens the pause menu
	return _wording(row)


## What the next cancel does while building.
func _leave_build_text() -> String:
	match _player.build_state:
		Player.BuildState.MENU:
			return CLOSE_DOCK_TEXT
		Player.BuildState.PLACING:
			return DROP_CABLE_TEXT if _player.cable.start != Player.NO_CELL else PUT_AWAY_TEXT
	return STOP_MODE_TEXT


func _is_smelter_panel() -> bool:
	var screen := _player.screen as MachineScreen
	return screen != null and not screen.is_gone() and screen.machine.id == PRACTICE_BUILDING


func _cable_text(row: Dictionary) -> String:
	match _player.build_state:
		Player.BuildState.MENU:
			return CABLE_PAD_MENU_TEXT if ControlHints.names_pad() else CABLE_MENU_TEXT
		Player.BuildState.PLACING:
			return _wording(CABLE_LAYING) if _player.placing_id == Buildings.CABLE else CABLE_PUT_AWAY_TEXT
	return _wording(row)


func _can_pay_for_practice() -> bool:
	return Buildings.can_afford(PRACTICE_BUILDING, _player.inventory, _player.count_sources())


func _smelters() -> Array:
	return main.world.buildings.values().filter(func(b: Building) -> bool: return b.id == PRACTICE_BUILDING)


func _is_on_pod_grid(b: Building) -> bool:
	var world: World = main.world
	return world.power.net_of(b) == world.power.net_of(world.find_building("crash_pod"))


func _text_of(id: String) -> String:
	for row in STEPS:
		if row.id == id:
			return _wording(row)
	return ""


func _wording(row: Dictionary) -> String:
	return row.get("pad_text", row.text) if ControlHints.names_pad() else row.text


func _are_zones_open() -> bool:
	return main.world.terrain_view.zone_overlay_user


func _is_paused_by_player() -> bool:
	return GameClock.is_paused() and not GameClock.is_event_paused()


func _on_item_picked_up(_by: Player, _item: String, count: int) -> void:
	_collected += count


func _finish() -> void:
	panel.queue_free()
	panel = null
	GameSession.menu_open = true
	InputSetup.set_menu_pad(true)
	card = TutorialCard.new()
	card.start_pressed.connect(leave)
	main.add_child(card)  # last in the run, so it gets every key first
