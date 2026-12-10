class_name AstronautArt
## Draws the placeholder colonist at any size, matching the in-game look
## (see Player._draw). Used for character previews in the menus.

static func draw(ci: CanvasItem, origin: Vector2, scale: float, suit: Color, accent: Color, facing := Vector2.DOWN, bob := 0.0) -> void:
	var base := origin + Vector2(0, bob)
	ci.draw_set_transform(origin + Vector2(0, 2 * scale), 0, Vector2(scale, scale * 0.4))
	ci.draw_circle(Vector2.ZERO, 16, Color(0, 0, 0, 0.35))
	ci.draw_set_transform(base, 0, Vector2(scale, scale))
	if facing != Vector2.DOWN:
		ci.draw_rect(Rect2(-9 - facing.x * 6, -34, 18, 22), accent.darkened(0.3))
	ci.draw_rect(Rect2(-11, -30, 22, 26), suit)
	ci.draw_rect(Rect2(-11, -8, 9, 8), suit.darkened(0.25))
	ci.draw_rect(Rect2(2, -8, 9, 8), suit.darkened(0.25))
	ci.draw_circle(Vector2(0, -40), 13, suit)
	if facing != Vector2.UP:
		var visor := Vector2(facing.x * 4, -40) * scale
		ci.draw_set_transform(base + visor, 0, Vector2(1.0 - abs(facing.x) * 0.35, 0.7) * scale)
		ci.draw_circle(Vector2.ZERO, 9, accent)
		ci.draw_circle(Vector2(-3, -3), 3, Color(1, 1, 1, 0.6))
		ci.draw_set_transform(base, 0, Vector2(scale, scale))
	ci.draw_circle(Vector2(0, -20), 4, accent)
	ci.draw_set_transform(Vector2.ZERO)
