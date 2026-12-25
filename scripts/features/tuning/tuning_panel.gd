class_name TuningPanel
extends CanvasLayer
## The developer's side drawer for Tuning (#996), F2, debug builds only. The game keeps running behind it. Off in co-op,
## for the host and for a client, where the shipped numbers apply.

const TOGGLE_KEY := KEY_F2
const OFF_IN_COOP := "Tuning is off in co-op"
const LAYER := 2  # over the HUD, under the pause menu
const WIDTH := 300.0
const MARGIN := float(UiSpace.L)
const FONT := 14

var main: Node  # the run (main.gd): world, hud
var is_open := false
var search: LineEdit
var sliders := {}  # setting key -> HSlider
var values := {}  # setting key -> the Label with its value
var names := {}  # setting key -> the Label with its name
var resets := {}  # setting key -> Button
var rows := {}  # setting key -> the row's Control
var headers := {}  # group -> the Button that folds it
var footer: Label
var _panel: GlassPanel
var _folded := {}  # group -> true


## The panel under `parent`, or null in a release build.
static func attach(parent: Node, debug_build := OS.is_debug_build()) -> TuningPanel:
	if not debug_build:
		return null
	var panel := TuningPanel.new()
	panel.name = "TuningPanel"
	panel.main = parent
	parent.add_child(panel)
	return panel


func _ready() -> void:
	layer = LAYER
	_build_ui()
	_panel.visible = false


func _exit_tree() -> void:
	if is_open:
		close()
	Tuning.set_active(true)


func is_online() -> bool:
	return main.world.mirror_mode or GameClock.is_shared_online() \
			or not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer)


func toggle() -> void:
	if is_open:
		close()
	elif is_online():
		main.hud.show_message(OFF_IN_COOP)
	else:
		is_open = true
		_panel.visible = true
		refresh()


func close() -> void:
	if _owns_focus():
		get_viewport().gui_release_focus()
		GameSession.typing = false
	is_open = false
	_panel.visible = false


func fold(group: String) -> void:
	_folded[group] = not _folded.get(group, false)
	refresh()


## Shows the values, the highlights and what the search and the folded groups leave in view.
func refresh() -> void:
	var filter := search.text
	for key: String in Tuning.SETTINGS:
		var row: Dictionary = Tuning.SETTINGS[key]
		var changed := Tuning.is_changed(key)
		(sliders[key] as HSlider).set_value_no_signal(Tuning.num(key))
		(values[key] as Label).text = String.num(Tuning.num(key), 1).trim_suffix(".0")
		for label: Label in [names[key], values[key]]:
			label.add_theme_color_override("font_color", MenuTheme.SUN if changed else MenuTheme.TEXT)
		(resets[key] as Button).visible = changed
		var found: bool = filter == "" or String(row.name).containsn(filter)
		(rows[key] as Control).visible = found and (filter != "" or not _folded.get(row.group, false))
	for group: String in headers:
		(headers[group] as Button).text = "%s %s" % ["▸" if _folded.get(group, false) else "▾", group]
	footer.text = "%d changed" % Tuning.changed_count()


func _set_value(key: String, value: float) -> void:
	Tuning.set_value(key, value)
	refresh()


func _reset(key: String) -> void:
	Tuning.reset(key)
	refresh()


func reset_all() -> void:
	Tuning.reset_all()
	refresh()


func export_values() -> void:
	var error := Tuning.export_values()
	main.hud.show_message("Tuning exported" if error == OK else "Tuning export failed: %s" % error_string(error))


func _input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed and _owns_focus() and not _panel.get_global_rect().has_point(click.position):
		get_viewport().gui_release_focus()  # a click on the world hands the keys back to the game
	if GameSession.menu_open or (GameSession.typing and not _owns_focus()):
		return
	var key := event as InputEventKey
	var toggled := key != null and key.pressed and not key.echo and key.keycode == TOGGLE_KEY
	if toggled or (is_open and event.is_action_pressed("p1_cancel")):
		toggle()
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	var online := is_online()
	Tuning.set_active(not online)
	if is_open and (online or GameSession.menu_open or GameSession.map_open or GameSession.photo_open):
		close()


func _owns_focus() -> bool:
	var focused := get_viewport().gui_get_focus_owner()
	return focused != null and _panel.is_ancestor_of(focused)


func _build_ui() -> void:
	var root := Control.new()
	root.theme = CreativePanel.make_theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_panel = GlassPanel.new()
	_panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	_panel.offset_left = -WIDTH - MARGIN
	_panel.offset_right = -MARGIN
	_panel.offset_top = MARGIN
	_panel.offset_bottom = -MARGIN
	root.add_child(_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", UiSpace.S)
	_panel.add_child(column)
	column.add_child(MenuTheme.label("Tuning", 18, MenuTheme.SUN, 3, 0.4))
	column.add_child(MenuTheme.label("F2 closes", 12, MenuTheme.DIM, 1))
	search = LineEdit.new()
	search.placeholder_text = "Search settings"
	search.text_changed.connect(func(_text: String) -> void: refresh())
	search.focus_entered.connect(func() -> void: GameSession.typing = true)
	search.focus_exited.connect(func() -> void: GameSession.typing = false)
	column.add_child(search)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", UiSpace.S)
	scroll.add_child(list)
	for group: String in Tuning.GROUPS:
		var header := _button(list, group, fold.bind(group))
		header.alignment = HORIZONTAL_ALIGNMENT_LEFT
		headers[group] = header
		for key: String in Tuning.SETTINGS:
			if Tuning.SETTINGS[key].group == group:
				_add_row(list, key)

	footer = MenuTheme.label("", FONT, MenuTheme.DIM, 1)
	column.add_child(footer)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", UiSpace.S)
	column.add_child(buttons)
	_button(buttons, "Reset all", reset_all)
	_button(buttons, "Export", export_values)


func _add_row(list: Container, key: String) -> void:
	var setting: Dictionary = Tuning.SETTINGS[key]
	var row := VBoxContainer.new()
	list.add_child(row)
	rows[key] = row
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", UiSpace.S)
	row.add_child(top)
	var title := MenuTheme.label(setting.name, FONT, MenuTheme.TEXT, 1)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	names[key] = title
	values[key] = MenuTheme.label("", FONT, MenuTheme.TEXT, 1)
	top.add_child(values[key])
	resets[key] = _button(top, "Reset", _reset.bind(key))
	var slider := HSlider.new()
	slider.min_value = setting.min
	slider.max_value = setting.max
	slider.step = setting.step
	slider.focus_mode = Control.FOCUS_NONE
	slider.scrollable = false  # the wheel scrolls the list
	slider.value_changed.connect(func(value: float) -> void: _set_value(key, value))
	row.add_child(slider)
	sliders[key] = slider


static func _button(parent: Container, text: String, pressed: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE  # Space is the use key
	button.pressed.connect(pressed)
	parent.add_child(button)
	return button
