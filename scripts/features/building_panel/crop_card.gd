class_name CropCard
extends PanelButton
## One crop a garden plot's panel offers: its picture, its name and how many seeds of it the player carries.

const HEIGHT := 128.0
const ICON := 56.0
const NAME_FONT := 16
const SEEDS_FONT := 14
const FADED := 0.4  # the picture's alpha without a seed

var crop := ""  # id in Crops.CROPS
var picture: Texture2D:
	set(value):
		if value != picture:
			picture = value
			queue_redraw()
var seeds := 0:
	set(value):
		if value != seeds:
			seeds = value
			queue_redraw()


func _init(p_crop: String) -> void:
	super()
	crop = p_crop
	custom_minimum_size = Vector2(0, HEIGHT)
	size_flags_horizontal = SIZE_EXPAND_FILL


## The line under the name.
func seeds_text() -> String:
	return "No seeds" if seeds == 0 else "1 seed" if seeds == 1 else "%d seeds" % seeds


func _draw() -> void:
	var font := MenuTheme.font(0, 0.3)
	if picture != null:
		draw_texture_rect(picture, Rect2((size.x - ICON) * 0.5, UiSpace.M, ICON, ICON), false,
			Color(1, 1, 1, 1.0 if seeds > 0 else FADED))
	draw_string(font, Vector2(0, size.y - UiSpace.WIDE - UiSpace.S), Crops.CROPS[crop].name, HORIZONTAL_ALIGNMENT_CENTER,
		size.x, NAME_FONT, MenuTheme.TEXT if seeds > 0 else MenuTheme.DIM)
	draw_string(font, Vector2(0, size.y - UiSpace.M), seeds_text(), HORIZONTAL_ALIGNMENT_CENTER, size.x, SEEDS_FONT, MenuTheme.DIM)
	super()
