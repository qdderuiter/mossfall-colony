class_name CreativePanel
extends CanvasLayer
## The Creative mode tools drawer (#252, F1): spawn items, skip to a time of day, a weather or a season, and
## mark every deposit. Skips only move the clock forward: weather and seasons follow from the seed and the day.
## Host-only online: a joined client can't open it and there is no request for it (see Requests), so nothing
## can desync; what the host does reaches the client through the streams.

const HOST_ONLY := "Only the host can use the creative tools"
const BAG_FULL := "Your bag is full"
const ASLEEP := "Not while the colony sleeps"
const LAYER := 2  # over the HUD, under the pause menu
const WIDTH := 300.0
const LEFT := 16.0
const LIST_H := 120.0
const FONT := 14
const PAD := UiSpace.L  # px between the panel's edge and its rows
const CHIP_RADIUS := UiSpace.RADIUS_CONTROL
const CHIP_PAD := Vector2(UiSpace.S, UiSpace.TIGHT)  # px of chip around a button's text
const CHIP_ALPHA := {"normal": 0.10, "hover": 0.22, "pressed": 0.32}  # how white each button state's chip is
const NOON := 12

var main: Node  # the run (main.gd): world, hud
var is_open := false
var _panel: GlassPanel
var _search: LineEdit
var _items: ItemList
var _count: SpinBox
var _hour: HSlider
var _hour_label: Label
var _weather: OptionButton
var _season_row: HBoxContainer
var _season: OptionButton
var _status: Label


func _ready() -> void:
	layer = LAYER
	_build_ui()
	_panel.visible = false


func _exit_tree() -> void:
	if is_open:
		close()


## Creative runs only, and never on a joined client.
func is_available() -> bool:
	return GameRules.is_creative(GameSession.rules) and not main.world.mirror_mode


func toggle() -> void:
	if is_open:
		close()
	elif is_available():
		is_open = true
		_panel.visible = true
		_season_row.visible = GameSettings.seasons
		_status.text = ""
		_count.max_value = Inventory.STACK_MAX
	elif GameRules.is_creative(GameSession.rules):
		main.hud.show_message(HOST_ONLY)


func close() -> void:
	if _owns_focus():
		get_viewport().gui_release_focus()
		GameSession.typing = false
	is_open = false
	_panel.visible = false


## Adds exactly `amount` of `item` to this screen's colonist, or nothing when it does not all fit.
func spawn_item(item: String, amount: int) -> bool:
	if not is_available() or not Items.ITEMS.has(item) or amount <= 0:
		return false
	var bag: Inventory = main.hud.players[0].inventory
	var left := bag.add(item, amount)
	if left > 0:
		bag.remove(item, amount - left)
		_say(BAG_FULL)
		return false
	_say("Added %d %s" % [amount, Items.ITEMS[item].name])
	return true


## Skips to the next time the clock reads `hour` (0..24).
func set_time(hour: float) -> bool:
	return _skip_to(GameClock.next_hours_at(hour))


## Skips to when weather event `id` (a Weather.EVENTS key) is next in full swing.
func set_weather(id: String) -> bool:
	var hours := Weather.next_full_hour(Weather.world_seed, id, GameClock.absolute_hours())
	if hours < 0.0 and is_available():  # e.g. a dust storm at 0x storm frequency, the Creative preset
		_say("%s is not on the way in this world" % Weather.EVENTS[id].name)
	return _skip_to(hours)


## Skips to the next calm sky.
func clear_weather() -> bool:
	return _skip_to(Weather.next_calm_hour(Weather.world_seed, GameClock.absolute_hours()))


## Skips whole days to season `index` of Seasons.SEASONS, keeping the time of day; stays put when it is that season.
func set_season(index: int) -> bool:
	var day := GameClock.day_number()
	var ahead := 0
	while Seasons.index_at(day + ahead) != index:
		ahead += 1
	return _skip_to(GameClock.absolute_hours() + ahead * Weather.HOURS_PER_DAY)


## Marks every mineral deposit on the map as found.
func reveal_map() -> bool:
	if not is_available():
		return false
	var world: World = main.world
	var cells := Scanner.deposits_in_range(world, world.gen.spawn_cell, world.gen.grid * 2)
	cells.reverse()  # the deposit list shows the newest marks first: end with the nearest
	for cell: Vector2i in cells:
		world.prospected[cell] = world.gen.deposits[cell].type
	_say("Marked %d deposits on the world map" % cells.size())
	return true


func _skip_to(hours: float) -> bool:
	if not is_available() or hours < 0.0:
		return false
	if GameClock.is_asleep():  # NightSleep would put the clock back to its own wake time
		_say(ASLEEP)
		return false
	GameClock.jump_to_hours(hours)
	_say(GameClock.clock_text())
	return true


func _input(event: InputEvent) -> void:
	_leave_field_on_outside_click(event)
	if GameSession.menu_open or (GameSession.typing and not _owns_focus()):
		return
	if event.is_action_pressed("creative_tools") or (is_open and event.is_action_pressed("p1_cancel")):
		if is_open or GameRules.is_creative(GameSession.rules):
			toggle()
			get_viewport().set_input_as_handled()


## A click on the world hands the keys back to the game; Godot keeps a text field focused until told otherwise.
func _leave_field_on_outside_click(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed and _owns_focus() and not _panel.get_global_rect().has_point(click.position):
		get_viewport().gui_release_focus()


func _process(_delta: float) -> void:
	if is_open and (GameSession.menu_open or GameSession.map_open or not is_available()):
		close()


func _say(text: String) -> void:
	_status.text = text


func _owns_focus() -> bool:
	var focused := get_viewport().gui_get_focus_owner()
	return focused != null and _panel.is_ancestor_of(focused)


func _give_selected() -> void:
	var picked := _items.get_selected_items()
	if picked.is_empty():
		_say("Pick an item first")
		return
	spawn_item(str(_items.get_item_metadata(picked[0])), int(_count.value))


func _fill_items(filter: String) -> void:
	_items.clear()
	for id: String in Items.ITEMS:
		var item_name: String = Items.ITEMS[id].name
		if filter == "" or item_name.containsn(filter):
			_items.set_item_metadata(_items.add_item(item_name), id)
	if _items.item_count > 0:
		_items.select(0)


func _build_ui() -> void:
	var root := Control.new()
	root.theme = make_theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_panel = GlassPanel.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_panel.offset_left = LEFT
	_panel.custom_minimum_size.x = WIDTH
	root.add_child(_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", UiSpace.M)
	_panel.add_child(column)
	column.add_child(MenuTheme.label("CREATIVE TOOLS", 18, MenuTheme.SUN, 3, 0.4))

	_search = LineEdit.new()
	_search.placeholder_text = "Search items"
	_search.text_changed.connect(_fill_items)
	_search.text_submitted.connect(func(_text: String) -> void: _give_selected())
	_track_typing(_search)
	column.add_child(_search)
	_items = ItemList.new()
	_items.custom_minimum_size.y = LIST_H
	_items.focus_mode = Control.FOCUS_NONE
	column.add_child(_items)
	var give := _row(column)
	_count = SpinBox.new()
	_count.min_value = 1
	_count.max_value = Inventory.STACK_MAX
	_count.value = Inventory.STACK_MAX
	_track_typing(_count.get_line_edit())
	give.add_child(_count)
	_button(give, "Add to bag", _give_selected)

	var time := _row(column)
	_hour_label = MenuTheme.label("", FONT, MenuTheme.TEXT, 1)
	time.add_child(_hour_label)
	_hour = HSlider.new()
	_hour.max_value = 23
	_hour.focus_mode = Control.FOCUS_NONE
	_hour.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hour.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hour.value_changed.connect(func(v: float) -> void: _hour_label.text = "%02d:00" % int(v))
	_hour.value = NOON
	_hour_label.text = "%02d:00" % NOON
	time.add_child(_hour)
	_button(time, "Set time", func() -> void: set_time(_hour.value))

	var weather := _row(column)
	_weather = _options(weather)
	for id: String in Weather.EVENTS:
		_weather.add_item(Weather.EVENTS[id].name)
		_weather.set_item_metadata(_weather.item_count - 1, id)
	_button(weather, "Skip to", func() -> void: set_weather(str(_weather.get_selected_metadata())))
	_button(column, "Clear weather", clear_weather)

	_season_row = _row(column)
	_season = _options(_season_row)
	for season: Dictionary in Seasons.SEASONS:
		_season.add_item(season.name)
	_button(_season_row, "Skip to", func() -> void: set_season(_season.selected))

	_button(column, "Reveal map", reveal_map)
	_status = MenuTheme.label("", FONT, MenuTheme.DIM, 1)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_status)
	var hint := MenuTheme.label(InputSetup.with_keys("{creative_tools} closes · skips only go forward"), 12, MenuTheme.DIM, 1)
	column.add_child(hint)
	_fill_items("")


## The menu theme at HUD size, with chips behind the buttons (the menu's own buttons draw themselves).
static func make_theme() -> Theme:
	var theme := MenuTheme.make()
	theme.default_font_size = FONT
	theme.set_font_size("font_size", "Button", FONT)
	for state: String in CHIP_ALPHA:
		var chip := StyleBoxFlat.new()
		chip.bg_color = Color(1, 1, 1, CHIP_ALPHA[state])
		chip.set_corner_radius_all(CHIP_RADIUS)
		chip.content_margin_left = CHIP_PAD.x
		chip.content_margin_right = CHIP_PAD.x
		chip.content_margin_top = CHIP_PAD.y
		chip.content_margin_bottom = CHIP_PAD.y
		theme.set_stylebox(state, "Button", chip)
	var margins := StyleBoxEmpty.new()
	margins.set_content_margin_all(PAD)
	theme.set_stylebox("panel", "PanelContainer", margins)
	return theme


## Keeps the game's letter keys quiet while `field` has the cursor.
func _track_typing(field: LineEdit) -> void:
	field.focus_entered.connect(func() -> void: GameSession.typing = true)
	field.focus_exited.connect(func() -> void: GameSession.typing = false)


static func _row(parent: Container) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UiSpace.S)
	parent.add_child(row)
	return row


static func _options(parent: Container) -> OptionButton:
	var options := OptionButton.new()
	options.focus_mode = Control.FOCUS_NONE
	options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(options)
	return options


static func _button(parent: Container, text: String, pressed: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE  # Space is the use key
	button.pressed.connect(pressed)
	parent.add_child(button)
