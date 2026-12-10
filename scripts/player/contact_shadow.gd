extends Node2D
## Soft dark pool under the colonist's feet so it stands on the ground
## instead of floating over it. Drawn behind the sprite.

const RADIUS := Vector2(19, 8)


func _draw() -> void:
	for i in 6:
		var k := 1.0 - i / 6.0
		var r := RADIUS * (0.45 + 0.55 * k)
		_ellipse(Vector2(2, 1), r, Color(0.02, 0.05, 0.04, 0.09))


func _ellipse(at: Vector2, r: Vector2, c: Color) -> void:
	var pts := PackedVector2Array()
	for k in 24:
		var a := k * TAU / 24.0
		pts.append(at + Vector2(cos(a) * r.x, sin(a) * r.y))
	draw_colored_polygon(pts, c)
