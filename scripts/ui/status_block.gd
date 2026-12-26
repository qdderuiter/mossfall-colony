class_name StatusBlock
extends Control
## The colony status joined to the top of the minimap, in its frame colour (#988): day and clock, season and speed,
## the forecast, power made / used and stored, and the battery. Coral power never tints the clock. Unlinked
## buildings and weak sun get a row only when they apply. Grows upward; without a minimap it sits in the
## bottom-right corner by itself. Drawn by hand, see MenuTheme.
## The HUD places its forecast button and speed chip on `forecast_rect()` and `speed_rect()`.

## This panel's row in the HUD: see PANEL_SHAPE in hud.gd.
const HUD_PANEL := {"name": "StatusBlock", "when": "start", "order": 200, "gets": {"minimap": "Minimap"}}
const WIDTH := Minimap.FRAME_PX
const PAD := 11.0
const PAD_Y := 8.0
const CORNER := UiSpace.RADIUS_HUD
const ROW_H := 22.0
const DIVIDER_H := 11.0
const BAR_ROW_H := 14.0
const EXTRA_H := 18.0  # the unlinked and weak-sun row
const MAX_H := PAD_Y * 2.0 + ROW_H * 4.0 + DIVIDER_H + BAR_ROW_H + EXTRA_H
const SLOT_GAP := 8.0
const FORECAST_DAYS := 3
const FORECAST_SLOT_W := 22.0  # one day's icon
const SPEED_SLOT_W := 34.0
const BOLT_W := 18.0
const WARN_W := 17.0  # the low-battery triangle, left of the bar
const BAR_H := 8.0
const NEXT_LABEL := "Next"
const POWER_SLASH := " / "
const POWER_MAX := 999  # larger numbers are shortened to fit, see `short_number`
const BATTERY_MAX := 9999
const NO_BATTERY_TEXT := "-"
const FONT_MAIN := 17
const FONT_SMALL := 13
const LOW_BATTERY := 0.2  # the bar turns coral below this share
const BATTERY_STEP := 0.001  # the smallest change of the fill share that redraws the bar
const BOLT: PackedVector2Array = [Vector2(2, -8), Vector2(-5, 2), Vector2(-1, 2), Vector2(-3, 9), Vector2(5, -2), Vector2(1, -2)]
const WARN_TRIANGLE: PackedVector2Array = [Vector2(0, -6.5), Vector2(6.5, 5.5), Vector2(-6.5, 5.5)]

var grid: PowerGrid  # set by the HUD; null hides the power section
var focus: Building  # the building under the cursor; its network is shown instead of the total
var minimap: Minimap  # set by the HUD; the block stands on it
var _font := MenuTheme.font(1, 0.25)
var _model := {}
var _lay := {}  # where each part goes, from the block's top-left corner


## Everything the block shows, as plain values (so tests can check it without drawing).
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


## `n` in full up to `limit`, then in thousands so it still fits its slot: 1250 is "1.2k", 10200 is "10k".
static func short_number(n: int, limit: int) -> String:
	if n <= limit:
		return str(n)
	if n < 10000:
		return "%.1fk" % (floorf(n / 100.0) / 10.0)  # floored, so 9990 is not "10.0k"
	return "%dk" % (n / 1000)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # nothing here is clickable, so clicks pass through to the world
	get_viewport().size_changed.connect(queue_redraw)  # text is rasterised for the new UI scale
	_process(0.0)  # laid out before the HUD places its chips on it


func _process(_delta: float) -> void:
	var now := make_model(GameClock.day_number(), GameClock.minutes_of_day(), grid, focus)
	now.battery_k = snappedf(now.battery_k, BATTERY_STEP)
	if now != _model:
		_model = now
		_measure()
		queue_redraw()
	_place()


func forecast_rect() -> Rect2:
	return Rect2(position + Vector2(WIDTH - PAD - FORECAST_DAYS * FORECAST_SLOT_W, _lay.get("next_y", 0.0)), Vector2(FORECAST_DAYS * FORECAST_SLOT_W, ROW_H))


func speed_rect() -> Rect2:
	return Rect2(position + Vector2(WIDTH - PAD - SPEED_SLOT_W, _lay.get("season_y", 0.0)), Vector2(SPEED_SLOT_W, ROW_H))


func _has_minimap() -> bool:
	return is_instance_valid(minimap) and minimap.visible


## Lays the rows out from the top; the height follows which of them apply.
func _measure() -> void:
	var m := _model
	_lay.clear()
	var y := PAD_Y
	_lay.day_y = y
	y += ROW_H
	_lay.season_y = y
	y += ROW_H
	_lay.next_y = y
	y += ROW_H
	if m.has_power:
		_lay.div_y = y + DIVIDER_H * 0.5
		y += DIVIDER_H
		_lay.power_y = y
		y += ROW_H
		_lay.bar_y = y
		y += BAR_ROW_H
		_lay.made_text = short_number(m.made, POWER_MAX)
		_lay.used_text = short_number(m.used, POWER_MAX)
		_lay.power_end = PAD + BOLT_W + _text_width("%s%s%s" % [_lay.made_text, POWER_SLASH, _lay.used_text], FONT_MAIN)
		_lay.stored_text = short_number(m.stored, BATTERY_MAX) if m.has_battery else NO_BATTERY_TEXT
		_lay.stored_x = WIDTH - PAD - _text_width(_lay.stored_text, FONT_SMALL)
		if m.unlinked > 0 or m.solar < 0.99:
			_lay.extra_y = y
			y += EXTRA_H
		if m.unlinked > 0:
			_lay.unlinked_text = "%d unlinked" % m.unlinked
		if m.solar < 0.99:
			_lay.solar_text = "Sun %d%%" % roundi(m.solar * 100.0)
	size = Vector2(WIDTH, y + PAD_Y)


## On the minimap's top edge, or in the bottom-right corner when there is none to see.
func _place() -> void:
	if _has_minimap():
		position = minimap.position - Vector2(0.0, size.y)
	else:
		position = get_viewport_rect().size - size - Vector2(Minimap.MARGIN_PX, Minimap.MARGIN_PX)


func _text_width(text: String, font_size: int) -> float:
	return _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


## Left-aligned text centred on the line `mid_y`.
func _draw_text(text: String, x: float, mid_y: float, font_size: int, col: Color) -> void:
	draw_string(_font, Vector2(x, mid_y + font_size * 0.35), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, col)


func _draw() -> void:
	if _model.is_empty():
		return
	var m := _model
	var short: bool = m.short
	_draw_frame(MenuTheme.CORAL if short else Minimap.FRAME_BORDER)
	var mid: float = _lay.day_y + ROW_H * 0.5
	_draw_text(m.day_text, PAD, mid, FONT_MAIN, MenuTheme.SUN)
	_draw_text(m.time_text, PAD + _text_width(m.day_text, FONT_MAIN) + SLOT_GAP, mid, FONT_MAIN, MenuTheme.TEXT)
	if m.season_text != "":
		_draw_text(m.season_text, PAD, _lay.season_y + ROW_H * 0.5, FONT_SMALL, MenuTheme.TEAL)
	_draw_text(NEXT_LABEL, PAD, _lay.next_y + ROW_H * 0.5, FONT_SMALL, MenuTheme.DIM)
	if m.has_power:
		_draw_power()


## The minimap's frame, open at the bottom when it stands on the map.
func _draw_frame(border: Color) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = Minimap.FRAME_BG
	box.border_color = border
	box.set_border_width_all(1)
	box.corner_radius_top_left = CORNER
	box.corner_radius_top_right = CORNER
	if _has_minimap():
		box.border_width_bottom = 0
	else:
		box.set_corner_radius_all(CORNER)
	draw_style_box(box, Rect2(Vector2.ZERO, size))


func _draw_power() -> void:
	var m := _model
	var short: bool = m.short
	draw_line(Vector2(PAD, _lay.div_y), Vector2(WIDTH - PAD, _lay.div_y), Color(1, 1, 1, 0.16), 1.0)
	var mid: float = _lay.power_y + ROW_H * 0.5
	var icon := Vector2(PAD + 6.0, mid)
	var bolt := PackedVector2Array()
	for p in BOLT:
		bolt.append(p + icon)
	draw_colored_polygon(bolt, MenuTheme.CORAL if short else MenuTheme.TEAL)
	if m.power_shape == "bolt_slash":
		draw_line(icon + Vector2(-7.0, -7.0), icon + Vector2(7.0, 7.0), Minimap.FRAME_BG, 3.8, true)
		draw_line(icon + Vector2(-7.0, -7.0), icon + Vector2(7.0, 7.0), MenuTheme.CORAL, 1.8, true)
	_draw_text("%s%s%s" % [_lay.made_text, POWER_SLASH, _lay.used_text], PAD + BOLT_W, mid, FONT_MAIN, MenuTheme.CORAL if short else MenuTheme.TEXT)
	_draw_text(_lay.stored_text, _lay.stored_x, mid, FONT_SMALL, MenuTheme.DIM)
	_draw_battery()
	if not _lay.has("extra_y"):
		return
	mid = _lay.extra_y + EXTRA_H * 0.5
	var x := PAD
	if m.unlinked > 0:
		_draw_broken_link(Vector2(x + 6.0, mid), MenuTheme.CORAL)
		_draw_text(_lay.unlinked_text, x + 16.0, mid, FONT_SMALL, MenuTheme.CORAL)
	if m.solar < 0.99:
		_draw_text(_lay.solar_text, WIDTH - PAD - _text_width(_lay.solar_text, FONT_SMALL), mid, FONT_SMALL, MenuTheme.GOLD)


func _draw_battery() -> void:
	var m := _model
	var mid: float = _lay.bar_y + BAR_ROW_H * 0.5
	var x := PAD
	if m.battery_low:
		_draw_warning_triangle(Vector2(x + 6.0, mid), MenuTheme.CORAL)
		x += WARN_W
	var bar := Rect2(x, mid - BAR_H * 0.5, WIDTH - PAD - x, BAR_H)
	MenuTheme.draw_gradient_bar(self, bar, Color(1, 1, 1, 0.14), Color(1, 1, 1, 0.14))
	if m.battery_k > 0.0:
		var fill_col := MenuTheme.CORAL if m.battery_low else MenuTheme.TEAL
		var fill := Rect2(bar.position, Vector2(maxf(BAR_H, bar.size.x * m.battery_k), BAR_H))
		MenuTheme.draw_gradient_bar(self, fill, fill_col.darkened(0.2), fill_col)


func _draw_warning_triangle(c: Vector2, col: Color) -> void:
	var tri := PackedVector2Array()
	for p in WARN_TRIANGLE:
		tri.append(p + c)
	draw_colored_polygon(tri, col)
	draw_line(c + Vector2(0.0, -2.5), c + Vector2(0.0, 1.5), Minimap.FRAME_BG, 1.8, true)
	draw_circle(c + Vector2(0.0, 3.6), 1.0, Minimap.FRAME_BG)


func _draw_broken_link(c: Vector2, col: Color) -> void:
	draw_line(c + Vector2(-5.5, 0.0), c + Vector2(-2.0, 0.0), col, 2.0, true)
	draw_line(c + Vector2(2.0, 0.0), c + Vector2(5.5, 0.0), col, 2.0, true)
	draw_line(c + Vector2(-3.0, 4.5), c + Vector2(3.0, -4.5), col, 1.8, true)
