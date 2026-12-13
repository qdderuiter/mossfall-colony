class_name TopBar
extends Control
## The HUD's top-centre glass pill: day and time, the speed buttons (current speed lit) and
## the power made / used with a battery bar. Numbers turn coral when power is short. Sunrise-orbit
## style, see MenuTheme. Drawn by hand; the speed buttons take mouse clicks. Each viewport that
## holds a HUD gets its own pill at its own top centre.

const TOP := 10.0  # px from the top edge
const HEIGHT := 38.0
const PAD := 16.0
const SECTION_GAP := 14.0  # space either side of a divider
const BTN_W := 32.0
const BTN_H := 26.0
const BTN_GAP := 4.0
const BAR_W := 96.0
const BAR_H := 8.0
const SUN_R := 6.0  # the little sun before the clock
const SUN_RAYS := 8
const FONT_MAIN := 18
const FONT_BTN := 14
const FONT_SMALL := 12
const LOW_BATTERY := 0.2  # the bar turns coral below this share
const PAUSE_BAR_W := 3.0
const PAUSE_BAR_H := 12.0
const BOLT: PackedVector2Array = [Vector2(2, -8), Vector2(-5, 2), Vector2(-1, 2), Vector2(-3, 9), Vector2(5, -2), Vector2(1, -2)]
const COL_BG := Color(0.06, 0.07, 0.16, 0.9)
const COL_BTN_TEXT := Color(0.14, 0.08, 0.04)

var grid: PowerGrid  # set by the HUD; null hides the power section
var focus: Building  # the building under the cursor; its network is shown instead of the total
var _font := MenuTheme.font(1, 0.25)
var _model := {}
var _btns: Array[Rect2] = []
var _lay := {}


## Everything the pill shows, as plain values (so tests can check it without drawing).
## `grid` may be null; `minutes` is the minute of the day.
static func make_model(day: int, minutes: int, speed_index: int, grid: PowerGrid, focus: Building = null) -> Dictionary:
	var m := {
		"day_text": "Day %d" % day,
		"time_text": "%02d:%02d" % [minutes / 60, minutes % 60],
		"speed_index": speed_index,
		"has_power": grid != null,
		"short": false,
		"made": 0,
		"used": 0,
		"has_battery": false,
		"battery_k": 0.0,
		"stored": 0,
		"capacity": 0,
		"solar": 1.0,
		"unlinked": 0,
	}
	if grid != null:
		# The network under the cursor if it has a source, else the colony total.
		var net := grid.net_of(focus) if focus != null and not grid.legacy_shared_grid else null
		var src = net if net != null and net.linked else grid
		m.short = src.ratio < 0.99
		m.made = roundi(src.supply)
		m.used = roundi(src.demand)
		m.has_battery = src.capacity > 0.0
		m.battery_k = clampf(src.stored / src.capacity, 0.0, 1.0) if src.capacity > 0.0 else 0.0
		m.stored = roundi(src.stored)
		m.capacity = roundi(src.capacity)
		m.unlinked = grid.unlinked
		m.solar = Weather.solar_mult_now()
	return m


## The label of speed button `i` ("" for the pause button, which draws a glyph).
static func speed_label(i: int) -> String:
	return "" if GameClock.SPEEDS[i] == 0.0 else "%dx" % int(GameClock.SPEEDS[i])


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


func _process(_delta: float) -> void:
	_model = make_model(GameClock.day_number(), GameClock.minutes_of_day(), GameClock.speed_index, grid, focus)
	_measure()
	var view := get_viewport_rect().size
	position = Vector2((view.x - size.x) * 0.5, TOP)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	for i in _btns.size():
		if _btns[i].has_point(click.position):
			if not GameSession.menu_open:  # the pause menu owns the speed while it is open
				GameClock.set_speed_index(i)
			accept_event()
			return


## Lays the sections out left to right: fills `_lay`, `_btns` and this control's size.
func _measure() -> void:
	var m := _model
	var x := PAD
	_lay.clear()
	_lay.sun = Vector2(x + SUN_R, HEIGHT * 0.5)
	x += SUN_R * 2.0 + 8.0
	_lay.day_x = x
	x += _font.get_string_size(m.day_text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_MAIN).x + 8.0
	_lay.time_x = x
	x += _font.get_string_size(m.time_text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_MAIN).x + SECTION_GAP
	_lay.div1 = x
	x += SECTION_GAP
	_btns.clear()
	for i in GameClock.SPEEDS.size():
		_btns.append(Rect2(x, (HEIGHT - BTN_H) * 0.5, BTN_W, BTN_H))
		x += BTN_W + BTN_GAP
	x += SECTION_GAP - BTN_GAP
	if m.has_power:
		_lay.div2 = x
		x += SECTION_GAP
		_lay.bolt = Vector2(x + 6.0, HEIGHT * 0.5)
		x += 18.0
		_lay.power_x = x
		_lay.power_text = "%d / %d" % [m.made, m.used]
		x += _font.get_string_size(_lay.power_text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_MAIN).x
		if m.has_battery:
			x += 12.0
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
	_draw_divider(_lay.div1)
	_draw_buttons(m.speed_index)
	if not m.has_power:
		return
	_draw_divider(_lay.div2)
	var bolt := PackedVector2Array()
	for p in BOLT:
		bolt.append(p + _lay.bolt)
	draw_colored_polygon(bolt, accent)
	draw_string(_font, Vector2(_lay.power_x, base), _lay.power_text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_MAIN, MenuTheme.CORAL if short else MenuTheme.TEXT)
	if m.has_battery:
		var bar := Rect2(_lay.bar_x, (HEIGHT - BAR_H) * 0.5, BAR_W, BAR_H)
		MenuTheme.draw_gradient_bar(self, bar, Color(1, 1, 1, 0.14), Color(1, 1, 1, 0.14))
		var fill_col := MenuTheme.CORAL if short or m.battery_k < LOW_BATTERY else MenuTheme.TEAL
		if m.battery_k > 0.0:
			var fill := Rect2(bar.position, Vector2(maxf(BAR_H, BAR_W * m.battery_k), BAR_H))
			MenuTheme.draw_gradient_bar(self, fill, fill_col.darkened(0.2), fill_col)
		draw_string(_font, Vector2(_lay.batt_x, HEIGHT * 0.5 + FONT_SMALL * 0.35), _lay.batt_text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SMALL, MenuTheme.DIM)
	if m.solar < 0.99:
		draw_string(_font, Vector2(_lay.solar_x, HEIGHT * 0.5 + FONT_SMALL * 0.35), _lay.solar_text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SMALL, MenuTheme.GOLD)
	if m.unlinked > 0:
		draw_string(_font, Vector2(_lay.unlinked_x, HEIGHT * 0.5 + FONT_SMALL * 0.35), _lay.unlinked_text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SMALL, MenuTheme.CORAL)


func _draw_sun(c: Vector2) -> void:
	draw_circle(c, SUN_R, MenuTheme.SUN)
	for i in SUN_RAYS:
		var d := Vector2.from_angle(TAU * float(i) / float(SUN_RAYS))
		draw_line(c + d * (SUN_R + 2.0), c + d * (SUN_R + 5.0), MenuTheme.SUN, 1.5, true)


func _draw_divider(x: float) -> void:
	draw_line(Vector2(x, 9.0), Vector2(x, HEIGHT - 9.0), Color(1, 1, 1, 0.16), 1.0)


func _draw_buttons(current: int) -> void:
	var mouse := get_local_mouse_position()
	for i in _btns.size():
		var b := _btns[i]
		var lit := i == current
		if lit:
			MenuTheme.draw_gradient_bar(self, b, MenuTheme.SUN, Color(1.0, 0.83, 0.5))
		elif b.has_point(mouse):
			MenuTheme.draw_gradient_bar(self, b, Color(1, 1, 1, 0.14), Color(1, 1, 1, 0.14))
		var col := COL_BTN_TEXT if lit else MenuTheme.TEXT if b.has_point(mouse) else MenuTheme.DIM
		if GameClock.SPEEDS[i] == 0.0:  # pause: two bars
			var c := b.get_center()
			for s in [-1.0, 1.0]:
				draw_rect(Rect2(c + Vector2(s * 3.5 - PAUSE_BAR_W * 0.5, -PAUSE_BAR_H * 0.5), Vector2(PAUSE_BAR_W, PAUSE_BAR_H)), col)
		else:
			draw_string(_font, Vector2(b.position.x, b.get_center().y + FONT_BTN * 0.35), speed_label(i), HORIZONTAL_ALIGNMENT_CENTER, BTN_W, FONT_BTN, col)
