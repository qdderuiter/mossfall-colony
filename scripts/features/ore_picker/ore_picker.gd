class_name OrePicker
extends GlassPanel
## The list a player picks the scanner's mineral from (#1009), in the middle of the screen. OreScreen has the keys; this
## panel draws it and takes the mouse, the arrow keys and the d-pad.

## This panel's row in the HUD: see PANEL_SHAPE in hud.gd.
const HUD_PANEL := {
	"name": "OrePicker", "when": "player", "order": 1660, "takes": "set_player", "gets": {"icons": "ModelIcons"},
}
const WIDTH := 540.0
const TITLE := "SCAN FOR"
const TITLE_SIZE := 28
const NAME_SIZE := 19
const NOTE_SIZE := 13
const HINT_SIZE := 14
const ICON := 40.0
const CELL_H := 56.0
const CHECK := 18.0
const PAD_STEPS := {JOY_BUTTON_DPAD_UP: Vector2i.UP, JOY_BUTTON_DPAD_DOWN: Vector2i.DOWN,
	JOY_BUTTON_DPAD_LEFT: Vector2i.LEFT, JOY_BUTTON_DPAD_RIGHT: Vector2i.RIGHT}
const KEY_STEPS := {KEY_UP: Vector2i.UP, KEY_DOWN: Vector2i.DOWN, KEY_LEFT: Vector2i.LEFT, KEY_RIGHT: Vector2i.RIGHT}


## One choice: an icon, a name, a note under it and a check mark while it is the current one.
class Cell extends PanelChoice:
	var mark := Control.new()

	func _init(title: String, note: String, icon: Texture2D) -> void:
		super()
		custom_minimum_size = Vector2(0, CELL_H)
		size_flags_horizontal = SIZE_EXPAND_FILL
		var row := MenuTheme.stack(HBoxContainer.new(), UiSpace.M)
		row.set_anchors_preset(PRESET_FULL_RECT)
		row.offset_left = UiSpace.M
		row.offset_right = -UiSpace.M
		if icon != null:
			var picture := MenuTheme.picture(ICON)
			picture.texture = icon
			row.add_child(picture)
		var words := MenuTheme.stack(VBoxContainer.new(), 0)
		words.size_flags_horizontal = SIZE_EXPAND_FILL
		words.alignment = BoxContainer.ALIGNMENT_CENTER
		words.add_child(MenuTheme.label(title, NAME_SIZE, MenuTheme.TEXT, 1, 0.4))
		if note != "":
			words.add_child(MenuTheme.label(note, NOTE_SIZE, MenuTheme.DIM, 0))
		row.add_child(words)
		mark.custom_minimum_size = Vector2(CHECK, CHECK)
		mark.size_flags_vertical = SIZE_SHRINK_CENTER
		mark.mouse_filter = MOUSE_FILTER_IGNORE
		mark.draw.connect(func() -> void:
			mark.draw_polyline(PackedVector2Array([Vector2(2, CHECK * 0.55), Vector2(CHECK * 0.4, CHECK - 3), Vector2(CHECK - 2, 3)]), MenuTheme.TEAL, 3.0, true))
		row.add_child(mark)
		add_child(row)


var player: Player
var icons: ModelIcons  # set by the HUD
var cells: Array[Cell] = []  # one for each of the screen's `options`
var close_button := PanelButton.new("Close")
var _screen: OreScreen
var _frame := MenuTheme.stack(VBoxContainer.new(), UiSpace.S)
var _hints := MenuTheme.stack(HBoxContainer.new(), UiSpace.TIGHT)
var _hints_shown := ""


func _init() -> void:
	super()
	theme = MenuTheme.make()
	visible = false
	mouse_filter = MOUSE_FILTER_STOP
	custom_minimum_size.x = WIDTH
	close_button.chosen.connect(func() -> void: _screen.close())
	close_button.pointed_at.connect(func() -> void: _screen.focus = cells.size())
	add_child(_frame)


func set_player(p: Player) -> void:
	player = p


func _process(delta: float) -> void:
	super(delta)
	var screen := player.screen as OreScreen
	visible = screen != null and not GameSession.menu_open and not GameSession.map_open
	if screen == null:
		_screen = null
		return
	if screen != _screen:
		_build(screen)
	_refresh()


## Arrow keys and the d-pad move too; WASD and the stick reach the screen as the player's own keys. Taken here, before
## the d-pad opens the log or the map behind the list.
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or _screen == null or not event.is_pressed():
		return
	var step := Vector2i.ZERO
	var key := event as InputEventKey
	var button := event as InputEventJoypadButton
	if key != null and player.controls_index() == 1:
		step = KEY_STEPS.get(key.keycode, Vector2i.ZERO)
	elif button != null and _is_own_pad(button.device):
		step = PAD_STEPS.get(button.button_index, Vector2i.ZERO)
	if step != Vector2i.ZERO:
		_screen.move(step)
		get_viewport().set_input_as_handled()


func _is_own_pad(device: int) -> bool:
	return InputMap.action_get_events("p%d_use" % player.controls_index()).any(func(e: InputEvent) -> bool:
		return e is InputEventJoypadButton and e.device == device)


func _build(screen: OreScreen) -> void:
	_screen = screen
	_hints_shown = ""
	for kept: Control in [_hints, close_button]:  # their row goes with the old list
		if kept.get_parent() != null:
			kept.get_parent().remove_child(kept)
	for old: Node in _frame.get_children():
		_frame.remove_child(old)
		old.queue_free()
	cells.clear()
	_frame.add_child(MenuTheme.title_row(TITLE, TITLE_SIZE))
	_frame.add_child(_cell(0, "Automatic", "Points to the nearest mineral you have not seen", null))
	var grid := GridContainer.new()
	grid.columns = OreScreen.COLUMNS
	grid.add_theme_constant_override("h_separation", UiSpace.S)
	grid.add_theme_constant_override("v_separation", UiSpace.S)
	for i in range(1, screen.options.size()):
		var type := screen.options[i]
		var item: String = Items.DEPOSITS[type].item
		var note := "" if player.world.seen_items.has(item) else "Not found yet"
		grid.add_child(_cell(i, OreScreen.ore_name(type), note, icons.icon_for(item)))
	_frame.add_child(grid)
	var foot := MenuTheme.stack(HBoxContainer.new(), UiSpace.M)
	_hints.size_flags_horizontal = SIZE_EXPAND_FILL
	foot.add_child(_hints)
	foot.add_child(close_button)
	_frame.add_child(foot)


func _cell(index: int, title: String, note: String, icon: Texture2D) -> Cell:
	var cell := Cell.new(title, note, icon)
	cell.pointed_at.connect(func() -> void: _screen.focus = index)
	cell.chosen.connect(func() -> void: _screen.choose(index))
	cells.append(cell)
	return cell


## The footer names the keys, or the buttons of the pad in use.
func _show_hints() -> void:
	var text := ControlHints.fill("{up}|{left}|{down}|{right}|{use}") if not ControlHints.names_pad() \
			else ControlHints.fill("{up}|{use}")
	if text == _hints_shown:
		return
	_hints_shown = text
	for old: Node in _hints.get_children():
		old.queue_free()
	var names := text.split("|")
	for i in names.size() - 1:
		_hints.add_child(MenuTheme.key_cap(names[i], HINT_SIZE))
	_hints.add_child(MenuTheme.label("move", HINT_SIZE, MenuTheme.DIM, 1))
	var use := MenuTheme.key_cap(names[-1], HINT_SIZE)
	_hints.add_child(use)
	_hints.add_child(MenuTheme.label("choose", HINT_SIZE, MenuTheme.DIM, 1))


func _refresh() -> void:
	_show_hints()
	for i in cells.size():
		var chosen := _screen.options[i] == player.scanner.choice
		cells[i].is_on = chosen
		cells[i].mark.visible = chosen
		cells[i].is_focused = _screen.focus == i
	close_button.is_focused = _screen.focus == cells.size()
	var view := get_viewport_rect().size
	size = get_combined_minimum_size()
	var fit := minf(1.0, view.y / size.y)
	scale = Vector2(fit, fit)
	position = Vector2(_column_centre(view.x), view.y * 0.5) - size * fit * 0.5


## The middle of the screen, or of this player's share of it when several play on this machine.
func _column_centre(view_width: float) -> float:
	var here: Array[Node] = get_tree().get_nodes_in_group("players").filter(func(p: Player) -> bool:
		return not p.remote and (p.world == null or p.world.requests == null or p.world.requests.is_own(p)))
	var at := maxi(0, here.find(player))
	return view_width * (at + 0.5) / maxi(1, here.size())
