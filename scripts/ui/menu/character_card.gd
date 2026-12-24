class_name CharacterCard
extends Button
## One selectable colonist on the character select screen, with a live preview.

const REST_ROLE := 44.0  # class baseline below the text block's top, on a card at rest
const PERK_TOP := 86.0  # first perk's baseline
const PERK_STEP := 62.0  # baseline to baseline between perks
const PERK_LINE := 19.0  # perk name to its effect, which may wrap onto a second line
const PERK_MARGIN := 16.0  # between a wrapped effect and the card's sides

var character: Dictionary
var selected := false:
	set(v):
		selected = v
		queue_redraw()
var _t := randf() * 10.0
var _hover := 0.0
var _preview: ColonistSprite


func _init(c: Dictionary) -> void:
	character = c
	custom_minimum_size = Vector2(290, 500)
	focus_mode = FOCUS_ALL
	flat = true
	for s in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		add_theme_stylebox_override(s, StyleBoxEmpty.new())


func _ready() -> void:
	_preview = ColonistSprite.new()
	_preview.suit_color = character.suit
	_preview.accent_color = character.accent
	add_child(_preview)


func _process(delta: float) -> void:
	_t += delta
	var before := _hover
	var target := 1.0 if (has_focus() or selected or is_hovered()) else 0.0  # hovering only lights the card up
	_hover = move_toward(_hover, target, delta * 6.0)
	if _hover > 0.0 or before > 0.0:  # the arc is invisible and the preview still on a card at rest
		queue_redraw()


## The perks written on the card: only the selected one lists them.
func shown_perks() -> Array:
	return character.perks if selected else []


## Preview direction (see ColonistSprite.direction): a 3/4 view, or a slow
## turntable through all eight directions while selected.
func direction_now() -> int:
	if not selected:
		return 1
	return 1 + int(_t / 0.45)


func _draw() -> void:
	var accent: Color = character.accent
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
	var border := accent if selected else Color(MenuTheme.SUN, 0.25 + 0.5 * _hover)
	draw_polyline(outline, border, 3.0 if selected else 1.5, true)
	# Pedestal and character preview.
	var base := Vector2(s.x * 0.5, lift + 250)
	draw_set_transform(base, 0, Vector2(1, 0.3))
	draw_circle(Vector2.ZERO, 82, Color(accent, 0.12 + 0.12 * _hover))
	draw_arc(Vector2.ZERO, 82, 0, TAU, 48, Color(accent, 0.5 + 0.4 * _hover), 2.0, true)
	draw_arc(Vector2.ZERO, 64, _t, _t + PI * 0.8, 24, Color(accent, 0.6 * _hover), 2.0, true)
	draw_set_transform(Vector2.ZERO)
	_preview.position = base + Vector2(0, 6)
	_preview.direction = direction_now()
	# Text.
	var font := MenuTheme.font(3, 0.3)
	var font_small := MenuTheme.font(2)
	if selected:
		draw_string(font, Vector2(0, lift + 34), "SELECTED", HORIZONTAL_ALIGNMENT_CENTER, s.x, 14, accent)
	var ty := lift + 290.0
	var role := String(character.role).to_upper()
	if not selected:  # a card at rest names the class and nothing else
		draw_string(font, Vector2(0, ty + REST_ROLE), role, HORIZONTAL_ALIGNMENT_CENTER, s.x, 24, accent)
		return
	draw_string(font, Vector2(0, ty + 22), String(character.name).to_upper(), HORIZONTAL_ALIGNMENT_CENTER, s.x, 22, Color.WHITE)
	draw_string(font_small, Vector2(0, ty + 46), role, HORIZONTAL_ALIGNMENT_CENTER, s.x, 15, accent)
	var perks := shown_perks()
	for i in perks.size():
		var y := ty + PERK_TOP + i * PERK_STEP
		draw_string(font, Vector2(0, y), String(perks[i].name), HORIZONTAL_ALIGNMENT_CENTER, s.x, 17, accent)
		draw_multiline_string(font_small, Vector2(PERK_MARGIN, y + PERK_LINE), String(perks[i].text),
			HORIZONTAL_ALIGNMENT_CENTER, s.x - PERK_MARGIN * 2.0, 14, 2, Color(MenuTheme.TEXT, 0.85))
