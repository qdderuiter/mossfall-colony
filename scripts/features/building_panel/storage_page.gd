class_name StoragePage
extends BuildingPage
## The page of a crate, silo or the crash pod: what is inside, then what drones do with it.

const COLUMNS := 8
const PRIORITIES: Array[String] = ["Last", "Normal", "First"]  # by Building.PRIORITY_*
const NOTHING_INSIDE := "Nothing inside"
const NOTHING_CARRIED := "Nothing to store"
const NO_MATCH := "Nothing in your bag matches"
const STORE_FIRST := "Store an item first"

var crate: StorageScreen.CRATE
var match_button := PanelButton.new("Store matching")
var store_button := PanelButton.new("Store all")
var take_button := PanelButton.new("Take all")
var rename_button: PanelButton  # null for the crash pod, which has no name
var slot_tiles: Array[ItemTile] = []
var priority_buttons: Array[PanelChoice] = []
var filter_tiles: Array[ItemTile] = []
var label_tiles: Array[ItemTile] = []
var _filter_grid := grid()
var _filter_line := _wrapping()
var _label_grid := grid()
var _filters: Array[String] = []  # what the filter tiles show, in order
var _labels: Array[String] = []  # and the label tiles


func _init(p_screen: StorageScreen) -> void:
	super(p_screen)
	crate = p_screen.crate
	var inside := add_section()
	inside.add_child(_heading("Inside (press a stack to take it)"))
	var slots := grid()
	for i in crate.storage.slots.size():
		var tile := ItemTile.new()
		bind(tile, StorageScreen.move_stack.bind(player, crate, i, true))
		slots.add_child(tile)
		slot_tiles.append(tile)
	inside.add_child(slots)
	var buttons := MenuTheme.stack(HBoxContainer.new(), UiSpace.S)
	for button: PanelButton in [bind(match_button, StorageScreen.store_matching.bind(player, crate)),
			bind(store_button, p_screen.press_key.bind("load")), bind(take_button, StorageScreen.take_all.bind(player, crate))]:
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		buttons.add_child(button)
	inside.add_child(buttons)

	var drones := add_section()
	drones.add_child(_heading("Drones fill this %s" % crate.noun()))
	var segments := MenuTheme.stack(HBoxContainer.new(), UiSpace.TIGHT)
	for priority in PRIORITIES.size():
		var button := PanelChoice.new(PRIORITIES[priority])
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		bind(button, StorageScreen.set_priority.bind(player, crate, priority))
		segments.add_child(button)
		priority_buttons.append(button)
	drones.add_child(segments)
	drones.add_child(_filter_line)
	drones.add_child(_filter_grid)
	drones.add_child(_heading("Icon on the %s" % crate.noun()))
	drones.add_child(_label_grid)


## A fixed building stays, so it has no Remove.
func footer() -> Array[PanelButton]:
	var out: Array[PanelButton] = []
	if not Buildings.is_fixed(crate.id):
		out = super()
	if crate.can_name():
		rename_button = bind(PanelButton.new("Rename", PanelButton.Kind.QUIET), player.open_name_editor.bind(crate))
		out.append(rename_button)
	return out


static func grid() -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", UiSpace.TIGHT)
	grid.add_theme_constant_override("v_separation", UiSpace.TIGHT)
	return grid


static func _wrapping() -> Label:
	var out := MenuTheme.label("", DETAIL, MenuTheme.DIM, 0, 0.3)
	out.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return out


static func _heading(text: String) -> Label:
	var out := _wrapping()
	out.text = text
	return out


## Grows `tiles` to `count` and shows that many; `pressed` gets the place of the tile.
func _size_tiles(tiles: Array[ItemTile], grid: GridContainer, count: int, pressed: Callable) -> void:
	while tiles.size() < count:
		var tile := ItemTile.new()
		bind(tile, pressed.bind(tiles.size()))
		grid.add_child(tile)
		tiles.append(tile)
	for i in tiles.size():
		tiles[i].visible = i < count


func refresh() -> void:
	var paused := BuildingScreen.PAUSED if GameClock.is_paused() else ""
	for i in slot_tiles.size():
		var stack: Variant = crate.storage.slots[i]
		slot_tiles[i].show_item(stack.id if stack != null else "", icons, int(stack.count) if stack != null else 0)
		slot_tiles[i].why = paused
	_refresh_buttons(paused)
	for i in priority_buttons.size():
		priority_buttons[i].is_on = crate.priority == i
		priority_buttons[i].why = paused
	_refresh_filters(paused)
	_refresh_labels(paused)


func _refresh_buttons(paused: String) -> void:
	var has_items := crate.used_slots() > 0
	var bag := player.inventory.stacks().filter(func(s: Variant) -> bool: return s != null)
	var held := crate.storage.stacks().filter(func(s: Variant) -> bool: return s != null).map(func(s: Dictionary) -> String: return s.id)
	var has_match := bag.any(func(s: Dictionary) -> bool: return s.id in held)
	match_button.why = paused if paused != "" else "" if has_match else NO_MATCH
	store_button.why = paused if paused != "" else "" if not bag.is_empty() else NOTHING_CARRIED
	take_button.why = paused if paused != "" else "" if has_items else NOTHING_INSIDE
	take_button.kind = PanelButton.Kind.MAIN if has_items else PanelButton.Kind.PLAIN
	store_button.kind = PanelButton.Kind.PLAIN if has_items else PanelButton.Kind.MAIN


func _refresh_filters(paused: String) -> void:
	_filters = crate.filter_choices()
	_size_tiles(filter_tiles, _filter_grid, _filters.size(), _toggle_filter)
	for i in _filters.size():
		var tile := filter_tiles[i]
		tile.show_item(_filters[i], icons)
		tile.has_mark = true
		tile.is_on = crate.filters.has(_filters[i])
		tile.why = paused
	var names := crate.filters.map(func(item: String) -> String: return Items.item_name(item).to_lower())
	if not names.is_empty():
		_filter_line.text = "Drones bring only %s" % ", ".join(names)
	elif _filters.is_empty():
		_filter_line.text = "Drones bring anything. %s to limit it" % STORE_FIRST
	else:
		_filter_line.text = "Drones bring anything. Pick up to %d items to limit it" % StorageScreen.CRATE.MAX_FILTERS


## Automatic, each item the crate can show, and no icon.
func _refresh_labels(paused: String) -> void:
	_labels = crate.label_choices()
	if not _labels.has(crate.label):
		_labels.append(crate.label)  # picked earlier, and taken out since
	_size_tiles(label_tiles, _label_grid, _labels.size(), _pick_label)
	for i in _labels.size():
		var label := _labels[i]
		var tile := label_tiles[i]
		var is_item := label != "" and label != StorageScreen.CRATE.NO_LABEL
		tile.show_item(label if is_item else "", icons, 0, "" if is_item else "Auto" if label == "" else "None")
		tile.is_on = crate.label == label
		tile.why = paused


func _toggle_filter(i: int) -> void:
	StorageScreen.toggle_filter(player, crate, _filters[i])


func _pick_label(i: int) -> void:
	StorageScreen.set_label(player, crate, _labels[i])


func state_text() -> String:
	return "%d of %d slots" % [crate.used_slots(), crate.storage.slots.size()]


## A crate or silo starts at its first slot, the top of the panel. The crash pod starts on "Take all", so that use twice
## empties it, or on "Store all" when there is nothing to take.
func first_focus(_left_view: Variant) -> PanelButton:
	if crate.id != "crash_pod":
		return top_control()
	return take_button if crate.used_slots() > 0 else store_button


func top_control() -> PanelButton:
	return slot_tiles[0]


## A tile that goes leaves the focus on the last one of its row.
func focus_after(gone: PanelButton) -> PanelButton:
	for tiles: Array[ItemTile] in [filter_tiles, label_tiles]:
		if gone in tiles:
			var left := tiles.filter(func(t: ItemTile) -> bool: return t.visible)
			return left.back() if not left.is_empty() else priority_buttons[crate.priority]
	return null
