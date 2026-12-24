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
const PRACTICE_BUILDING := "crate"  # needs nothing but rock, and goes on any open ground

## In teaching order. Texts name controls as "{action}", see ControlHints.fill. `pad_text` replaces a text that
## names the mouse, or a key no pad button stands for.
const STEPS: Array[Dictionary] = [
	{"id": "move", "title": "Walk around", "text": "Move with {move}."},
	{"id": "collect", "title": "Mine some rock", "text": "Walk up to a rock, face it and hold {use} or the left mouse button.",
		"pad_text": "Walk up to a rock, face it and hold {use}."},
	{"id": "open_dock", "title": "Open the build dock", "text": "Press {build} to see what you can build."},
	{"id": "place", "title": "Place a building", "text": "{prev} and {next} switch groups. In {group}, click the {building}, or pick it with {move} and {use}.",
		"pad_text": "{prev} and {next} switch groups. In {group}, pick the {building} with {move} and press {use}."},
	{"id": "pause", "title": "Pause the world", "text": "Press {game_pause} to stop time whenever you want to think.",
		"pad_text": "Press {cancel} to open the pause menu. Time stops while it is open."},
]
const PLACING := {"text": "Click an open spot near you, or face one and press {use}. {rotate} turns the building.",
	"pad_text": "Face an open spot and press {use} to put it down. {rotate} turns the building."}
const PUT_AWAY_TEXT := "First press {cancel} to put the building away."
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
	var cost: Dictionary = Buildings.cost_of(PRACTICE_BUILDING)
	for item: String in cost:
		player.inventory.add(item, int(cost[item]))  # so the building lesson never waits for more mining
	var world: World = main.world
	world.item_picked_up.connect(_on_item_picked_up)
	world.building_placed.connect(func(_b: Building) -> void: _has_built = true)
	main.goals.paused = true  # the colony log's goals belong to a real run
	var hud: Node = main.hud
	hud.goal_overlay.visible = false
	panel = TutorialPanel.new()
	panel.goal_overlay = hud.goal_overlay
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
	var text := _step_text()
	var building: Dictionary = Buildings.def(PRACTICE_BUILDING)
	text = text.format({"group": Buildings.CATEGORY_NAMES[building.category], "building": String(building.name).to_lower()})
	return ControlHints.fill(text)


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


func _process(_delta: float) -> void:
	if _player == null or is_finished():
		return
	_walked += _player.global_position.distance_to(_last_position)
	_last_position = _player.global_position
	if _is_step_done():
		step += 1
		Sfx.trigger("goal_chime")
		if is_finished():
			_finish()
			return
	panel.show_step(self)


func _is_step_done() -> bool:
	match STEPS[step].id:
		"move":
			return _walked >= WALK_CELLS * World.TILE
		"collect":
			return _collected >= ITEMS_TO_COLLECT
		"open_dock":
			return _player.build_state != Player.BuildState.NONE or _has_built
		"place":
			return _has_built
		"pause":  # done once time runs again, so going on is learned too
			_has_paused = _has_paused or _is_paused_by_player()
			return _has_paused and not GameClock.is_paused()
	return false


## The step's own text, or what is in the way of it right now.
func _step_text() -> String:
	var row := STEPS[step]
	var building := _player.build_state
	if row.id == "place" and building == Player.BuildState.NONE:
		return _text_of("open_dock")
	if row.id == "place" and building == Player.BuildState.PLACING:
		return _wording(PLACING)
	if row.id == "pause" and _is_paused_by_player():
		return InputSetup.with_keys(PAUSED_TEXT)  # only a key pauses without the menu
	if row.id == "pause" and building != Player.BuildState.NONE:
		return PUT_AWAY_TEXT
	return _wording(row)


func _text_of(id: String) -> String:
	for row in STEPS:
		if row.id == id:
			return _wording(row)
	return ""


func _wording(row: Dictionary) -> String:
	return row.get("pad_text", row.text) if ControlHints.names_pad() else row.text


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
