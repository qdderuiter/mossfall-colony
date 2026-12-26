class_name RecipeChip
extends PanelContainer
## A queued recipe, or loaded material, as a small box with its icon and count. Coral when materials for it are missing.

const ICON := 24.0
const COUNT_FONT := 15

var _icon := MenuTheme.picture(ICON)
var _count := MenuTheme.label("", COUNT_FONT, MenuTheme.TEXT, 0, 0.3)


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", MenuTheme.flat_box(MenuTheme.BLOCK, UiSpace.RADIUS_CONTROL, UiSpace.S, UiSpace.TIGHT))
	var row := MenuTheme.stack(HBoxContainer.new(), UiSpace.TIGHT)
	row.add_child(_icon)
	row.add_child(_count)
	add_child(row)


## Makes `box` hold one chip for each of `entries` ([item, count, is short]).
static func fill(box: BoxContainer, entries: Array[Array], icons: ModelIcons) -> void:
	while box.get_child_count() < entries.size():
		box.add_child(RecipeChip.new())
	for i in box.get_child_count():
		var chip: RecipeChip = box.get_child(i)
		chip.visible = i < entries.size()
		if chip.visible:
			chip.show_entry(entries[i], icons)


func count_text() -> String:
	return _count.text


func is_short() -> bool:
	return _count.get_theme_color("font_color") == MenuTheme.CORAL


func show_entry(entry: Array, icons: ModelIcons) -> void:
	_icon.texture = icons.icon_for(entry[0])
	_count.text = str(entry[1])
	_count.add_theme_color_override("font_color", MenuTheme.CORAL if entry[2] else MenuTheme.TEXT)
