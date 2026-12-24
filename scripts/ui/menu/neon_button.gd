class_name NeonButton
extends Button
## Menu button drawn as a station on an orbit: a small planet badge, a label, and on hover or
## keyboard/gamepad focus a warm pill behind it, a turning ring and a subtitle fading in.

const HEIGHT := 64.0
const LABEL_SIZE := 24
const SUBTITLE_SIZE := 14
const INDEX_SIZE := 15
const TAG_SIZE := 12
const LABEL_SLIDE := 10.0  # px the label moves right on focus
const LABEL_TRAIL := 8.0  # kept free right of the label
const LABEL_GAP := float(UiSpace.M)  # between the badge and the label
const RING_SECONDS := 6.0  # one ring turn
const PILL_ALPHA := 0.28
const PILL_RIM_ALPHA := 0.9
const PILL_RIM_WIDTH := 1.5
const DISABLED_ALPHA := 0.4
const TAG_WIDTH := 64.0
const TAG_HEIGHT := 22.0
const TAG_RIGHT := 150.0  # from the right edge
const INDEX_RIGHT := 52.0
const GREY := Color(0.5, 0.55, 0.6)
const TRANSPARENT := Color(0, 0, 0, 0)

static var _pill_gradient: GradientTexture2D

var index_text := ""
var tag := ""  # small label on the right, e.g. "SOON"
var subtitle := ""  # a short sentence under the label, shown on focus
var badge_color := MenuTheme.TEAL
var _glow := 0.0
var _ring := 0.0
var _tween: Tween


func _init(p_text := "", p_index := "") -> void:
	text = p_text
	index_text = p_index
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	custom_minimum_size = Vector2(440, HEIGHT)
	focus_mode = FOCUS_ALL
	if p_index.is_valid_int():
		badge_color = MenuTheme.BADGE_COLORS[(p_index.to_int() - 1) % MenuTheme.BADGE_COLORS.size()]
	# The label is drawn in _draw, so the button's own text stays invisible.
	for c in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color", "font_disabled_color"]:
		add_theme_color_override(c, TRANSPARENT)


func _ready() -> void:
	mouse_entered.connect(_on_mouse_entered)
	focus_entered.connect(_light.bind(1.0))
	focus_exited.connect(_light.bind(0.0))


func _process(delta: float) -> void:
	if _glow > 0.01:
		_ring = fmod(_ring + TAU * delta / RING_SECONDS, TAU)
		queue_redraw()


## Makes the button just as wide as its badge and label, so it can sit flush against an edge.
func fit_width() -> void:
	var label_start := custom_minimum_size.y * 0.5 + MenuTheme.BADGE_RADIUS + LABEL_GAP
	var wide := MenuTheme.font(3, 0.3).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_SIZE).x
	custom_minimum_size.x = ceilf(label_start + wide + LABEL_SLIDE + LABEL_TRAIL)


## Centre of the badge in this button's own coordinates (the orbit line runs through it).
func badge_center() -> Vector2:
	return Vector2(size.y * 0.5, size.y * 0.5)


func _on_mouse_entered() -> void:
	if not disabled:
		grab_focus()


func _light(to: float) -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_method(func(v: float) -> void:
		_glow = v
		queue_redraw(), _glow, to, 0.18)


static func _pill_texture() -> GradientTexture2D:
	if _pill_gradient == null:
		var g := Gradient.new()
		g.set_color(0, Color(MenuTheme.SUN, PILL_ALPHA))
		g.set_color(1, Color(MenuTheme.SUN, 0.0))
		_pill_gradient = GradientTexture2D.new()
		_pill_gradient.gradient = g
		_pill_gradient.fill_from = Vector2(0, 0)
		_pill_gradient.fill_to = Vector2(1, 0)
		_pill_gradient.width = 128
		_pill_gradient.height = 4
	return _pill_gradient


func _draw() -> void:
	var h := size.y
	var dim := DISABLED_ALPHA if disabled else 1.0
	var glow := 0.0 if disabled else _glow
	if glow > 0.01:
		_draw_pill(h, glow)
	var tint := GREY if disabled else badge_color
	MenuTheme.draw_badge(self, badge_center(), MenuTheme.BADGE_RADIUS, tint, _ring, glow)
	# Label, and the subtitle that fades in under it.
	var x := h * 0.5 + MenuTheme.BADGE_RADIUS + LABEL_GAP + glow * LABEL_SLIDE
	var label_y := h * 0.5 + LABEL_SIZE * 0.35
	if subtitle != "":
		label_y -= glow * 9.0
		draw_string(MenuTheme.font(1), Vector2(x, label_y + 22.0), subtitle, HORIZONTAL_ALIGNMENT_LEFT, size.x - x - 90.0, SUBTITLE_SIZE, Color(MenuTheme.DIM, glow))
	var label_col := MenuTheme.TEXT.lerp(Color.WHITE, glow)
	draw_string(MenuTheme.font(3, 0.3), Vector2(x, label_y), text, HORIZONTAL_ALIGNMENT_LEFT, size.x - x - LABEL_TRAIL, LABEL_SIZE, Color(label_col, dim))
	if index_text != "":
		draw_string(MenuTheme.font(2), Vector2(size.x - INDEX_RIGHT - 30.0, h * 0.5 + 5.0), index_text, HORIZONTAL_ALIGNMENT_RIGHT, 30.0, INDEX_SIZE, Color(MenuTheme.SUN, (0.3 + 0.35 * glow) * dim))
	if tag != "":
		var r := Rect2(size.x - TAG_RIGHT, h * 0.5 - TAG_HEIGHT * 0.5, TAG_WIDTH, TAG_HEIGHT)
		MenuTheme.draw_rounded_outline(self, r, TAG_HEIGHT * 0.5, Color(MenuTheme.CORAL, 0.8 * dim), 1.2)
		draw_string(MenuTheme.font(2), r.position + Vector2(0, TAG_HEIGHT * 0.5 + 4.5), tag, HORIZONTAL_ALIGNMENT_CENTER, TAG_WIDTH, TAG_SIZE, Color(MenuTheme.CORAL, dim))


## The warm pill behind the label: a gradient fading out to the right, rimmed on the left half.
func _draw_pill(h: float, glow: float) -> void:
	var radius := h * 0.5 - 2.0
	var cy := h * 0.5
	var tint := Color(1, 1, 1, glow)
	draw_circle(Vector2(h * 0.5, cy), radius, Color(MenuTheme.SUN, PILL_ALPHA * glow))
	draw_texture_rect(_pill_texture(), Rect2(h * 0.5, cy - radius, size.x - h * 0.5, radius * 2.0), false, tint)
	var rim := PackedVector2Array()
	var cols := PackedColorArray()
	var steps := 16
	for i in steps + 1:  # the left cap, top to bottom
		var a := PI * 1.5 - PI * float(i) / float(steps)
		rim.append(Vector2(h * 0.5, cy) + Vector2(cos(a), sin(a)) * radius)
		cols.append(Color(MenuTheme.SUN, PILL_RIM_ALPHA * glow))
	draw_polyline_colors(rim, cols, PILL_RIM_WIDTH, true)
	for sign_y in [-1.0, 1.0]:  # top and bottom edges fading out by the middle
		var edge := PackedVector2Array()
		var edge_cols := PackedColorArray()
		for i in 9:
			var k := float(i) / 8.0
			edge.append(Vector2(h * 0.5 + (size.x * 0.5 - h * 0.5) * k, cy + sign_y * radius))
			edge_cols.append(Color(MenuTheme.SUN, PILL_RIM_ALPHA * glow * (1.0 - k)))
		draw_polyline_colors(edge, edge_cols, PILL_RIM_WIDTH, true)
