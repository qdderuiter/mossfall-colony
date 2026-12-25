class_name RewardMarker
extends CanvasLayer
## A flat card of item icons and counts that floats over a building while something waits there. It is drawn in screen
## space, so it keeps its size at any camera zoom. The building adds it as a child and says what waits:
## `add_child(RewardMarker.new(self, claimable_rewards))`, where the callable returns {item id -> count}.
## A count of 0 shows the icon alone.

const MAX_SLOTS := 4  # one row; with more item kinds the last slot says how many more
const ICON := 36
const COUNT_FONT := 18
const LAYER := 1  # the HUD's layer: it comes earlier in the tree, so HUD panels draw over it and photo mode hides it
const GAP_M := 0.35  # clear space between the roof and the card
const MIN_HEIGHT_M := 1.9  # for a structure that has no model

var target: Building
var items: Callable
var card := PanelContainer.new()
var row := HBoxContainer.new()
var _shown := {}


func _init(p_target: Building, p_items: Callable) -> void:
	target = p_target
	items = p_items
	name = "RewardMarker"
	layer = LAYER
	process_priority = 1  # after the camera has moved
	var style := StyleBoxFlat.new()
	style.bg_color = MenuTheme.HUD_CARD
	style.border_color = Color(MenuTheme.SUN, 0.4)
	style.set_border_width_all(1)
	style.set_corner_radius_all(UiSpace.RADIUS_HUD)
	style.content_margin_left = UiSpace.S
	style.content_margin_right = UiSpace.S
	style.content_margin_top = UiSpace.TIGHT
	style.content_margin_bottom = UiSpace.TIGHT
	card.add_theme_stylebox_override("panel", style)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE  # clicks go on to the world
	card.visible = false
	add_child(card)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", UiSpace.M)
	card.add_child(row)


func _process(_delta: float) -> void:
	var waiting: Dictionary = items.call()
	var cam := get_viewport().get_camera_3d()
	if waiting.is_empty() or cam == null:
		card.visible = false
		return
	if waiting != _shown:
		_build(waiting)
	_place(cam)


func _build(waiting: Dictionary) -> void:
	_shown = waiting.duplicate()
	for slot in row.get_children():
		row.remove_child(slot)
		slot.queue_free()
	var kinds := waiting.keys()
	var icons := kinds.size() if kinds.size() <= MAX_SLOTS else MAX_SLOTS - 1
	for i in icons:
		var slot := HBoxContainer.new()
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_theme_constant_override("separation", UiSpace.TIGHT)
		row.add_child(slot)
		var picture := TextureRect.new()
		picture.texture = StatusLamps.item_icon(kinds[i])
		picture.custom_minimum_size = Vector2(ICON, ICON)
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(picture)
		if waiting[kinds[i]] > 0:
			slot.add_child(MenuTheme.label(str(waiting[kinds[i]]), COUNT_FONT, MenuTheme.TEXT, 0, 0.6))
	if kinds.size() > icons:
		row.add_child(MenuTheme.label("+%d" % (kinds.size() - icons), COUNT_FONT, MenuTheme.TEXT, 0, 0.6))


## Over the building while any of it is on screen, kept inside the screen's edges.
func _place(cam: Camera3D) -> void:
	var ground := target.world.terrain_view.height_at_px(target.global_position)
	var base := Space.to_3d(target.global_position, ground)
	var box := StatusLamps.model_bounds(target.id, target.rot)
	var view := get_viewport().get_visible_rect().size
	var seen := Rect2()
	var first := true
	for i in 8:
		var corner := base + box.get_endpoint(i)
		if cam.is_position_behind(corner):
			continue
		var at := cam.unproject_position(corner)
		seen = Rect2(at, Vector2.ZERO) if first else seen.expand(at)
		first = false
	card.visible = not first and Rect2(Vector2.ZERO, view).intersects(seen, true)
	if not card.visible:
		return
	card.size = card.get_combined_minimum_size()
	var anchor := base + Vector3.UP * maxf(box.end.y + GAP_M, MIN_HEIGHT_M)
	var bottom := cam.unproject_position(anchor)
	card.position = (bottom - Vector2(card.size.x / 2.0, card.size.y)).clamp(Vector2.ZERO, (view - card.size).max(Vector2.ZERO))
