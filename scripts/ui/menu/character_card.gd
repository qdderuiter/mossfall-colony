class_name CharacterCard
extends Button
## One selectable colonist on the character select screen, with a live preview.

var character: Dictionary
var selected := false:
	set(v):
		selected = v
		queue_redraw()
var _t := randf() * 10.0
var _hover := 0.0


func _init(c: Dictionary) -> void:
	character = c
	custom_minimum_size = Vector2(290, 440)
	focus_mode = FOCUS_ALL
	flat = true
	for s in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		add_theme_stylebox_override(s, StyleBoxEmpty.new())


func _ready() -> void:
	mouse_entered.connect(grab_focus)


func _process(delta: float) -> void:
	_t += delta
	var target := 1.0 if (has_focus() or selected) else 0.0
	_hover = move_toward(_hover, target, delta * 6.0)
	queue_redraw()


func facing_now() -> Vector2:
	if not selected:
		return Vector2.DOWN
	# Turntable: slowly spin through the four directions.
	var dirs := [Vector2.DOWN, Vector2.RIGHT, Vector2.UP, Vector2.LEFT]
	return dirs[int(_t / 0.9) % 4]


func _draw() -> void:
	var accent: Color = character.accent
	var suit: Color = character.suit
	var s := size
	var lift := -10.0 * _hover
	var r := Rect2(Vector2(0, lift), s)
	# Card body with a cut corner.
	var cut := 26.0
	var pts := PackedVector2Array([
		r.position, Vector2(r.end.x - cut, r.position.y), Vector2(r.end.x, r.position.y + cut),
		r.end, Vector2(r.position.x + cut, r.end.y), Vector2(r.position.x, r.end.y - cut)])
	draw_colored_polygon(pts, Color(0.03, 0.06, 0.1, 0.78 + 0.1 * _hover))
	# Soft glow behind the character in their color.
	for i in 6:
		draw_circle(Vector2(s.x * 0.5, lift + 190), 120.0 - i * 18.0, Color(accent, (0.015 + 0.02 * _hover)))
	var outline := pts.duplicate()
	outline.append(pts[0])
	var border := accent if selected else Color(MenuTheme.CYAN, 0.25 + 0.5 * _hover)
	draw_polyline(outline, border, 3.0 if selected else 1.5, true)
	# Pedestal and character preview.
	var base := Vector2(s.x * 0.5, lift + 250)
	draw_set_transform(base, 0, Vector2(1, 0.3))
	draw_circle(Vector2.ZERO, 82, Color(accent, 0.12 + 0.12 * _hover))
	draw_arc(Vector2.ZERO, 82, 0, TAU, 48, Color(accent, 0.5 + 0.4 * _hover), 2.0, true)
	draw_arc(Vector2.ZERO, 64, _t, _t + PI * 0.8, 24, Color(accent, 0.6 * _hover), 2.0, true)
	draw_set_transform(Vector2.ZERO)
	var bob := sin(_t * 2.2) * 3.0
	AstronautArt.draw(self, base, 3.0, suit, accent, facing_now(), bob)
	# Text.
	var font := MenuTheme.font(3, 0.3)
	var font_small := MenuTheme.font(2)
	var ty := lift + 300.0
	draw_string(font, Vector2(0, ty + 26), String(character.name).to_upper(), HORIZONTAL_ALIGNMENT_CENTER, s.x, 22, Color.WHITE)
	draw_string(font_small, Vector2(0, ty + 52), String(character.role).to_upper(), HORIZONTAL_ALIGNMENT_CENTER, s.x, 15, accent)
	var lines: PackedStringArray = String(character.bio).split("\n")
	for i in lines.size():
		draw_string(font_small, Vector2(0, ty + 86 + i * 20), lines[i], HORIZONTAL_ALIGNMENT_CENTER, s.x, 14, Color(MenuTheme.TEXT, 0.7))
	if selected:
		draw_string(font, Vector2(0, lift + 34), "SELECTED", HORIZONTAL_ALIGNMENT_CENTER, s.x, 14, accent)
