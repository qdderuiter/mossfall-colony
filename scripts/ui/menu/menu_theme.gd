class_name MenuTheme
## Shared look for the menu screens: colors, fonts, button and panel styles.

const GOLD := Color(1.0, 0.78, 0.38)
const TEXT := Color(0.88, 0.95, 1.0)
const DIM := Color(0.55, 0.68, 0.78)
const SUN := Color(1.0, 0.72, 0.38)  # amber: focus and main accent
const PAUSE_SHADE_CENTRE := Color(0.16, 0.18, 0.24, 0.28)  # gray over the paused world
const PAUSE_SHADE_EDGE := Color(0.05, 0.06, 0.12, 0.68)  # and its darker vignette
const CORAL := Color(1.0, 0.48, 0.42)  # warm second tone, tags
const TEAL := Color(0.32, 0.86, 0.78)  # cool second accent
const ENOUGH := Color(0.56, 0.9, 0.63)  # green: there is enough of a material
const INDIGO := Color(0.06, 0.07, 0.16)  # panel top and dark fills
const DEEP := Color(0.04, 0.12, 0.16, 0.9)  # panel bottom, deep teal-indigo
const HUD_GLASS := Color(0.06, 0.07, 0.16, 0.9)  # dark blue of HUD pills, toasts and panels
const HUD_CARD := Color(0.06, 0.07, 0.16, 0.82)  # a flat card over the world
const BLOCK := Color(0.88, 0.95, 1.0, 0.055)  # a section of a building panel, on the glass
const BUTTON := Color(0.88, 0.95, 1.0, 0.13)  # a plain button on the glass
const BUTTON_QUIET := Color(0.88, 0.95, 1.0, 0.05)  # one that steps back: Remove, Back, or anything unavailable
const LIT_ALPHA := 0.18  # the warm fill of a focused row or quiet button
const LIT_BORDER := 2
## Button type variations: a row that is pressed as a whole, and a small button that steps back.
const ROW_BUTTON := "RowButton"
const QUIET_BUTTON := "QuietButton"
const QUIET_SIZE := 14
const DIALOG_TEXT_SIZE := 14
const DIALOG_TITLE_SIZE := 22
const ON_SUN := Color(0.11, 0.08, 0.03)  # text on an amber button
const HUD_SHADE := Color(0.04, 0.08, 0.13)  # the soft wash behind HUD text with no frame, see `draw_fade_box`
## Tints for the little planet badges, picked by button index.
const BADGE_COLORS: Array[Color] = [
	Color(0.32, 0.86, 0.78), Color(1.0, 0.72, 0.38), Color(1.0, 0.48, 0.42),
	Color(0.74, 0.62, 1.0), Color(0.55, 0.85, 0.42), Color(0.45, 0.72, 1.0)]
const BADGE_RADIUS := 17.0  # a 34 px badge
const RING_TILT := -0.38  # radians
const RING_X := 1.4  # ring half width in badge radii
const RING_Y := 0.4  # ring half height in badge radii
const TERMINATOR := 0.38  # width of the shadow arc, in radii
const LIGHT_ANGLE := -0.6  # direction of the sun on a badge
const ARC_STEPS := 28
const MAX_CACHED_SHAPES := 64  # animated sizes add a shape per step, so the cache starts over at this many
## Time of day (hours) to sky colours (top, bottom), for the postcards and the colony card.
const SKY_KEYS: Array[Dictionary] = [
	{"h": 0.0, "top": Color(0.04, 0.05, 0.16), "bottom": Color(0.1, 0.12, 0.3)},
	{"h": 5.0, "top": Color(0.05, 0.06, 0.18), "bottom": Color(0.14, 0.14, 0.34)},
	{"h": 7.0, "top": Color(0.32, 0.3, 0.55), "bottom": Color(1.0, 0.5, 0.4)},
	{"h": 10.0, "top": Color(0.22, 0.52, 0.82), "bottom": Color(0.5, 0.86, 0.9)},
	{"h": 15.0, "top": Color(0.2, 0.5, 0.8), "bottom": Color(0.55, 0.85, 0.88)},
	{"h": 18.0, "top": Color(0.35, 0.3, 0.55), "bottom": Color(1.0, 0.7, 0.36)},
	{"h": 20.0, "top": Color(0.06, 0.07, 0.2), "bottom": Color(0.2, 0.15, 0.34)},
	{"h": 24.0, "top": Color(0.04, 0.05, 0.16), "bottom": Color(0.1, 0.12, 0.3)}]

static var _fonts := {}  # Vector2(spacing, bold) -> FontVariation
static var _shapes := {}  # Vector4(width, height, radius, steps) -> outline of that rounded rectangle at the origin


## The built-in font with extra letter spacing. Shared, so its glyphs are shaped once: do not change the result.
static func font(spacing := 0, bold := 0.0) -> FontVariation:
	var key := Vector2(spacing, bold)
	if not _fonts.has(key):
		var f := FontVariation.new()
		f.base_font = ThemeDB.fallback_font
		f.spacing_glyph = spacing
		f.variation_embolden = bold
		_fonts[key] = f
	return _fonts[key]


static func make() -> Theme:
	var t := Theme.new()
	t.default_font = font(2)
	t.default_font_size = 20

	# NeonButton draws itself, so the button boxes are empty.
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		t.set_stylebox(state, "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", TEXT)
	t.set_font("font", "Button", font(3, 0.3))
	t.set_font_size("font_size", "Button", 24)

	t.set_color("font_color", "Label", TEXT)

	# Unlike NeonButton these have boxes. The focus box lies over the resting one; `focus_on_hover` lets the mouse move it.
	var lit := flat_box(Color(SUN, LIT_ALPHA), UiSpace.RADIUS_CONTROL)
	lit.border_color = SUN
	lit.set_border_width_all(LIT_BORDER)
	for variation: String in [ROW_BUTTON, QUIET_BUTTON]:
		t.set_type_variation(variation, "Button")
		var rest := flat_box(BUTTON, UiSpace.RADIUS_CONTROL) if variation == ROW_BUTTON \
			else flat_box(BUTTON_QUIET, UiSpace.RADIUS_CONTROL, UiSpace.L)
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			t.set_stylebox(state, variation, rest)
		t.set_stylebox("focus", variation, lit)
	for color in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(color, QUIET_BUTTON, DIM)
	t.set_font("font", QUIET_BUTTON, font(2, 0.3))
	t.set_font_size("font_size", QUIET_BUTTON, QUIET_SIZE)

	# GlassPanel paints the panel (gradient, rim, sweep); the box only carries the margins.
	var panel := StyleBoxEmpty.new()
	panel.set_content_margin_all(UiSpace.L)
	t.set_stylebox("panel", "PanelContainer", panel)

	for name in ["CheckButton", "CheckBox"]:
		t.set_stylebox("normal", name, StyleBoxEmpty.new())
		t.set_stylebox("hover", name, StyleBoxEmpty.new())
		t.set_stylebox("pressed", name, StyleBoxEmpty.new())
		t.set_stylebox("hover_pressed", name, StyleBoxEmpty.new())
		var f := StyleBoxFlat.new()
		f.draw_center = false
		f.border_color = SUN * Color(1, 1, 1, 0.7)
		f.border_width_bottom = 1
		t.set_stylebox("focus", name, f)
		t.set_font("font", name, font(3))
		t.set_color("font_color", name, TEXT)
		t.set_color("font_hover_color", name, Color.WHITE)
		t.set_color("font_focus_color", name, Color.WHITE)
		t.set_color("font_pressed_color", name, Color.WHITE)
		t.set_color("font_hover_pressed_color", name, Color.WHITE)

	var track := StyleBoxFlat.new()
	track.bg_color = Color(1, 1, 1, 0.12)
	track.content_margin_top = UiSpace.TIGHT
	track.content_margin_bottom = UiSpace.TIGHT
	t.set_stylebox("slider", "HSlider", track)
	var fill := StyleBoxFlat.new()
	fill.bg_color = SUN
	fill.content_margin_top = UiSpace.TIGHT
	fill.content_margin_bottom = UiSpace.TIGHT
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	return t


## `make` for an in-game dialog with fields and several small buttons: the buttons and fields get boxes, and the text is
## dialog sized. The vertical margins stay 0, so a control's minimum size sets its height.
static func make_dialog() -> Theme:
	var t := make()
	t.default_font = font()
	t.default_font_size = DIALOG_TEXT_SIZE
	var rest := flat_box(BUTTON, UiSpace.RADIUS_CONTROL, UiSpace.S)
	var hover := flat_box(Color(BUTTON, BUTTON.a + 0.08), UiSpace.RADIUS_CONTROL, UiSpace.S)
	var down := flat_box(Color(SUN, LIT_ALPHA), UiSpace.RADIUS_CONTROL, UiSpace.S)  # also a picked toggle
	down.border_color = SUN
	down.set_border_width_all(LIT_BORDER)
	var focus := down.duplicate() as StyleBoxFlat
	focus.draw_center = false
	var off := flat_box(BUTTON_QUIET, UiSpace.RADIUS_CONTROL, UiSpace.S)
	for entry: Array in [["normal", rest], ["hover", hover], ["pressed", down], ["hover_pressed", down],
			["disabled", off], ["focus", focus]]:
		t.set_stylebox(entry[0], "Button", entry[1])
	for color: String in ["font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(color, "Button", TEXT)
	t.set_color("font_disabled_color", "Button", DIM)
	t.set_font("font", "Button", font())
	t.set_font_size("font_size", "Button", DIALOG_TEXT_SIZE)
	var field := flat_box(Color(INDIGO, 0.92), UiSpace.RADIUS_CONTROL, UiSpace.S, UiSpace.TIGHT)
	t.set_stylebox("normal", "LineEdit", field)
	t.set_stylebox("read_only", "LineEdit", field)
	t.set_stylebox("focus", "LineEdit", focus)
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", DIM)
	t.set_color("font_uneditable_color", "LineEdit", DIM)
	return t


## Text label with the menu fonts.
static func label(text: String, size := 20, color := TEXT, spacing := 2, bold := 0.0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(spacing, bold))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


## A flat rounded box; `side` and `above` are the margins round what it holds.
static func flat_box(fill: Color, radius: int, side := 0.0, above := 0.0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(radius)
	box.content_margin_left = side
	box.content_margin_right = side
	box.content_margin_top = above
	box.content_margin_bottom = above
	return box


## The mouse takes the focus it passes over, so only one button is lit.
static func focus_on_hover(button: Button) -> void:
	button.mouse_entered.connect(button.grab_focus)


## A full-width button holding `content`, which the mouse passes through: a click anywhere in the row presses it.
static func row_button(content: Control) -> Button:
	var row := Button.new()
	row.theme_type_variation = ROW_BUTTON
	focus_on_hover(row)
	var pad := MarginContainer.new()
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_theme_constant_override("margin_left", UiSpace.L)
	pad.add_theme_constant_override("margin_right", UiSpace.L)
	pad.add_theme_constant_override("margin_top", UiSpace.MID)
	pad.add_theme_constant_override("margin_bottom", UiSpace.MID)
	pad.add_child(content)
	row.add_child(pad)
	pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	# A Button does not grow with its children.
	var fit := func() -> void: row.custom_minimum_size.y = pad.get_combined_minimum_size().y
	pad.minimum_size_changed.connect(fit)
	fit.call()
	return row


## A small dim button for putting something off.
static func quiet_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.theme_type_variation = QUIET_BUTTON
	button.custom_minimum_size.y = UiSpace.CONTROL_H
	focus_on_hover(button)
	return button


## The key or gamepad button named `key`, as a light cap.
static func key_cap(key: String, size: int) -> PanelContainer:
	var cap := PanelContainer.new()
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap.add_theme_stylebox_override("panel", flat_box(TEXT, UiSpace.RADIUS_CONTROL, UiSpace.S))
	var name_label := label(key, size, INDIGO, 0, 0.6)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.add_child(name_label)
	return cap


## An icon in a `side` px square, for `ModelIcons.icon_for` to fill.
static func picture(side: float) -> TextureRect:
	var out := TextureRect.new()
	out.custom_minimum_size = Vector2(side, side)
	out.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	out.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return out


## A row or column with `gap` px between its children, which lets the mouse through.
static func stack(box: BoxContainer, gap: int) -> BoxContainer:
	box.add_theme_constant_override("separation", gap)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return box


## Sky colours for a time of day: [top, bottom].
static func sky(minutes: int) -> Array[Color]:
	var h := float(minutes) / 60.0
	for i in range(1, SKY_KEYS.size()):
		var a := SKY_KEYS[i - 1]
		var b := SKY_KEYS[i]
		if h <= float(b.h):
			var k := inverse_lerp(float(a.h), float(b.h), h)
			var top: Color = a.top
			var bottom: Color = a.bottom
			return [top.lerp(b.top, k), bottom.lerp(b.bottom, k)]
	return [SKY_KEYS[0].top, SKY_KEYS[0].bottom]


## 1.0 deep in the night, 0.0 in daylight (for stars and window lights).
static func nightness(minutes: int) -> float:
	var h := float(minutes) / 60.0
	return clampf(maxf(1.0 - absf(h - 0.0) / 5.0, 1.0 - absf(h - 24.0) / 4.0), 0.0, 1.0)


## Points of a rounded rectangle, clockwise from the top left (after the corner).
static func rounded_points(r: Rect2, radius: float, steps := 8) -> PackedVector2Array:
	var key := Vector4(r.size.x, r.size.y, radius, steps)
	if not _shapes.has(key):
		if _shapes.size() >= MAX_CACHED_SHAPES:
			_shapes.clear()
		_shapes[key] = _rounded_shape(Rect2(Vector2.ZERO, r.size), radius, steps)
	return Transform2D(0.0, r.position) * (_shapes[key] as PackedVector2Array)


static func _rounded_shape(r: Rect2, radius: float, steps: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	radius = clampf(radius, 0.0, minf(r.size.x, r.size.y) * 0.5)
	var corners := [
		[Vector2(r.end.x - radius, r.position.y + radius), -PI / 2.0],
		[Vector2(r.end.x - radius, r.end.y - radius), 0.0],
		[Vector2(r.position.x + radius, r.end.y - radius), PI / 2.0],
		[Vector2(r.position.x + radius, r.position.y + radius), PI]]
	for c: Array in corners:
		for i in steps + 1:
			var a: float = c[1] + (PI / 2.0) * float(i) / float(steps)
			var point := (c[0] as Vector2) + Vector2(cos(a), sin(a)) * radius
			# Capsule arcs share endpoints when the radius is half a side.
			if pts.is_empty() or not pts[-1].is_equal_approx(point):
				pts.append(point)
	if pts.size() > 1 and pts[0].is_equal_approx(pts[-1]):
		pts.remove_at(pts.size() - 1)
	return pts


## Fills a rounded rectangle with a vertical gradient.
static func draw_gradient_box(ci: CanvasItem, r: Rect2, radius: float, top: Color, bottom: Color) -> void:
	var pts := rounded_points(r, radius)
	var cols := PackedColorArray()
	for p in pts:
		cols.append(top.lerp(bottom, clampf((p.y - r.position.y) / maxf(r.size.y, 1.0), 0.0, 1.0)))
	ci.draw_polygon(pts, cols)


## Fills a rounded rectangle with a horizontal gradient: the frameless wash behind text over the world.
static func draw_fade_box(ci: CanvasItem, r: Rect2, radius: float, left: Color, right: Color) -> void:
	var pts := rounded_points(r, radius)
	var cols := PackedColorArray()
	for p in pts:
		cols.append(left.lerp(right, clampf((p.x - r.position.x) / maxf(r.size.x, 1.0), 0.0, 1.0)))
	ci.draw_polygon(pts, cols)


## A fully rounded bar with a horizontal gradient from `left` to `right`.
static func draw_gradient_bar(ci: CanvasItem, r: Rect2, left: Color, right: Color) -> void:
	var pts := rounded_points(r, r.size.y * 0.5, 4)
	if left == right:
		ci.draw_colored_polygon(pts, left)
		return
	var cols := PackedColorArray()
	for p in pts:
		cols.append(left.lerp(right, clampf((p.x - r.position.x) / r.size.x, 0.0, 1.0)))
	ci.draw_polygon(pts, cols)


## Solid outline along a rounded rectangle.
static func draw_rounded_outline(ci: CanvasItem, r: Rect2, radius: float, color: Color, width := 1.5) -> void:
	var pts := rounded_points(r, radius)
	pts.append(pts[0])
	ci.draw_polyline(pts, color, width, true)


## Dashed outline along a rounded rectangle.
static func draw_dashed_box(ci: CanvasItem, r: Rect2, radius: float, color: Color, width := 1.5) -> void:
	var pts := rounded_points(r, radius)
	pts.append(pts[0])
	var i := 0
	while i + 1 < pts.size():
		ci.draw_line(pts[i], pts[i + 1], color, width, true)
		i += 3  # draw two segments, skip one


## A tiny planet: shaded sphere with a tilted ring. `ring_angle` turns the ring, `glow` (0..1) lights it.
static func draw_badge(ci: CanvasItem, c: Vector2, radius: float, tint: Color, ring_angle := 0.0, glow := 0.0) -> void:
	if glow > 0.01:
		for i in 4:
			ci.draw_circle(c, radius * (1.9 - 0.25 * i), Color(tint, 0.35 * glow * 0.25))
	var ring := PackedVector2Array()
	for i in ARC_STEPS + 1:
		var a := TAU * float(i) / float(ARC_STEPS)
		ring.append(c + Vector2(cos(a) * RING_X, sin(a) * RING_Y).rotated(RING_TILT + ring_angle) * radius)
	var ring_col := Color(tint.lightened(0.35), 0.85)
	ci.draw_polyline(ring.slice(ARC_STEPS / 2), Color(ring_col, 0.4), 1.2, true)  # back half, behind the planet
	ci.draw_circle(c, radius, tint.darkened(0.72))
	var lit := PackedVector2Array()
	for i in ARC_STEPS + 1:
		var a := -PI / 2.0 + PI * float(i) / float(ARC_STEPS)
		lit.append(Vector2(cos(a), sin(a)))
	for i in ARC_STEPS + 1:
		var a := PI / 2.0 + PI * float(i) / float(ARC_STEPS)
		lit.append(Vector2(cos(a) * TERMINATOR, sin(a)))
	var pts := PackedVector2Array()
	for p in lit:
		pts.append(c + p.rotated(LIGHT_ANGLE) * radius)
	ci.draw_colored_polygon(pts, tint)
	ci.draw_arc(c, radius, 0.0, TAU, ARC_STEPS * 2, Color(tint.lightened(0.3), 0.55), 1.0, true)
	ci.draw_polyline(ring.slice(0, ARC_STEPS / 2 + 1), ring_col, 1.4, true)  # front half, over it


## A title row: a small badge planet in front of the text, in SUN.
static func title_row(text: String, size := 28, tint := SUN, badge_radius := BADGE_RADIUS * 0.7) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UiSpace.M)
	var icon := BadgeIcon.new(tint, badge_radius)
	row.add_child(icon)
	var l := label(text, size, SUN, 6, 0.4)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(l)
	return row
