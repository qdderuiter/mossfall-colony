class_name HelpPanel
extends CenterContainer
## The H help screen (#840, #1131): groups of player 1's keys, each title above its key caps. What a building can do
## is shown on walking up to it, so it is left out here.

## Columns, left to right, of [heading, rows]. A row holds one or two [key placeholders of `InputSetup.with_keys`, title].
const COLUMNS := [
	[["BASICS", [
		[[["{up}", "{left}", "{down}", "{right}"], "Move"]],
		[[["{slow}"], "Walk slowly"]],
		[[["{use}"], "Mine, collect, use"]],
		[[["{build}"], "Build"]],
		[[["{cancel}"], "Back / menu"]],
	]]],
	[["LOOK", [
		[[["{camera_rotate_left}", "{camera_rotate_right}"], "Turn camera"]],
		[[["Wheel"], "Zoom"]],
	]], ["INFO", [
		[[["{toggle_goal}"], "Goal"], [["{toggle_recipe_book}"], "Recipes"]],
		[[["{toggle_stats}"], "Stats"], [["{toggle_names}"], "Names"]],
		[[["{toggle_world_map}"], "Map"], [["{toggle_zones}"], "Zones"]],
		[[["{toggle_bottlenecks}"], "Bottlenecks"]],
	]]],
	[["SHORTCUTS", [
		[[["Shift", "drag"], "Copy an area"]],
		[[["{copy}"], "Copy one building"]],
		[[["{paste_layout}"], "Paste"], [["{undo}"], "Undo"]],
		[[["{scan}"], "Scanner"], [["{game_pause}"], "Pause"]],
		[[["Ctrl", "1-3"], "Speed"]],
	]]],
]
const FOOTER := "close  {toggle_help}"
const KEY_CAP := 26.0

var _shown := ""  # the `text()` the panel was built from; a rebind changes it


## Every line of the screen with the keys bound now, as plain text.
static func text() -> String:
	var lines: PackedStringArray = []
	for column: Array in COLUMNS:
		for group: Array in column:
			lines.append(group[0])
			for row: Array in group[1]:
				for entry: Array in row:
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
	var frame := _box(Color(0.06, 0.09, 0.13, 0.94), UiSpace.RADIUS_PANEL, UiSpace.L)
	frame.content_margin_left = UiSpace.XL
	frame.content_margin_right = UiSpace.XL
	panel.add_theme_stylebox_override("panel", frame)
	add_child(panel)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", UiSpace.M)
	panel.add_child(page)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", UiSpace.XXL)
	page.add_child(columns)
	for groups: Array in COLUMNS:
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", UiSpace.L + UiSpace.M)
		columns.add_child(column)
		for group: Array in groups:
			column.add_child(_group(group[0], group[1]))
	page.add_child(HSeparator.new())
	var footer := MenuTheme.label(InputSetup.with_keys(FOOTER), 15, MenuTheme.DIM, 0)
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	page.add_child(footer)


## A heading over its rows. Rows of two that follow each other share a grid, so their second entries line up.
func _group(heading: String, rows: Array) -> VBoxContainer:
	var group := VBoxContainer.new()
	group.add_theme_constant_override("separation", UiSpace.M)
	group.add_child(MenuTheme.label(heading, 16, MenuTheme.SUN))
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", UiSpace.L)
	group.add_child(list)
	var grid: GridContainer
	for row: Array in rows:
		if row.size() == 1:
			grid = null
			list.add_child(_entry(row[0][0], row[0][1]))
			continue
		if grid == null:
			grid = GridContainer.new()
			grid.columns = 2
			grid.add_theme_constant_override("h_separation", UiSpace.L)
			grid.add_theme_constant_override("v_separation", UiSpace.L)
			list.add_child(grid)
		for entry: Array in row:
			grid.add_child(_entry(entry[0], entry[1]))
	return group


func _entry(keys: Array, title: String) -> VBoxContainer:
	var entry := VBoxContainer.new()
	entry.add_theme_constant_override("separation", UiSpace.S)
	entry.add_child(MenuTheme.label(title, 16, MenuTheme.TEXT, 0))
	var caps := HBoxContainer.new()
	caps.add_theme_constant_override("separation", UiSpace.TIGHT)
	for key: String in keys:
		var cap := MenuTheme.label(InputSetup.with_keys(key), 14, MenuTheme.TEXT, 0)
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cap.custom_minimum_size.x = KEY_CAP
		cap.add_theme_stylebox_override("normal", _box(Color(0.16, 0.22, 0.3), UiSpace.RADIUS_CONTROL, UiSpace.TIGHT + 2))
		caps.add_child(cap)
	entry.add_child(caps)
	return entry


func _box(color: Color, radius: int, margin: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(margin)
	return box
