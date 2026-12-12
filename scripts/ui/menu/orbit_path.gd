class_name OrbitPath
extends Control
## The orbit line behind the main menu buttons: an arc through the badge centres, dashed away from
## the focused badge and solid near it, with a satellite dot that travels along it and a light
## pulse that runs to a newly focused badge.

const ARC_DEPTH := 110.0  # sideways bend of the orbit, in px
const ARC_ANGLE := 1.0  # half the angle the arc spans, radians
const EXTEND := 0.12  # the line runs this far past the first and last badge (orbit parameter)
const STEPS := 90
const LINE_ALPHA := 0.6
const LINE_WIDTH := 2.0
const NEAR := 0.16  # parameter distance around the focused badge that is drawn solid
const DASH := 3  # segments per dash, and per gap
const SATELLITE_SECONDS := 8.0
const TRAIL := 14  # trail points behind the satellite
const TRAIL_LENGTH := 0.12  # in orbit parameter
const PULSE_SECONDS := 0.3

var _rows: Array[NeonButton] = []
var _focus_t := 0.0
var _satellite := 0.0
var _pulse_from := 0.0
var _pulse_to := 0.0
var _pulse_time := 1.0


## Sideways offset of row `t` (0 = first, 1 = last): the middle sits furthest right.
static func offset_at(t: float) -> float:
	var a := lerpf(-ARC_ANGLE, ARC_ANGLE, t)
	return ARC_DEPTH * (cos(a) - cos(ARC_ANGLE))


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	show_behind_parent = true


## The rows (buttons laid out top to bottom) the line runs through.
func setup(rows: Array[NeonButton]) -> void:
	_rows = rows
	for i in rows.size():
		rows[i].focus_entered.connect(_on_focus.bind(i))


func _t_of(row: int) -> float:
	return float(row) / maxf(float(_rows.size() - 1), 1.0)


func _on_focus(row: int) -> void:
	_pulse_from = _focus_t
	_focus_t = _t_of(row)
	_pulse_to = _focus_t
	_pulse_time = 0.0


## Point on the orbit for parameter `t` (rows at 0..1, a little beyond at the ends).
func point(t: float) -> Vector2:
	var first := _rows[0].position + _rows[0].badge_center()
	var last := _rows[_rows.size() - 1].position + _rows[_rows.size() - 1].badge_center()
	var y := lerpf(first.y, last.y, t)
	var x := first.x - offset_at(0.0) + offset_at(clampf(t, -0.3, 1.3))
	return Vector2(x, y)


func _process(delta: float) -> void:
	if not is_visible_in_tree() or _rows.is_empty():
		return
	_satellite = fmod(_satellite + delta / SATELLITE_SECONDS, 1.0)
	_pulse_time = minf(_pulse_time + delta / PULSE_SECONDS, 1.0)
	queue_redraw()


func _range() -> Vector2:
	return Vector2(-EXTEND, 1.0 + EXTEND)


func _draw() -> void:
	if _rows.size() < 2:
		return
	var span := _range()
	var prev := point(span.x)
	for i in range(1, STEPS + 1):
		var t := lerpf(span.x, span.y, float(i) / float(STEPS))
		var cur := point(t)
		var near := absf(t - _focus_t) < NEAR
		if near or (i / DASH) % 2 == 0:
			var alpha := LINE_ALPHA * (1.0 if near else 0.65)
			draw_line(prev, cur, Color(MenuTheme.CORAL, alpha * 0.25), LINE_WIDTH * 3.0, true)  # soft glow
			draw_line(prev, cur, Color(MenuTheme.SUN, alpha), LINE_WIDTH, true)
		prev = cur
	# Satellite with a fading trail.
	var s := lerpf(span.x, span.y, _satellite)
	for i in TRAIL:
		var k := float(i) / float(TRAIL)
		var t := s - k * TRAIL_LENGTH * (span.y - span.x)
		if t < span.x:
			continue
		draw_circle(point(t), 2.6 * (1.0 - k) + 0.6, Color(MenuTheme.SUN.lerp(MenuTheme.CORAL, k), 0.9 * (1.0 - k)))
	draw_circle(point(s), 6.0, Color(MenuTheme.SUN, 0.18))
	draw_circle(point(s), 3.0, Color(1.0, 0.95, 0.8))
	# Pulse running to the focused badge.
	if _pulse_time < 1.0:
		var e := 1.0 - pow(1.0 - _pulse_time, 3.0)
		var p := point(lerpf(_pulse_from, _pulse_to, e))
		draw_circle(p, 10.0, Color(MenuTheme.SUN, 0.25 * (1.0 - _pulse_time)))
		draw_circle(p, 4.0, Color(1.0, 0.9, 0.7, 1.0 - _pulse_time))
