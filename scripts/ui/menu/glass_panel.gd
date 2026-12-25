class_name GlassPanel
extends PanelContainer
## Menu panel: rounded glass with a dark indigo to deep teal gradient, a warm rim light along the
## top edge and a slow light sweep. The theme's panel box only provides the margins.

const RADIUS: float = UiSpace.RADIUS_PANEL
const RIM_STEPS := 24
const SWEEP_SECONDS := 7.0  # one crossing
const SWEEP_WIDTH := 150.0
const SWEEP_BANDS := 6
const SWEEP_SLANT := 0.6  # horizontal shift per pixel of height
const SWEEP_ALPHA := 0.05
const TOP_ALPHA := 0.92

var _t := randf() * SWEEP_SECONDS


func _init() -> void:
	clip_contents = true


func _process(delta: float) -> void:
	if is_visible_in_tree():
		_t = fmod(_t + delta, SWEEP_SECONDS)
		queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	MenuTheme.draw_gradient_box(self, r, RADIUS, Color(MenuTheme.INDIGO, TOP_ALPHA), MenuTheme.DEEP)
	# Soft diagonal band crossing the panel.
	var travel := size.x + size.y * SWEEP_SLANT + SWEEP_WIDTH * 2.0
	var x := -SWEEP_WIDTH + travel * _t / SWEEP_SECONDS - size.y * SWEEP_SLANT
	for i in SWEEP_BANDS:  # stacked bands make a soft edge
		var w := SWEEP_WIDTH * (1.0 - 0.17 * i)
		var shift := (SWEEP_WIDTH - w) * 0.5
		var band := PackedVector2Array([
			Vector2(x + shift + size.y * SWEEP_SLANT, 0), Vector2(x + shift + size.y * SWEEP_SLANT + w, 0),
			Vector2(x + shift + w, size.y), Vector2(x + shift, size.y)])
		draw_colored_polygon(band, Color(1, 0.95, 0.85, SWEEP_ALPHA / float(SWEEP_BANDS)))
	# Thin outline and the warm rim light on top.
	var outline := MenuTheme.rounded_points(r.grow(-0.5), RADIUS)
	outline.append(outline[0])
	draw_polyline(outline, Color(MenuTheme.SUN, 0.14), 1.0, true)
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	for i in RIM_STEPS + 1:
		var k := float(i) / float(RIM_STEPS)
		pts.append(Vector2(lerpf(RADIUS, size.x - RADIUS, k), 1.0))
		cols.append(Color(MenuTheme.SUN, 0.85 * sin(k * PI)))
	draw_polyline_colors(pts, cols, 2.0, true)
