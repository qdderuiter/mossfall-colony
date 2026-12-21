class_name ColonyIdentity
## Colony name, flag emblem and colour palette definitions, validation, and rendering helpers (#245).

const DEFAULT_NAME := "New Horizon"
const MIN_NAME_LEN := 1
const MAX_NAME_LEN := 20

const NAMES: Array[String] = [
	"New Horizon",
	"Aurora Outpost",
	"Solstice Vale",
	"Cinder Reach",
	"Vesper Landing",
	"Red Mesa",
	"Halcyon Drift",
	"Driftwood Point",
	"Amber Ridge",
	"Meridian Base",
	"Cobalt Creek",
	"Saffron Steppe",
	"Starfall Basin",
	"Copper Hollow",
	"Quiet Beacon",
	"Hearthstone",
]

const EMBLEMS: Array[String] = [
	"sun",
	"star",
	"crescent",
	"mountain",
	"leaf",
	"wave",
	"hex",
	"diamond",
	"compass",
	"gear",
	"anchor",
	"flame",
]

const EMBLEM_LABELS: Array[String] = [
	"Sun",
	"Star",
	"Crescent",
	"Mountain",
	"Leaf",
	"Wave",
	"Hex",
	"Diamond",
	"Compass",
	"Gear",
	"Anchor",
	"Flame",
]

const PALETTES: Array[Dictionary] = [
	{"id": "horizon", "name": "Horizon", "primary": Color(0.14, 0.19, 0.34), "secondary": Color(0.98, 0.72, 0.28)},
	{"id": "oasis", "name": "Oasis", "primary": Color(0.08, 0.38, 0.42), "secondary": Color(0.95, 0.89, 0.72)},
	{"id": "ember", "name": "Ember", "primary": Color(0.58, 0.19, 0.16), "secondary": Color(0.98, 0.86, 0.62)},
	{"id": "moss", "name": "Moss", "primary": Color(0.20, 0.36, 0.22), "secondary": Color(0.86, 0.94, 0.62)},
	{"id": "dusk", "name": "Dusk", "primary": Color(0.24, 0.18, 0.38), "secondary": Color(0.92, 0.68, 0.95)},
	{"id": "solar", "name": "Solar", "primary": Color(0.12, 0.28, 0.56), "secondary": Color(1.00, 0.84, 0.22)},
]


## True when the trimmed name is between MIN_NAME_LEN and MAX_NAME_LEN characters.
static func is_valid_name(raw: String) -> bool:
	var n := raw.strip_edges().length()
	return n >= MIN_NAME_LEN and n <= MAX_NAME_LEN


## Trims whitespace, caps to MAX_NAME_LEN, and returns `fallback` when empty.
static func sanitize_name(raw: String, fallback: String = DEFAULT_NAME) -> String:
	var clean := raw.strip_edges().left(MAX_NAME_LEN)
	return clean if clean.length() >= MIN_NAME_LEN else fallback


## Deterministic suggestion from NAMES indexed modulo its length.
static func suggest_name(index: int) -> String:
	return NAMES[posmod(index, NAMES.size())]


static func default_data() -> Dictionary:
	return {"name": DEFAULT_NAME, "emblem": 0, "palette": 0}


static func palette_at(index: int) -> Dictionary:
	return PALETTES[posmod(index, PALETTES.size())]


static func emblem_id(index: int) -> String:
	return EMBLEMS[posmod(index, EMBLEMS.size())]


static func emblem_label(index: int) -> String:
	return EMBLEM_LABELS[posmod(index, EMBLEM_LABELS.size())]


## Sanitizes raw saved colony name / flag data with defaults for legacy saves.
static func normalize(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return default_data()
	var d: Dictionary = raw
	var c_name := sanitize_name(str(d.get("name", "")), DEFAULT_NAME)
	var emblem := posmod(int(d.get("emblem", 0)), EMBLEMS.size())
	var palette := posmod(int(d.get("palette", 0)), PALETTES.size())
	return {"name": c_name, "emblem": emblem, "palette": palette}


## Draws the colony flag inside `rect` on any CanvasItem (menus, pause card, save slots).
static func draw_flag(canvas: CanvasItem, rect: Rect2, emblem_idx: int, palette_idx: int) -> void:
	var pal := palette_at(palette_idx)
	var bg: Color = pal["primary"]
	var fg: Color = pal["secondary"]
	canvas.draw_rect(rect, bg, true)
	# Subtle top/bottom trim bars for readability.
	var stripe_h := maxf(2.0, rect.size.y * 0.12)
	canvas.draw_rect(Rect2(rect.position, Vector2(rect.size.x, stripe_h)), Color(fg, 0.9), true)
	canvas.draw_rect(Rect2(Vector2(rect.position.x, rect.end.y - stripe_h), Vector2(rect.size.x, stripe_h)), Color(fg, 0.9), true)
	var c := rect.get_center()
	var r := minf(rect.size.x, rect.size.y - stripe_h * 2.0) * 0.36
	_draw_emblem(canvas, c, r, emblem_id(emblem_idx), bg, fg)
	canvas.draw_rect(rect, Color(fg, 0.55), false, 1.0)


static func _draw_emblem(canvas: CanvasItem, c: Vector2, r: float, id: String, bg: Color, fg: Color) -> void:
	var lw := maxf(1.5, r * 0.24)
	match id:
		"sun":
			canvas.draw_circle(c, r * 0.52, fg)
			for i in 8:
				var a := i * TAU / 8.0
				var dir := Vector2(cos(a), sin(a))
				canvas.draw_line(c + dir * (r * 0.68), c + dir * r, fg, lw, true)
		"star":
			var pts := PackedVector2Array()
			for i in 10:
				var a := -PI * 0.5 + i * TAU / 10.0
				var rad := r if i % 2 == 0 else r * 0.44
				pts.append(c + Vector2(cos(a), sin(a)) * rad)
			canvas.draw_colored_polygon(pts, fg)
		"crescent":
			canvas.draw_circle(c, r * 0.85, fg)
			canvas.draw_circle(c + Vector2(r * 0.34, -r * 0.18), r * 0.68, bg)
		"mountain":
			var back := PackedVector2Array([
				c + Vector2(-r, r * 0.72),
				c + Vector2(-r * 0.2, -r * 0.55),
				c + Vector2(r * 0.55, r * 0.72),
			])
			var front := PackedVector2Array([
				c + Vector2(-r * 0.25, r * 0.72),
				c + Vector2(r * 0.35, -r * 0.82),
				c + Vector2(r, r * 0.72),
			])
			canvas.draw_colored_polygon(back, Color(fg, 0.62))
			canvas.draw_colored_polygon(front, fg)
		"leaf":
			var leaf := PackedVector2Array([
				c + Vector2(0, -r * 0.92),
				c + Vector2(r * 0.62, -r * 0.15),
				c + Vector2(r * 0.42, r * 0.58),
				c + Vector2(0, r * 0.86),
				c + Vector2(-r * 0.42, r * 0.58),
				c + Vector2(-r * 0.62, -r * 0.15),
			])
			canvas.draw_colored_polygon(leaf, fg)
			canvas.draw_line(c + Vector2(0, -r * 0.62), c + Vector2(0, r * 0.78), bg, maxf(1.2, lw * 0.65), true)
		"wave":
			for row in [-0.36, 0.05, 0.46]:
				var pts := PackedVector2Array()
				for i in 13:
					var t := float(i) / 12.0
					var x := c.x + lerpf(-r, r, t)
					var y := c.y + r * float(row) + sin(t * TAU) * r * 0.18
					pts.append(Vector2(x, y))
				canvas.draw_polyline(pts, fg, lw, true)
		"hex":
			var pts := PackedVector2Array()
			for i in 6:
				var a := -PI * 0.5 + i * TAU / 6.0
				pts.append(c + Vector2(cos(a), sin(a)) * r * 0.88)
			canvas.draw_colored_polygon(pts, fg)
			var inner := PackedVector2Array()
			for i in 6:
				var a := -PI * 0.5 + i * TAU / 6.0
				inner.append(c + Vector2(cos(a), sin(a)) * r * 0.42)
			canvas.draw_colored_polygon(inner, bg)
		"diamond":
			var pts := PackedVector2Array([
				c + Vector2(0, -r),
				c + Vector2(r * 0.78, 0),
				c + Vector2(0, r),
				c + Vector2(-r * 0.78, 0),
			])
			canvas.draw_colored_polygon(pts, fg)
		"compass":
			canvas.draw_arc(c, r * 0.78, 0.0, TAU, 24, fg, lw, true)
			var needle := PackedVector2Array([
				c + Vector2(0, -r * 0.96),
				c + Vector2(r * 0.28, 0),
				c + Vector2(0, r * 0.96),
				c + Vector2(-r * 0.28, 0),
			])
			canvas.draw_colored_polygon(needle, fg)
		"gear":
			canvas.draw_circle(c, r * 0.62, fg)
			for i in 6:
				var a := i * TAU / 6.0
				var dir := Vector2(cos(a), sin(a))
				canvas.draw_line(c + dir * (r * 0.5), c + dir * r * 0.94, fg, lw * 1.35, true)
			canvas.draw_circle(c, r * 0.28, bg)
		"anchor":
			canvas.draw_line(c + Vector2(0, -r * 0.72), c + Vector2(0, r * 0.72), fg, lw, true)
			canvas.draw_line(c + Vector2(-r * 0.42, -r * 0.34), c + Vector2(r * 0.42, -r * 0.34), fg, lw, true)
			canvas.draw_arc(c + Vector2(0, r * 0.14), r * 0.58, 0.15 * PI, 0.85 * PI, 16, fg, lw, true)
			canvas.draw_circle(c + Vector2(0, -r * 0.74), r * 0.22, fg)
		_:  # flame
			var outer := PackedVector2Array([
				c + Vector2(0, -r * 0.96),
				c + Vector2(r * 0.62, -r * 0.05),
				c + Vector2(r * 0.48, r * 0.68),
				c + Vector2(0, r * 0.92),
				c + Vector2(-r * 0.48, r * 0.68),
				c + Vector2(-r * 0.62, -r * 0.05),
			])
			canvas.draw_colored_polygon(outer, fg)
			var inner := PackedVector2Array([
				c + Vector2(0, -r * 0.25),
				c + Vector2(r * 0.24, r * 0.28),
				c + Vector2(0, r * 0.62),
				c + Vector2(-r * 0.24, r * 0.28),
			])
			canvas.draw_colored_polygon(inner, bg)


## Generates an ImageTexture for the 3D banner prop (safe in headless and rendered modes).
static func make_flag_texture(emblem_idx: int, palette_idx: int, width := 128, height := 192) -> ImageTexture:
	var pal := palette_at(palette_idx)
	var bg: Color = pal["primary"]
	var fg: Color = pal["secondary"]
	var img := Image.create(width, height, false, Image.FORMAT_RGBA8)
	img.fill(bg)
	var stripe := maxi(8, int(height * 0.08))
	img.fill_rect(Rect2i(0, 0, width, stripe), fg)
	img.fill_rect(Rect2i(0, height - stripe, width, stripe), fg)
	var border := 4
	img.fill_rect(Rect2i(0, 0, border, height), fg)
	img.fill_rect(Rect2i(width - border, 0, border, height), fg)
	var cx := width * 0.5
	var cy := height * 0.46
	var r := minf(width, height - stripe * 2) * 0.32
	var eid := emblem_id(emblem_idx)
	for y in range(stripe, height - stripe):
		for x in range(border, width - border):
			var dx := (float(x) + 0.5 - cx) / r
			var dy := (float(y) + 0.5 - cy) / r
			if _emblem_hit(eid, dx, dy):
				img.set_pixel(x, y, fg)
	return ImageTexture.create_from_image(img)


static func _emblem_hit(id: String, dx: float, dy: float) -> bool:
	var dist := sqrt(dx * dx + dy * dy)
	match id:
		"sun":
			if dist <= 0.48:
				return true
			if dist >= 0.62 and dist <= 0.98:
				var a := fposmod(atan2(dy, dx), TAU / 8.0)
				return minf(a, TAU / 8.0 - a) < 0.14
			return false
		"star":
			var a := atan2(dy, dx) + PI * 0.5
			var s := absf(fposmod(a, TAU / 5.0) - TAU / 10.0) / (TAU / 10.0)
			return dist <= lerpf(0.42, 0.98, s)
		"crescent":
			var hole := sqrt((dx - 0.34) * (dx - 0.34) + (dy + 0.16) * (dy + 0.16))
			return dist <= 0.85 and hole >= 0.66
		"mountain":
			var left_peak := dy <= 0.72 and dy >= absf(dx + 0.25) * 1.45 - 0.55
			var right_peak := dy <= 0.72 and dy >= absf(dx - 0.32) * 1.65 - 0.82
			return left_peak or right_peak
		"leaf":
			if dy < -0.92 or dy > 0.86:
				return false
			var w := sin((dy + 0.92) / 1.78 * PI) * 0.62
			return absf(dx) <= w and not (absf(dx) < 0.08 and dy > -0.6 and dy < 0.75)
		"wave":
			for row in [-0.36, 0.06, 0.48]:
				var target_y: float = float(row) + sin(dx * PI) * 0.16
				if absf(dx) <= 0.95 and absf(dy - target_y) <= 0.10:
					return true
			return false
		"hex":
			var hx := absf(dx)
			var hy := absf(dy)
			var outer := maxf(hx, hx * 0.5 + hy * 0.866) <= 0.84
			var inner := maxf(hx, hx * 0.5 + hy * 0.866) <= 0.40
			return outer and not inner
		"diamond":
			return absf(dx) * 1.25 + absf(dy) <= 0.96
		"compass":
			var ring := dist >= 0.62 and dist <= 0.80
			var needle := absf(dx) * 3.0 + absf(dy) <= 0.95
			return ring or needle
		"gear":
			if dist <= 0.26:
				return false
			if dist <= 0.60:
				return true
			if dist <= 0.94:
				var a := fposmod(atan2(dy, dx), TAU / 6.0)
				return minf(a, TAU / 6.0 - a) < 0.22
			return false
		"anchor":
			var shaft := absf(dx) <= 0.11 and dy >= -0.70 and dy <= 0.70
			var bar := absf(dy + 0.34) <= 0.10 and absf(dx) <= 0.44
			var ring := Vector2(dx, dy + 0.74).length() <= 0.22
			var hook_d := Vector2(dx, dy - 0.14).length()
			var hook := dy >= 0.14 and hook_d >= 0.44 and hook_d <= 0.64
			return shaft or bar or ring or hook
		_:  # flame
			if dy < -0.95 or dy > 0.90:
				return false
			var w := (1.0 - (dy + 0.95) / 1.85) * 0.82
			if dy > 0.25:
				w = sqrt(maxf(0.0, 1.0 - pow((dy - 0.25) / 0.65, 2.0))) * 0.56
			var inner := dy > -0.15 and dy < 0.62 and absf(dx) < 0.22 * (1.0 - absf(dy - 0.30) / 0.45)
			return absf(dx) <= w and not inner
