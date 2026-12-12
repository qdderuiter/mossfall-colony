class_name BadgeIcon
extends Control
## A small planet badge for panel titles and stat rows. The ring turns slowly.

const TURN_SECONDS := 6.0  # one ring turn
const PADDING := 8.0  # room for the ring

var tint := MenuTheme.SUN
var radius := MenuTheme.BADGE_RADIUS * 0.7
var _angle := 0.0


func _init(p_tint := MenuTheme.SUN, p_radius := MenuTheme.BADGE_RADIUS * 0.7) -> void:
	tint = p_tint
	radius = p_radius
	custom_minimum_size = Vector2.ONE * (radius * 2.0 + PADDING * 2.0)
	mouse_filter = MOUSE_FILTER_IGNORE
	size_flags_vertical = SIZE_SHRINK_CENTER


func _process(delta: float) -> void:
	_angle = fmod(_angle + TAU * delta / TURN_SECONDS, TAU)
	queue_redraw()


func _draw() -> void:
	MenuTheme.draw_badge(self, size * 0.5, radius, tint, _angle, 0.0)
