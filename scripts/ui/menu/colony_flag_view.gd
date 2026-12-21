class_name ColonyFlagView
extends Control
## Draws the colony flag (emblem + colour pair) as a reusable UI widget (#245).

var emblem := 0:
	set(v):
		emblem = posmod(v, ColonyIdentity.EMBLEMS.size())
		queue_redraw()

var palette := 0:
	set(v):
		palette = posmod(v, ColonyIdentity.PALETTES.size())
		queue_redraw()


func _init(p_emblem := 0, p_palette := 0, p_size := Vector2(44, 30)) -> void:
	emblem = p_emblem
	palette = p_palette
	custom_minimum_size = p_size
	mouse_filter = MOUSE_FILTER_IGNORE


func set_flag(p_emblem: int, p_palette: int) -> void:
	emblem = p_emblem
	palette = p_palette


func _draw() -> void:
	ColonyIdentity.draw_flag(self, Rect2(Vector2.ZERO, size), emblem, palette)
