class_name SpaceBackground
extends Control
## Animated menu backdrop: nebula, twinkling stars, a slowly turning planet with
## golden haze, and the odd shooting star. All procedural (shaders), no assets.

enum Layout { HERO, HORIZON }

var layout := Layout.HERO
var _space: ColorRect
var _planet: ColorRect
var _fx: Control
var _shooting: Array[Dictionary] = []
var _next_shot := 2.0
var _motes: Array[Dictionary] = []


func _init(p_layout := Layout.HERO) -> void:
	layout = p_layout


func _ready() -> void:
	resized.connect(_layout)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_space = ColorRect.new()
	_space.set_anchors_preset(PRESET_FULL_RECT)
	_space.mouse_filter = MOUSE_FILTER_IGNORE
	_space.material = _material(SPACE_SHADER)
	add_child(_space)
	_planet = ColorRect.new()
	_planet.mouse_filter = MOUSE_FILTER_IGNORE
	_planet.material = _material(PLANET_SHADER)
	add_child(_planet)
	_fx = Control.new()
	_fx.set_anchors_preset(PRESET_FULL_RECT)
	_fx.mouse_filter = MOUSE_FILTER_IGNORE
	_fx.draw.connect(_draw_fx)
	add_child(_fx)
	for i in 40:
		_motes.append({"p": Vector2(randf(), randf()), "v": randf_range(4.0, 14.0), "s": randf_range(0.8, 2.0), "a": randf_range(0.1, 0.35)})
	_layout.call_deferred()


func _material(code: String) -> ShaderMaterial:
	var s := Shader.new()
	s.code = code
	var m := ShaderMaterial.new()
	m.shader = s
	return m


func _layout() -> void:
	if _space == null:
		return
	var view := size if size.x > 0 else get_viewport_rect().size
	(_space.material as ShaderMaterial).set_shader_parameter("view_size", view)
	var center: Vector2
	var radius: float
	if layout == Layout.HERO:
		center = Vector2(view.x * 0.76, view.y * 0.74)
		radius = view.y * 0.56
	else:
		center = Vector2(view.x * 0.5, view.y * 1.78)
		radius = view.y * 1.05
	# The rect is bigger than the planet so the atmosphere glow fits around it.
	var half := radius / 0.8
	_planet.position = center - Vector2(half, half)
	_planet.size = Vector2(half, half) * 2.0


func _process(delta: float) -> void:
	var view := size
	_next_shot -= delta
	if _next_shot <= 0.0:
		_next_shot = randf_range(3.0, 7.0)
		var start := Vector2(randf_range(0.1, 0.9) * view.x, randf_range(0.0, 0.35) * view.y)
		var dir := Vector2(randf_range(-1.0, 1.0), randf_range(0.25, 0.6)).normalized()
		_shooting.append({"p": start, "d": dir, "t": 0.0})
	for s in _shooting:
		s.t += delta
		s.p += s.d * 900.0 * delta
	if not _shooting.is_empty():
		_shooting = _shooting.filter(func(s): return s.t < 0.9)
	for m in _motes:
		m.p.y -= m.v * delta / maxf(view.y, 1.0)
		m.p.x += sin(m.p.y * 12.0 + m.v) * 0.00008
		if m.p.y < 0.0:
			m.p = Vector2(randf(), 1.0)
	_fx.queue_redraw()


func _draw_fx() -> void:
	var view := size
	for s in _shooting:
		var fade: float = sin(clampf(s.t / 0.9, 0.0, 1.0) * PI)
		var tail: Vector2 = s.p - s.d * 160.0
		var pts := PackedVector2Array([tail, s.p])
		var cols := PackedColorArray([Color(1, 1, 1, 0), Color(0.9, 0.97, 1, 0.9 * fade)])
		_fx.draw_polyline_colors(pts, cols, 2.0, true)
		_fx.draw_circle(s.p, 2.0, Color(1, 1, 1, fade))
	for m in _motes:
		_fx.draw_circle(m.p * view, m.s, Color(1.0, 0.85, 0.6, m.a))


const SPACE_SHADER := """
shader_type canvas_item;
uniform vec2 view_size = vec2(1600.0, 900.0);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
	           mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0; float a = 0.5;
	for (int i = 0; i < 5; i++) { v += a * noise(p); p = p * 2.03 + vec2(3.1, 1.7); a *= 0.5; }
	return v;
}
float stars(vec2 px, float cell, float keep, float rad) {
	vec2 g = floor(px / cell);
	float h = hash(g);
	if (h < keep) return 0.0;
	vec2 c = (g + 0.2 + 0.6 * vec2(hash(g + 3.1), hash(g + 7.7))) * cell;
	float d = length(px - c);
	float tw = 0.55 + 0.45 * sin(TIME * (0.8 + h * 3.0) + h * 40.0);
	return (1.0 - smoothstep(0.0, rad, d)) * tw;
}
void fragment() {
	vec2 uv = UV;
	vec2 px = UV * view_size;
	vec3 col = mix(vec3(0.008, 0.014, 0.04), vec3(0.035, 0.025, 0.075), uv.y);
	vec2 q = uv * vec2(view_size.x / view_size.y, 1.0);
	float n = fbm(q * 1.6 + vec2(TIME * 0.006, 0.0));
	float n2 = fbm(q * 2.4 + n * 2.2 - vec2(0.0, TIME * 0.004));
	col += vec3(0.36, 0.1, 0.32) * pow(n2, 2.4) * 2.0 * (1.0 - uv.x * 0.5);
	col += vec3(0.04, 0.24, 0.36) * pow(n, 2.2) * 1.8;
	col += vec3(0.45, 0.25, 0.1) * pow(fbm(q * 3.0 + 9.0), 4.0) * 0.8 * uv.x;
	float s = stars(px, 18.0, 0.88, 1.6) * 0.9 + stars(px + 500.0, 70.0, 0.9, 2.2) + stars(px + 90.0, 160.0, 0.93, 3.2) * 1.2;
	col += vec3(0.85, 0.92, 1.0) * s;
	// Darker on the left so menu text stays readable.
	col *= mix(0.45, 1.0, smoothstep(0.05, 0.55, uv.x));
	COLOR = vec4(col, 1.0);
}
"""

const PLANET_SHADER := """
shader_type canvas_item;
uniform float spin = 0.018;
uniform vec3 light_dir = vec3(-0.78, -0.45, 0.42);

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + 0.1); p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}
float noise3(vec3 x) {
	vec3 i = floor(x); vec3 f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x),
	               mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
	           mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x),
	               mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
float fbm3(vec3 p) {
	float v = 0.0; float a = 0.5;
	for (int i = 0; i < 6; i++) { v += a * noise3(p); p = p * 2.02 + vec3(1.7, 9.2, 3.1); a *= 0.5; }
	return v;
}
vec3 rot_y(vec3 p, float a) { float c = cos(a); float s = sin(a); return vec3(c * p.x + s * p.z, p.y, -s * p.x + c * p.z); }
vec3 tilt(vec3 p) { float c = cos(0.4); float s = sin(0.4); return vec3(c * p.x - s * p.y, s * p.x + c * p.y, p.z); }

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) / 0.8;
	float r = length(p);
	vec3 L = normalize(light_dir);
	// Atmosphere glow around the disc, brighter on the sunlit side.
	float lit_side = clamp(dot(normalize(vec3(p, 0.001)), L) * 0.6 + 0.55, 0.0, 1.0);
	float g = exp(-max(r - 1.0, 0.0) * 10.0) * lit_side;
	vec4 glow = vec4(mix(vec3(0.35, 0.75, 1.0), vec3(1.0, 0.72, 0.38), 0.45), g * 0.6);
	vec4 outc = glow;
	if (r < 1.0) {
		vec3 n = vec3(p, sqrt(1.0 - r * r));
		vec3 q = rot_y(tilt(n), TIME * spin);
		float h = fbm3(q * 1.9);
		float m = fbm3(q * 3.4 + vec3(5.0));
		float sea = 0.53;
		vec3 col;
		if (h < sea) {
			col = mix(vec3(0.02, 0.12, 0.28), vec3(0.06, 0.45, 0.55), smoothstep(sea - 0.14, sea, h));
		} else {
			float t = h - sea;
			vec3 jungle = mix(vec3(0.1, 0.34, 0.2), vec3(0.24, 0.52, 0.26), m);
			vec3 dust = vec3(0.66, 0.3, 0.2);
			vec3 gold = vec3(0.95, 0.74, 0.38);
			col = mix(dust, jungle, smoothstep(0.46, 0.58, m));
			col = mix(col, gold, smoothstep(0.1, 0.17, t));
			col = mix(vec3(0.88, 0.78, 0.55), col, smoothstep(0.0, 0.015, t));
		}
		// Golden haze clouds drift faster than the ground.
		vec3 qc = rot_y(tilt(n), TIME * spin * 1.7);
		float c = fbm3(qc * vec3(2.2, 5.0, 2.2) + vec3(0.0, 0.0, TIME * 0.01));
		col = mix(col, vec3(1.0, 0.86, 0.62), smoothstep(0.45, 0.7, c) * 0.85);
		col = mix(col, vec3(0.95, 0.75, 0.5), 0.12);
		float d = dot(n, L);
		float diff = smoothstep(-0.2, 0.7, d);
		col *= mix(0.025, 1.2, diff);
		// Sun glint on oceans.
		vec3 hv = normalize(L + vec3(0.0, 0.0, 1.0));
		if (h < sea) col += vec3(1.0, 0.9, 0.7) * pow(max(dot(n, hv), 0.0), 40.0) * 0.5;
		float rim = pow(1.0 - n.z, 2.5);
		col += vec3(0.4, 0.75, 1.0) * rim * 0.7 * clamp(d + 0.35, 0.0, 1.0);
		float edge = 1.0 - smoothstep(0.992, 1.0, r);
		outc = mix(glow, vec4(col, 1.0), edge);
	}
	COLOR = outc;
}
"""
