class_name TopBar
extends Control
## The HUD's top-centre glass pill: day and time, and the power made / used with a battery bar.
## Numbers turn coral when power is short. Sunrise-orbit style, see MenuTheme. Drawn by hand.
## Each viewport that holds a HUD gets its own pill at its own top centre.

const TOP := 10.0  # px from the top edge
const HEIGHT := 38.0
const PAD := 16.0
const SECTION_GAP := 14.0  # space either side of a divider
const BAR_W := 96.0
const BAR_H := 8.0
const SUN_R := 6.0  # the little sun before the clock
const SUN_RAYS := 8
const FONT_MAIN := 18
const FONT_SMALL := 12
const LOW_BATTERY := 0.2  # the bar turns coral below this share
const BATTERY_STEP := 0.1 / BAR_W  # the bar is redrawn when its fill moved a tenth of a pixel
const BOLT: PackedVector2Array = [Vector2(2, -8), Vector2(-5, 2), Vector2(-1, 2), Vector2(-3, 9), Vector2(5, -2), Vector2(1, -2)]
const WARN_TRIANGLE: PackedVector2Array = [Vector2(0, -6.5), Vector2(6.5, 5.5), Vector2(-6.5, 5.5)]
const COL_BG := Color(0.06, 0.07, 0.16, 0.9)

var grid: PowerGrid  # set by the HUD; null hides the power section
var focus: Building  # the building under the cursor; its network is shown instead of the total
var companion_width := 0.0  # extra width (gap + forecast chip) centred together with TopBar
var _font := MenuTheme.font(1, 0.25)
var _model := {}
var _lay := {}


## Everything the pill shows, as plain values (so tests can check it without drawing).
## `grid` may be null; `minutes` is the minute of the day.
static func make_model(day: int, minutes: int, grid: PowerGrid, focus: Building = null) -> Dictionary:
	var m := {
		"day_text": "Day %d" % day,
		"season_text": Seasons.chip_text(day) if Seasons.enabled() else "",
		"time_text": "%02d:%02d" % [minutes / 60, minutes % 60],
		"has_power": grid != null,
		"short": false,
		"power_shape": "bolt",
		"made": 0,
		"used": 0,
		"has_battery": false,
		"battery_low": false,
		"battery_shape": "bar",
		"battery_k": 0.0,
		"stored": 0,
		"capacity": 0,
		"solar": 1.0,
		"unlinked": 0,
		"unlinked_icon": false,
	}
	if grid != null:
		# The network under the cursor if it has a source, else the colony total.
		var net := grid.net_of(focus) if focus != null and not grid.legacy_shared_grid else null
		var src = net if net != null and net.linked else grid
		m.short = src.ratio < 0.99
		m.power_shape = "bolt_slash" if m.short else "bolt"
		m.made = roundi(src.supply)
		m.used = roundi(src.demand)
		m.has_battery = src.capacity > 0.0
		m.battery_k = clampf(src.stored / src.capacity, 0.0, 1.0) if src.capacity > 0.0 else 0.0
		m.battery_low = m.has_battery and (m.short or m.battery_k < LOW_BATTERY)
		m.battery_shape = "warning_bar" if m.battery_low else "bar"
		m.stored = roundi(src.stored)
		m.capacity = roundi(src.capacity)
		m.unlinked = grid.unlinked
		m.unlinked_icon = grid.unlinked > 0
		m.solar = Weather.solar_mult_now()
	return m


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # no buttons remain, so clicks pass through to the world
	get_viewport().size_changed.connect(queue_redraw)  # text is rasterised for the new UI scale


func _process(_delta: float) -> void:
	var now := make_model(GameClock.day_number(), GameClock.minutes_of_day(), grid, focus)
	now.battery_k = snappedf(now.battery_k, BATTERY_STEP)
	if now != _model:
		_model = now
		_measure()
		queue_redraw()
	var view := get_viewport_rect().size
	position = Vector2((view.x - (size.x + companion_width)) * 0.5, TOP)


## Lays the sections out left to right: fills `_lay` and this control's size.
func _measure() -> void:
	var m := _model
	var x := PAD
	_lay.clear()
	_lay.sun = Vector2(x + SUN_R, HEIGHT * 0.5)
	x += SUN_R * 2.0 + 8.0
	_lay.day_x = x
	x += _font.get_string_size(m.day_text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_MAIN).x + 8.0
	_lay.time_x = x
	x += _font.get_string_size(m.time_text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_MAIN).x
	if m.season_text != "":
		x += 10.0
		_lay.season_x = x
		x += _font.get_string_size(m.season_text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SMALL).x
	if m.has_power:
		x += SECTION_GAP
		_lay.div1 = x
		x += SECTION_GAP
		_lay.bolt = Vector2(x + 6.0, HEIGHT * 0.5)
		x += 18.0
		_lay.power_x = x
		_lay.power_text = "%d / %d" % [m.made, m.used]
		x += _font.get_string_size(_lay.power_text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_MAIN).x
		if m.has_battery:
			x += 12.0
			if m.battery_low:
				_lay.batt_warn = Vector2(x + 6.5, HEIGHT * 0.5)
				x += 17.0
			_lay.bar_x = x
			x += BAR_W + 8.0
			_lay.batt_x = x
			_lay.batt_text = "%d / %d" % [m.stored, m.capacity]
			x += _font.get_string_size(_lay.batt_text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SMALL).x
		if m.solar < 0.99:
			x += 10.0
			_lay.solar_x = x
			_lay.solar_text = "Sun %d%%" % roundi(m.solar * 100.0)
			x += _font.get_string_size(_lay.solar_text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SMALL).x
		if m.unlinked > 0:
			x += 10.0
			_lay.unlinked_icon = Vector2(x + 6.0, HEIGHT * 0.5)
			x += 16.0
			_lay.unlinked_x = x
			_lay.unlinked_text = "%d unlinked" % m.unlinked
			x += _font.get_string_size(_lay.unlinked_text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SMALL).x
	size = Vector2(x + PAD, HEIGHT)


func _draw() -> void:
	if _model.is_empty():
		return
	var m := _model
	var r := Rect2(Vector2.ZERO, size)
	var short: bool = m.short
	var accent := MenuTheme.CORAL if short else MenuTheme.TEAL
	MenuTheme.draw_gradient_bar(self, r.grow(2.0), Color(0, 0, 0, 0.25), Color(0, 0, 0, 0.25))
	MenuTheme.draw_gradient_bar(self, r, COL_BG, Color(MenuTheme.DEEP, 0.92))
	MenuTheme.draw_rounded_outline(self, r, HEIGHT * 0.5, Color(MenuTheme.CORAL if short else MenuTheme.SUN, 0.45), 1.0)
	var base := HEIGHT * 0.5 + FONT_MAIN * 0.35
	_draw_sun(_lay.sun)
	draw_string(_font, Vector2(_lay.day_x, base), m.day_text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_MAIN, MenuTheme.SUN)
	draw_string(_font, Vector2(_lay.time_x, base), m.time_text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_MAIN, MenuTheme.TEXT)
	if m.season_text != "":
		draw_string(_font, Vector2(_lay.season_x, HEIGHT * 0.5 + FONT_SMALL * 0.35), m.season_text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SMALL, MenuTheme.TEAL)
	if not m.has_power:
		return
	_draw_divider(_lay.div1)
	var bolt := PackedVector2Array()
	for p in BOLT:
		bolt.append(p + _lay.bolt)
	draw_colored_polygon(bolt, accent)
	if m.power_shape == "bolt_slash":
		var slash_a: Vector2 = _lay.bolt + Vector2(-7.0, -7.0)
		var slash_b: Vector2 = _lay.bolt + Vector2(7.0, 7.0)
		draw_line(slash_a, slash_b, COL_BG, 3.8, true)
		draw_line(slash_a, slash_b, MenuTheme.CORAL, 1.8, true)
	draw_string(_font, Vector2(_lay.power_x, base), _lay.power_text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_MAIN, MenuTheme.CORAL if short else MenuTheme.TEXT)
	if m.has_battery:
		if m.battery_low:
			_draw_warning_triangle(_lay.batt_warn, MenuTheme.CORAL)
		var bar := Rect2(_lay.bar_x, (HEIGHT - BAR_H) * 0.5, BAR_W, BAR_H)
		MenuTheme.draw_gradient_bar(self, bar, Color(1, 1, 1, 0.14), Color(1, 1, 1, 0.14))
		var fill_col := MenuTheme.CORAL if m.battery_low else MenuTheme.TEAL
		if m.battery_k > 0.0:
			var fill := Rect2(bar.position, Vector2(maxf(BAR_H, BAR_W * m.battery_k), BAR_H))
			MenuTheme.draw_gradient_bar(self, fill, fill_col.darkened(0.2), fill_col)
		draw_string(_font, Vector2(_lay.batt_x, HEIGHT * 0.5 + FONT_SMALL * 0.35), _lay.batt_text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SMALL, MenuTheme.DIM)
	if m.solar < 0.99:
		draw_string(_font, Vector2(_lay.solar_x, HEIGHT * 0.5 + FONT_SMALL * 0.35), _lay.solar_text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SMALL, MenuTheme.GOLD)
	if m.unlinked > 0:
		_draw_broken_link(_lay.unlinked_icon, MenuTheme.CORAL)
		draw_string(_font, Vector2(_lay.unlinked_x, HEIGHT * 0.5 + FONT_SMALL * 0.35), _lay.unlinked_text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SMALL, MenuTheme.CORAL)


func _draw_warning_triangle(c: Vector2, col: Color) -> void:
	var tri := PackedVector2Array()
	for p in WARN_TRIANGLE:
		tri.append(p + c)
	draw_colored_polygon(tri, col)
	draw_line(c + Vector2(0.0, -2.5), c + Vector2(0.0, 1.5), COL_BG, 1.8, true)
	draw_circle(c + Vector2(0.0, 3.6), 1.0, COL_BG)


func _draw_broken_link(c: Vector2, col: Color) -> void:
	draw_line(c + Vector2(-5.5, 0.0), c + Vector2(-2.0, 0.0), col, 2.0, true)
	draw_line(c + Vector2(2.0, 0.0), c + Vector2(5.5, 0.0), col, 2.0, true)
	draw_line(c + Vector2(-3.0, 4.5), c + Vector2(3.0, -4.5), col, 1.8, true)


func _draw_sun(c: Vector2) -> void:
	draw_circle(c, SUN_R, MenuTheme.SUN)
	for i in SUN_RAYS:
		var d := Vector2.from_angle(TAU * float(i) / float(SUN_RAYS))
		draw_line(c + d * (SUN_R + 2.0), c + d * (SUN_R + 5.0), MenuTheme.SUN, 1.5, true)


func _draw_divider(x: float) -> void:
	draw_line(Vector2(x, 9.0), Vector2(x, HEIGHT - 9.0), Color(1, 1, 1, 0.16), 1.0)
