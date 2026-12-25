class_name ColonyArt
## Draws the little colony scene used on save postcards and the pause menu card: a sky that follows
## the time of day, the curve of the planet's horizon, a dome per 5 buildings and a dot per settler.

const HORIZON := 0.62  # horizon height as a fraction of the picture
const CURVE := 0.2  # how far the horizon drops at the sides, as a fraction of the height
const DOME_EVERY := 5  # buildings per dome
const MAX_DOMES := 6
const MAX_SETTLERS := 8
const GROUND_TOP := Color(0.36, 0.5, 0.3)  # leaf green rim of the ground
const GROUND_BOTTOM := Color(0.1, 0.2, 0.2)
const CORNER: float = UiSpace.RADIUS_CONTROL
const STAR_COUNT := 14
const HORIZON_STEPS := 24


## Y of the horizon at `x` (0..1 across the picture), as a fraction of the height.
static func horizon_at(x: float) -> float:
	var d := (x - 0.5) * 2.0
	return HORIZON + CURVE * d * d


## Paints the scene inside `r`.
static func draw(ci: CanvasItem, r: Rect2, minutes: int, buildings: int, settlers: int) -> void:
	var sky := MenuTheme.sky(minutes)
	MenuTheme.draw_gradient_box(ci, r, CORNER, sky[0], sky[1])
	var night := MenuTheme.nightness(minutes)
	if night > 0.05:
		for i in STAR_COUNT:
			var p := r.position + Vector2(fposmod(float(i) * 0.6180339 + 0.13, 1.0) * r.size.x, fposmod(float(i) * 0.3819 + 0.07, 1.0) * r.size.y * 0.5)
			ci.draw_circle(p, 0.9 + float(i % 3) * 0.3, Color(1, 0.95, 0.85, 0.8 * night))
	# Ground: the area under the curved horizon, following the rounded corners at the bottom.
	var pts := PackedVector2Array()
	for i in HORIZON_STEPS + 1:
		var x := float(i) / float(HORIZON_STEPS)
		pts.append(Vector2(r.position.x + x * r.size.x, r.position.y + horizon_at(x) * r.size.y))
	var base := MenuTheme.rounded_points(r, CORNER)
	for p in base:
		if p.y > pts[0].y and p.y > pts[pts.size() - 1].y and p.y >= r.end.y - CORNER:
			pts.append(p)
	var ground := PackedColorArray()
	for p in pts:
		ground.append(GROUND_TOP.lerp(GROUND_BOTTOM, clampf((p.y - r.position.y) / r.size.y - HORIZON, 0.0, 0.4) / 0.4))
	ci.draw_polygon(pts, ground)
	# A rim of atmosphere light on the horizon.
	ci.draw_polyline(pts.slice(0, HORIZON_STEPS + 1), Color(sky[1], 0.9), 1.5, true)
	var domes := mini(buildings / DOME_EVERY, MAX_DOMES)
	for i in domes:
		var x := (float(i) + 1.0) / float(MAX_DOMES + 1)
		var radius := r.size.y * (0.1 + 0.025 * float(i % 3))
		var c := Vector2(r.position.x + x * r.size.x, r.position.y + horizon_at(x) * r.size.y + 2.0)
		_dome(ci, c, radius, sky[1], night)
	for i in mini(settlers, MAX_SETTLERS):
		var x := 0.12 + 0.76 * fposmod(float(i) * 0.37 + 0.05, 1.0)
		var p := Vector2(r.position.x + x * r.size.x, r.position.y + (horizon_at(x) + 0.12 + 0.03 * float(i % 3)) * r.size.y)
		ci.draw_circle(p, 1.8, MenuTheme.TEXT)


static func _dome(ci: CanvasItem, c: Vector2, radius: float, glow: Color, night: float) -> void:
	var pts := PackedVector2Array()
	for i in 13:
		var a := PI + PI * float(i) / 12.0
		pts.append(c + Vector2(cos(a), sin(a)) * radius)
	ci.draw_colored_polygon(pts, Color(0.08, 0.1, 0.16))
	ci.draw_polyline(pts, Color(glow.lightened(0.3), 0.9), 1.2, true)
	var lit := Color(MenuTheme.SUN, 0.35 + 0.65 * night)
	ci.draw_circle(c + Vector2(0, -radius * 0.35), maxf(radius * 0.14, 1.2), lit)
