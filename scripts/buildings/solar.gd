extends Building
## Makes power in daylight.

const MAX_POWER := 8.0


func _on_setup() -> void:
	box_height = 10.0


func power_output() -> float:
	return MAX_POWER * GameClock.daylight() * zone_mult * Weather.solar_mult_now()


func info_text() -> String:
	var bonus := bonus_text()
	return "Solar panel: %.1f power%s" % [power_output(), "  (%s)" % bonus if bonus != "" else ""]


func _draw() -> void:
	draw_box(Color(0.45, 0.45, 0.5), 10, 40, 20)
	# tilted panel
	var glow := 0.4 + 0.6 * GameClock.daylight()
	var pts := PackedVector2Array([Vector2(-26, -40), Vector2(26, -40), Vector2(22, -14), Vector2(-22, -14)])
	draw_colored_polygon(pts, Color(0.18, 0.28, 0.55).lerp(Color(0.35, 0.55, 0.95), glow * 0.5))
	for k in 3:
		var y := -40.0 + (k + 1) * 26.0 / 4.0
		draw_line(Vector2(-25 + k, y), Vector2(25 - k, y), Color(0.6, 0.7, 0.9, 0.4), 1)
	draw_line(Vector2(0, -40), Vector2(0, -14), Color(0.6, 0.7, 0.9, 0.4), 1)
