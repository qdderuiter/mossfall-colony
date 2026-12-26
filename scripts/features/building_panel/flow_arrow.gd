class_name FlowArrow
extends Control
## The arrow from what a machine takes to what it makes. It fills with amber while the running batch gets done.

const SIZE := Vector2(74, 16)
const HEAD_AT := 0.78  # where the head starts, along the arrow
const SHAFT := 0.25  # the shaft's top edge; its bottom edge lies as far from the other side

var ratio := 0.0:
	set(value):
		if value != ratio:
			ratio = value
			queue_redraw()


func _init() -> void:
	custom_minimum_size = SIZE
	size_flags_vertical = SIZE_SHRINK_CENTER
	mouse_filter = MOUSE_FILTER_IGNORE


func _draw() -> void:
	var outline := PackedVector2Array([Vector2(0, SHAFT), Vector2(HEAD_AT, SHAFT), Vector2(HEAD_AT, 0), Vector2(1, 0.5),
		Vector2(HEAD_AT, 1), Vector2(HEAD_AT, 1.0 - SHAFT), Vector2(0, 1.0 - SHAFT)])
	outline = Transform2D(0.0, size, 0.0, Vector2.ZERO) * outline
	draw_colored_polygon(outline, MenuTheme.BUTTON)
	var done := size.x * ratio
	if done < 1.0:
		return
	var part := PackedVector2Array([Vector2.ZERO, Vector2(done, 0), Vector2(done, size.y), Vector2(0, size.y)])
	for filled in Geometry2D.intersect_polygons(outline, part):
		draw_colored_polygon(filled, MenuTheme.SUN)
