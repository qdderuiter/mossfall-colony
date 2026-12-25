class_name ItemTile
extends PanelChoice
## A square of a storage panel: a stack or an item to pick, as its icon with a count, or a short word.

const SIDE := 52.0
const ICON := 36.0
const COUNT_FONT := 14
const WORD_FONT := 13
const MARK_RADIUS := 8.0

var item := ""  # "" for an empty slot or a word
var count := 0:  # 0 draws none
	set(value):
		if value != count:
			count = value
			queue_redraw()
var has_mark := false:  # a tick while it is on
	set(value):
		if value != has_mark:
			has_mark = value
			queue_redraw()
var _icon: Texture2D


func _init() -> void:
	super()
	custom_minimum_size = Vector2(SIDE, SIDE)
	add_theme_font_size_override("font_size", WORD_FONT)


func show_item(p_item: String, icons: ModelIcons, p_count := 0, word := "") -> void:
	item = p_item
	count = p_count
	text = word
	tooltip_text = Items.item_name(item) if item != "" else ""
	var picture: Texture2D = icons.icon_for(item) if item != "" else null
	if picture != _icon:
		_icon = picture
		queue_redraw()


func _draw() -> void:
	if _icon != null:
		draw_texture_rect(_icon, Rect2((size - Vector2(ICON, ICON)) * 0.5, Vector2(ICON, ICON)), false)
	if count > 0:
		var font := MenuTheme.font(0, 0.6)
		var at := Vector2(0, size.y - UiSpace.TIGHT)
		draw_string_outline(font, at, str(count), HORIZONTAL_ALIGNMENT_RIGHT, size.x - UiSpace.TIGHT, COUNT_FONT, UiSpace.TIGHT, MenuTheme.INDIGO)
		draw_string(font, at, str(count), HORIZONTAL_ALIGNMENT_RIGHT, size.x - UiSpace.TIGHT, COUNT_FONT, MenuTheme.TEXT)
	if has_mark and is_on:
		var centre := Vector2(size.x - MARK_RADIUS - 2.0, MARK_RADIUS + 2.0)
		draw_circle(centre, MARK_RADIUS, MenuTheme.TEAL, true, -1.0, true)
		draw_polyline(PackedVector2Array([centre + Vector2(-4, 0), centre + Vector2(-1, 3), centre + Vector2(4, -3)]), MenuTheme.INDIGO, 2.0, true)
	super()
