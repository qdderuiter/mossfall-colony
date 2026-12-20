class_name Smelter
extends Machine
## Heat recipes: ore into plates, wire, glass and bars. The load key loads inputs, use collects goods.

const GLOW_FLICKER_RATE := 10.0  # radians per second of the furnace mouth's flicker


func _draw() -> void:
	draw_box(Buildings.def(id).color, box_height, 48, 30)
	# chimney and furnace mouth
	draw_rect(Rect2(10, -78, 10, 26), Color(0.3, 0.28, 0.32))
	var glow := Color(1.0, 0.55, 0.2) if working() else Color(0.25, 0.2, 0.2)
	if working():
		glow = glow.lightened(0.15 * sin(GameClock.anim_time * GLOW_FLICKER_RATE))
	draw_rect(Rect2(-10, -8, 20, 14), glow)
