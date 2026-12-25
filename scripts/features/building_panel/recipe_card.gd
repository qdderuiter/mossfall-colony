class_name RecipeCard
extends PanelButton
## One recipe on the recipe screen of a machine: its icon and name, a white outline while its details show below, and
## a badge with how many are queued, or a small triangle while the machine makes it without a queue.

const HEIGHT := 76.0
const ICON := 44.0
const NAME_FONT := 14
const BADGE_FONT := 12
const BADGE_RADIUS := 9.0
const OUTLINE_WIDTH := 1.5

var recipe := ""
var icon_texture: Texture2D:
	set(value):
		if value != icon_texture:
			icon_texture = value
			queue_redraw()
var look := []:  # [selected, badge, coral badge]; the badge is "" for none and "play" for the triangle
	set(value):
		if value != look:
			look = value
			queue_redraw()


func _init(p_recipe: String) -> void:
	super()
	recipe = p_recipe
	custom_minimum_size = Vector2(0, HEIGHT)
	size_flags_horizontal = SIZE_EXPAND_FILL


func _draw() -> void:
	var font := MenuTheme.font(0, 0.3)
	if icon_texture != null:
		draw_texture_rect(icon_texture, Rect2((size.x - ICON) * 0.5, UiSpace.TIGHT, ICON, ICON), false)
	draw_string(font, Vector2(UiSpace.TIGHT, size.y - UiSpace.M), Recipes.recipe_name(recipe), HORIZONTAL_ALIGNMENT_CENTER,
		size.x - 2.0 * UiSpace.TIGHT, NAME_FONT, MenuTheme.TEXT)
	if look.is_empty():
		return
	if look[0]:
		MenuTheme.draw_rounded_outline(self, Rect2(Vector2.ZERO, size), _radius(), MenuTheme.TEXT, OUTLINE_WIDTH)
	var badge: String = look[1]
	if badge != "":
		_draw_badge(font, badge, MenuTheme.CORAL if look[2] else MenuTheme.TEAL)
	super()


func _draw_badge(font: Font, badge: String, fill: Color) -> void:
	var is_play := badge == "play"
	var text_width := 0.0 if is_play else font.get_string_size(badge, HORIZONTAL_ALIGNMENT_LEFT, -1, BADGE_FONT).x
	var width := maxf(2.0 * BADGE_RADIUS, text_width + UiSpace.S)
	var box := Rect2(size.x - width - UiSpace.TIGHT, UiSpace.TIGHT, width, 2.0 * BADGE_RADIUS)
	MenuTheme.draw_gradient_box(self, box, BADGE_RADIUS, fill, fill)
	if is_play:
		var c := box.get_center()
		draw_colored_polygon(PackedVector2Array([c + Vector2(-3, -4.5), c + Vector2(5, 0), c + Vector2(-3, 4.5)]), MenuTheme.INDIGO)
		return
	draw_string(font, Vector2(box.position.x, box.get_center().y + BADGE_FONT * 0.36), badge, HORIZONTAL_ALIGNMENT_CENTER,
		width, BADGE_FONT, MenuTheme.INDIGO)
