class_name HelpPanel
extends CenterContainer
## The H help screen (#840): three short groups of player 1's keys. What a building can do is shown on walking up to it,
## so it is left out here.

## [heading, [[key placeholders of `InputSetup.with_keys`], what they do]]
const GROUPS := [
	["BASICS", [[["{up}", "{left}", "{down}", "{right}"], "Move"], [["{slow}"], "Walk slowly"], [["{use}"], "Mine, collect, use"], [["{build}"], "Build"], [["{cancel}"], "Back / menu"]]],
	["LOOK", [[["{camera_rotate_left}", "{camera_rotate_right}"], "Turn camera"], [["Wheel"], "Zoom"], [["{toggle_world_map}"], "Map"], [["{toggle_zones}"], "Zones"], [["{toggle_names}"], "Names"], [["{toggle_goal}"], "Goal"], [["{toggle_stats}"], "Stats"], [["{toggle_recipe_book}"], "Recipes"]]],
	["SHORTCUTS", [[["Shift", "drag"], "Copy an area"], [["{copy}"], "Copy one building"], [["{paste_layout}"], "Paste"], [["{undo}"], "Undo"], [["{scan}"], "Scanner"], [["{game_pause}"], "Pause"], [["Ctrl", "1-3"], "Speed"]]],
]
const FOOTER := "Walk up to a building to see what it can do.     {toggle_help}  close"
const KEY_COLUMN := 132.0  # wide enough for the four movement keys
const KEY_CAP := 26.0

var _shown := ""  # the `text()` the panel was built from; a rebind changes it


## Every line of the screen with the keys bound now, as plain text.
static func text() -> String:
	var lines: PackedStringArray = []
	for group: Array in GROUPS:
		lines.append(group[0])
		for entry: Array in group[1]:
			lines.append("%s  %s" % [" ".join(PackedStringArray(entry[0])), entry[1]])
	lines.append(FOOTER)
	return InputSetup.with_keys("\n".join(lines))


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	refresh()


## Rebuilds the screen when a key it names was bound to another.
func refresh() -> void:
	var now := text()
	if now == _shown:
		return
	_shown = now
	for child in get_children():
		child.queue_free()
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box(Color(0.06, 0.09, 0.13, 0.94), UiSpace.RADIUS_PANEL, UiSpace.L))
	add_child(panel)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", UiSpace.M)
	panel.add_child(page)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", UiSpace.L + UiSpace.M)
	page.add_child(columns)
	for group: Array in GROUPS:
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", UiSpace.S)
		columns.add_child(column)
		column.add_child(MenuTheme.label(group[0], 14, MenuTheme.SUN))
		for entry: Array in group[1]:
			column.add_child(_row(entry[0], entry[1]))
	page.add_child(HSeparator.new())
	page.add_child(MenuTheme.label(InputSetup.with_keys(FOOTER), 15, MenuTheme.DIM, 0))


func _row(keys: Array, what: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	var caps := HBoxContainer.new()
	caps.custom_minimum_size.x = KEY_COLUMN
	caps.add_theme_constant_override("separation", UiSpace.TIGHT)
	for key: String in keys:
		var cap := MenuTheme.label(InputSetup.with_keys(key), 14, MenuTheme.TEXT, 0)
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cap.custom_minimum_size.x = KEY_CAP
		cap.add_theme_stylebox_override("normal", _box(Color(0.16, 0.22, 0.3), UiSpace.RADIUS_CONTROL, UiSpace.TIGHT + 2))
		caps.add_child(cap)
	row.add_child(caps)
	row.add_child(MenuTheme.label(what, 16, MenuTheme.TEXT, 0))
	return row


func _box(color: Color, radius: int, margin: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(margin)
	return box
