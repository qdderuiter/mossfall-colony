class_name PanelGlyph
extends Control
## A small drawn sign: a clock, a warning triangle, a power bolt, a drone, a bed or a full crate. Shapes are on a 24 px grid.

enum Shape { CLOCK, WARNING, BOLT, DRONE, BED, FULL }

const GRID := 24.0
const LINE := 2.4
const BOLT: PackedVector2Array = [Vector2(13.5, 2), Vector2(5, 13.5), Vector2(10.5, 13.5), Vector2(9.5, 22), Vector2(19, 9.8), Vector2(13, 9.8)]
const TRIANGLE: PackedVector2Array = [Vector2(12, 2.5), Vector2(22, 21), Vector2(2, 21)]

var shape := Shape.CLOCK
var color := MenuTheme.TEAL
var _has_rim := false  # a dark rim, for over the world


func _init(p_shape: Shape, side: float, p_color := MenuTheme.TEAL, has_rim := false) -> void:
	shape = p_shape
	color = p_color
	_has_rim = has_rim
	custom_minimum_size = Vector2(side, side)
	size_flags_vertical = SIZE_SHRINK_CENTER
	mouse_filter = MOUSE_FILTER_IGNORE


func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, size / GRID)
	match shape:
		Shape.CLOCK:
			if _has_rim:
				_draw_clock(StatusLamps.RIM_COLOR, LINE * 2.4)
			_draw_clock(color, LINE)
		Shape.WARNING:
			_draw_solid(TRIANGLE, true)
			draw_line(Vector2(12, 9), Vector2(12, 14.5), MenuTheme.ON_SUN, LINE, true)
			draw_circle(Vector2(12, 17.8), 1.4, MenuTheme.ON_SUN, true, -1.0, true)
		Shape.BOLT:
			_draw_solid(BOLT, _has_rim)
		Shape.DRONE:
			_draw_drone()
		Shape.BED:
			_draw_bed()
		Shape.FULL:
			_draw_full()


func _draw_clock(ink: Color, width: float) -> void:
	draw_arc(Vector2(12, 12), 9.0, 0.0, TAU, 32, ink, width, true)
	draw_polyline(PackedVector2Array([Vector2(12, 7), Vector2(12, 12), Vector2(15.4, 14)]), ink, width, true)


func _draw_solid(points: PackedVector2Array, has_rim: bool) -> void:
	if has_rim:
		var rim := points.duplicate()
		rim.append(points[0])
		rim.append(points[1])
		draw_polyline(rim, MenuTheme.ON_SUN if shape == Shape.WARNING else StatusLamps.RIM_COLOR, LINE * 1.6, true)
	draw_colored_polygon(points, color)


## A crate with its lid down, as StatusLamps draws it on a sign.
func _draw_full() -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(3)
	if _has_rim:
		box.border_color = StatusLamps.RIM_COLOR
		box.set_border_width_all(2)
		box.set_expand_margin_all(2)
	draw_style_box(box, Rect2(3.5, 4.5, 17, 17))
	draw_line(Vector2(6.5, 10), Vector2(17.5, 10), MenuTheme.TEXT, LINE, true)


func _draw_bed() -> void:
	draw_polyline(PackedVector2Array([Vector2(3, 5), Vector2(3, 20)]), color, LINE, true)
	draw_polyline(PackedVector2Array([Vector2(3, 16), Vector2(21, 16), Vector2(21, 20)]), color, LINE, true)
	draw_polyline(PackedVector2Array([Vector2(21, 16), Vector2(21, 14), Vector2(19.5, 11.5), Vector2(17, 10.5), Vector2(10.5, 10.5), Vector2(10.5, 16)]), color, LINE, true)
	draw_arc(Vector2(6.6, 11.5), 2.0, 0.0, TAU, 16, color, LINE, true)


func _draw_drone() -> void:
	for side: float in [-1.0, 1.0]:
		draw_line(Vector2(12 + side * 11, 6), Vector2(12 + side * 4, 6), color, LINE * 0.7, true)
		draw_polyline(PackedVector2Array([Vector2(12 + side * 7.5, 6), Vector2(12 + side * 7.5, 9), Vector2(12 + side * 4, 11.5)]), color, LINE * 0.7, true)
		draw_line(Vector2(12 + side * 2.5, 16), Vector2(12 + side * 2.5, 19), color, LINE * 0.7, true)
	MenuTheme.draw_gradient_box(self, Rect2(7.5, 9.5, 9, 6.5), 2.5, color, color)
