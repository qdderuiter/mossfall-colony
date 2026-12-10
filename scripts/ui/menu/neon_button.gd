class_name NeonButton
extends Button
## Menu button with a glowing chevron and an index number that light up on
## hover or keyboard/gamepad focus.

var index_text := ""
var tag := ""  # small label on the right, e.g. "SOON"
var _glow := 0.0
var _tween: Tween


func _init(p_text := "", p_index := "") -> void:
	text = p_text
	index_text = p_index
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	custom_minimum_size = Vector2(440, 58)
	focus_mode = FOCUS_ALL


func _ready() -> void:
	mouse_entered.connect(grab_focus)
	focus_entered.connect(_light.bind(1.0))
	focus_exited.connect(_light.bind(0.0))


func _light(to: float) -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_method(func(v): _glow = v; queue_redraw(), _glow, to, 0.18)


func _draw() -> void:
	var h := size.y
	var font := MenuTheme.font(3)
	var c := MenuTheme.CYAN
	# Chevron that slides in from the left.
	var x := -40.0 + _glow * 12.0
	var col := Color(c, _glow)
	draw_polyline(PackedVector2Array([Vector2(x, h * 0.32), Vector2(x + 9, h * 0.5), Vector2(x, h * 0.68)]), col, 3.0, true)
	# Light streak under the button.
	if _glow > 0.01:
		draw_line(Vector2(10, h + 4), Vector2(10 + (size.x - 10) * _glow, h + 4), Color(c, 0.5 * _glow), 2.0)
	if index_text != "":
		draw_string(font, Vector2(size.x - 52, h * 0.5 + 6), index_text, HORIZONTAL_ALIGNMENT_RIGHT, 30, 15, Color(c, 0.45 + 0.5 * _glow))
	if tag != "":
		var w := 64.0
		var r := Rect2(size.x - 150, h * 0.5 - 11, w, 22)
		draw_rect(r, Color(MenuTheme.GOLD, 0.15))
		draw_rect(r, Color(MenuTheme.GOLD, 0.7), false, 1.0)
		draw_string(font, r.position + Vector2(0, 16), tag, HORIZONTAL_ALIGNMENT_CENTER, w, 13, MenuTheme.GOLD)
