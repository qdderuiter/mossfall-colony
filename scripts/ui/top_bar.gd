class_name TopBar
extends Control
## The HUD's top-centre status: two matching glass clusters (#607, option A). The world cluster holds day, clock,
## season, forecast and speed; the base cluster holds power made / used and the battery. Coral power never tints
## the clock. Every value has a slot sized for its widest text, so changing numbers move nothing. Solar strength
## and unlinked buildings show in a small chip under the base cluster. Drawn by hand, see MenuTheme.
## The HUD places its forecast button and speed chip on `forecast_rect()` and `speed_rect()`.
## Each viewport that holds a HUD gets its own clusters; one too narrow for the pair stacks them.

## This panel's row in the HUD: see PANEL_SHAPE in hud.gd.
const HUD_PANEL := {"name": "TopBar", "when": "start", "order": 200}
const TOP := 10.0  # px from the top edge
const HEIGHT := 38.0
const RADIUS: float = UiSpace.RADIUS_HUD
const CLUSTER_GAP := 14.0  # between the two clusters, side by side
const ROW_GAP := 6.0  # between the two clusters when stacked, and above the status chip
const PAD := 12.0
const SECTION_GAP := 8.0  # space either side of a divider
const SLOT_GAP := 8.0  # between two values
const SIDE_CLEAR := 16.0  # kept free towards the alert strip and the Log badge
const LEFT_CLEAR := AlertStrip.POS.x + AlertStrip.ICON + SIDE_CLEAR
const FORECAST_DAYS := 3
const FORECAST_SLOT_W := 22.0  # one day's icon
const SPEED_SLOT_W := 34.0
const STATUS_H := 24.0
const STATUS_RADIUS: float = UiSpace.RADIUS_HUD
const STATUS_PAD := 10.0
const BOLT_W := 18.0
const WARN_W := 17.0  # the low-battery triangle, reserved while the battery is fine
const BAR_W := 84.0
const BAR_H := 8.0
# The widest text each slot reserves room for.
const DAY_WIDEST := "Day 999"
const TIME_WIDEST := "23:59"
const SEASON_WIDEST := "Blossom 8/8"
const POWER_WIDEST := "9.9k"  # one number, made or used
const POWER_SLASH := " / "
const BATTERY_WIDEST := "9999 / 9999"
const POWER_MAX := 999  # larger numbers are shortened to fit the slot, see `short_number`
const BATTERY_MAX := 9999
const NO_BATTERY_TEXT := "no battery"
const SUN_R := 6.0  # the little sun before the clock
const SUN_REACH := SUN_R + 5.0  # to the tip of its rays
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
var right_clear := 0.0  # px at the right edge taken by the Log badge; set by the HUD
var _font := MenuTheme.font(1, 0.25)
var _model := {}
var _lay := {}  # x of each part, from the left edge of its own cluster
var _world_w := 0.0
var _base_w := 0.0
var _world_at := Vector2.ZERO  # top-left of each cluster in this control
var _base_at := Vector2.ZERO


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
	_place(get_viewport_rect().size.x)


## The day, clock, season, forecast and speed cluster, in HUD coordinates.
func world_rect() -> Rect2:
	return Rect2(position + _world_at, Vector2(_world_w, HEIGHT))


## The power and battery cluster, in HUD coordinates. Its place stays reserved without a grid.
func base_rect() -> Rect2:
	return Rect2(position + _base_at, Vector2(_base_w, HEIGHT))


## The chip under the base cluster for weak sun and unlinked buildings; no area when neither applies.
func status_rect() -> Rect2:
	var w: float = _lay.get("status_w", 0.0)
	if w <= 0.0:
		return Rect2()
	var base := base_rect()
	return Rect2(base.end.x - w, base.end.y + ROW_GAP, w, STATUS_H)


func forecast_rect() -> Rect2:
	return Rect2(position + _world_at + Vector2(_lay.get("forecast_x", 0.0), 0.0), Vector2(FORECAST_DAYS * FORECAST_SLOT_W, HEIGHT))


func speed_rect() -> Rect2:
	return Rect2(position + _world_at + Vector2(_lay.get("speed_x", 0.0), 0.0), Vector2(SPEED_SLOT_W, HEIGHT))


## y under everything the top bar shows, where the goal line starts.
func bottom() -> float:
	return maxf(position.y + size.y, status_rect().end.y)


## Lays each cluster out from its own left edge: fills `_lay` and the cluster widths.
func _measure() -> void:
	_lay.clear()
	_measure_world()
	_measure_base()
	_measure_status()


func _measure_world() -> void:
	var m := _model
	_lay.sun = Vector2(PAD + SUN_REACH, HEIGHT * 0.5)
	var x := PAD + SUN_REACH * 2.0 + SLOT_GAP * 0.5
	var day_w := _slot_width(m.day_text, DAY_WIDEST, FONT_MAIN)
	_lay.day_x = x + (day_w - _text_width(m.day_text, FONT_MAIN)) * 0.5  # centred, so a short day leaves no hole before the clock
	x += day_w + SLOT_GAP
	_lay.time_x = x
	x += _slot_width(m.time_text, TIME_WIDEST, FONT_MAIN)
	if m.season_text != "":
		x += SLOT_GAP
		_lay.season_x = x
		x += _slot_width(m.season_text, SEASON_WIDEST, FONT_SMALL)
	x += SECTION_GAP
	_lay.forecast_div = x
	x += SECTION_GAP
	_lay.forecast_x = x
	x += FORECAST_DAYS * FORECAST_SLOT_W + SECTION_GAP
	_lay.speed_div = x
	_lay.speed_x = x + SECTION_GAP * 0.5
	_world_w = _lay.speed_x + SPEED_SLOT_W + PAD * 0.5


func _measure_base() -> void:
	var m := _model
	var made := short_number(m.made, POWER_MAX)
	_lay.made_text = made
	_lay.used_text = short_number(m.used, POWER_MAX)
	_lay.batt_text = "%s / %s" % [short_number(m.stored, BATTERY_MAX), short_number(m.capacity, BATTERY_MAX)] if m.has_battery else NO_BATTERY_TEXT
	var x := PAD
	_lay.bolt = Vector2(x + 6.0, HEIGHT * 0.5)
	x += BOLT_W
	# The numbers sit against the slash, which never moves.
	x += _slot_width(made, POWER_WIDEST, FONT_MAIN)
	_lay.made_x = x - _text_width(made, FONT_MAIN)
	_lay.slash_x = x
	x += _text_width(POWER_SLASH, FONT_MAIN)
	_lay.used_x = x
	x += _slot_width(_lay.used_text, POWER_WIDEST, FONT_MAIN) + SLOT_GAP
	_lay.batt_warn = Vector2(x + WARN_W * 0.5, HEIGHT * 0.5)
	x += WARN_W
	_lay.bar_x = x
	x += BAR_W + SLOT_GAP
	_lay.batt_x = x
	_base_w = x + _slot_width(_lay.batt_text, BATTERY_WIDEST, FONT_SMALL) + PAD


func _measure_status() -> void:
	var m := _model
	if not m.has_power:
		return
	var x := 0.0
	if m.unlinked > 0:
		_lay.unlinked_icon = Vector2(STATUS_PAD + 6.0, STATUS_H * 0.5)
		_lay.unlinked_x = STATUS_PAD + 16.0
		_lay.unlinked_text = "%d unlinked" % m.unlinked
		x = _lay.unlinked_x + _text_width(_lay.unlinked_text, FONT_SMALL) + STATUS_PAD
	if m.solar < 0.99:
		_lay.solar_x = maxf(x, STATUS_PAD)
		_lay.solar_text = "Sun %d%%" % roundi(m.solar * 100.0)
		x = _lay.solar_x + _text_width(_lay.solar_text, FONT_SMALL) + STATUS_PAD
	_lay.status_w = x


func _text_width(text: String, font_size: int) -> float:
	return _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


## Room for `widest`; a longer text than that still gets all of its own width, so nothing overlaps.
func _slot_width(text: String, widest: String, font_size: int) -> float:
	return maxf(_text_width(text, font_size), _text_width(widest, font_size))


## Centres the clusters in a view `view_w` wide, side by side. Near the Log badge they move left; when the alert
## strip and the badge leave too little room for the pair, the base cluster goes under the world cluster.
func _place(view_w: float) -> void:
	var pair_w := _world_w + CLUSTER_GAP + _base_w
	var stacked := pair_w > view_w - LEFT_CLEAR - right_clear - SIDE_CLEAR
	var world_at := Vector2.ZERO
	var base_at := Vector2(_world_w + CLUSTER_GAP, 0.0)
	size = Vector2(pair_w, HEIGHT)
	if stacked:
		size = Vector2(maxf(_world_w, _base_w), HEIGHT * 2.0 + ROW_GAP)
		world_at.x = (size.x - _world_w) * 0.5
		base_at = Vector2((size.x - _base_w) * 0.5, HEIGHT + ROW_GAP)
	if world_at != _world_at or base_at != _base_at:
		_world_at = world_at
		_base_at = base_at
		queue_redraw()
	var rightmost := view_w - right_clear - SIDE_CLEAR - size.x
	position = Vector2(maxf(minf((view_w - size.x) * 0.5, rightmost), 0.0), TOP)


func _draw() -> void:
	if _model.is_empty():
		return
	draw_set_transform(_world_at)
	_draw_world()
	if not _model.has_power:
		return
	draw_set_transform(_base_at)
	_draw_base()
	var status := status_rect()
	if status.has_area():
		draw_set_transform(status.position - position)
		_draw_status(status.size)


func _draw_glass(box: Vector2, radius: float, accent: Color) -> void:
	var r := Rect2(Vector2.ZERO, box)
	MenuTheme.draw_gradient_box(self, r.grow(2.0), radius + 2.0, Color(0, 0, 0, 0.25), Color(0, 0, 0, 0.25))
	MenuTheme.draw_gradient_box(self, r, radius, COL_BG, Color(MenuTheme.DEEP, 0.92))
	MenuTheme.draw_rounded_outline(self, r, radius, Color(accent, 0.45), 1.0)


## Left-aligned text centred on the line `mid_y`.
func _draw_text(text: String, x: float, mid_y: float, font_size: int, col: Color) -> void:
	draw_string(_font, Vector2(x, mid_y + font_size * 0.35), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, col)


func _draw_world() -> void:
	var m := _model
	var mid := HEIGHT * 0.5
	_draw_glass(Vector2(_world_w, HEIGHT), RADIUS, MenuTheme.SUN)
	_draw_sun(_lay.sun)
	_draw_text(m.day_text, _lay.day_x, mid, FONT_MAIN, MenuTheme.SUN)
	_draw_text(m.time_text, _lay.time_x, mid, FONT_MAIN, MenuTheme.TEXT)
	if m.season_text != "":
		_draw_text(m.season_text, _lay.season_x, mid, FONT_SMALL, MenuTheme.TEAL)
	_draw_divider(_lay.forecast_div)
	_draw_divider(_lay.speed_div)


func _draw_base() -> void:
	var m := _model
	var mid := HEIGHT * 0.5
	var short: bool = m.short
	_draw_glass(Vector2(_base_w, HEIGHT), RADIUS, MenuTheme.CORAL if short else MenuTheme.SUN)
	var bolt := PackedVector2Array()
	for p in BOLT:
		bolt.append(p + _lay.bolt)
	draw_colored_polygon(bolt, MenuTheme.CORAL if short else MenuTheme.TEAL)
	if m.power_shape == "bolt_slash":
		var slash_a: Vector2 = _lay.bolt + Vector2(-7.0, -7.0)
		var slash_b: Vector2 = _lay.bolt + Vector2(7.0, 7.0)
		draw_line(slash_a, slash_b, COL_BG, 3.8, true)
		draw_line(slash_a, slash_b, MenuTheme.CORAL, 1.8, true)
	var power_col := MenuTheme.CORAL if short else MenuTheme.TEXT
	_draw_text(_lay.made_text, _lay.made_x, mid, FONT_MAIN, power_col)
	_draw_text(POWER_SLASH, _lay.slash_x, mid, FONT_MAIN, power_col)
	_draw_text(_lay.used_text, _lay.used_x, mid, FONT_MAIN, power_col)
	if m.battery_low:
		_draw_warning_triangle(_lay.batt_warn, MenuTheme.CORAL)
	var bar := Rect2(_lay.bar_x, (HEIGHT - BAR_H) * 0.5, BAR_W, BAR_H)
	MenuTheme.draw_gradient_bar(self, bar, Color(1, 1, 1, 0.14), Color(1, 1, 1, 0.14))
	if m.battery_k > 0.0:
		var fill_col := MenuTheme.CORAL if m.battery_low else MenuTheme.TEAL
		var fill := Rect2(bar.position, Vector2(maxf(BAR_H, BAR_W * m.battery_k), BAR_H))
		MenuTheme.draw_gradient_bar(self, fill, fill_col.darkened(0.2), fill_col)
	_draw_text(_lay.batt_text, _lay.batt_x, mid, FONT_SMALL, MenuTheme.DIM)


func _draw_status(box: Vector2) -> void:
	var mid := box.y * 0.5
	_draw_glass(box, STATUS_RADIUS, MenuTheme.CORAL if _model.unlinked > 0 else MenuTheme.GOLD)
	if _model.unlinked > 0:
		_draw_broken_link(_lay.unlinked_icon, MenuTheme.CORAL)
		_draw_text(_lay.unlinked_text, _lay.unlinked_x, mid, FONT_SMALL, MenuTheme.CORAL)
	if _lay.has("solar_x"):
		_draw_text(_lay.solar_text, _lay.solar_x, mid, FONT_SMALL, MenuTheme.GOLD)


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
		draw_line(c + d * (SUN_R + 2.0), c + d * SUN_REACH, MenuTheme.SUN, 1.5, true)


func _draw_divider(x: float) -> void:
	draw_line(Vector2(x, 9.0), Vector2(x, HEIGHT - 9.0), Color(1, 1, 1, 0.16), 1.0)
