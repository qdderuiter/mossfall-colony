class_name WorldLight
extends Node3D
## The sun and the environment (sky colour, ambient light, tone mapping) of the 3D world.
## `set_daylight()` follows the game clock: 0 is night, 1 is full day. The sun keeps one
## direction for now; a rotating sun is phase G.

const SUN_YAW := -135.0  # light travels toward the lower right of the screen
const SUN_PITCH_DAY := -52.0
const SUN_PITCH_LOW := -14.0
const DAY_SUN := Color(1.0, 0.96, 0.86)
const DUSK_SUN := Color(1.0, 0.55, 0.28)
const SUN_ENERGY := 1.2  # strong enough to keep ivory tops from going flat grey
const DAY_SKY := Color(0.45, 0.62, 0.72)
const NIGHT_SKY := Color(0.05, 0.07, 0.14)
const DAY_AMBIENT := Color(0.62, 0.76, 0.92)  # sky blue so shade reads blue-grey, not black
const NIGHT_AMBIENT := Color(0.30, 0.34, 0.62)  # moonlight fill
const DAY_AMBIENT_ENERGY := 0.8  # below the sun so cast shadows stay visible
const NIGHT_AMBIENT_ENERGY := 0.48
const SHADOW_DISTANCE := 45.0  # metres; the camera sees about 20
const SHADOW_BLUR := 1.5
const SHADOW_OPACITY := 0.85
const SHADOW_BIAS := 0.04  # small: no acne, but feet stay attached (no peter-panning)
const SHADOW_NORMAL_BIAS := 1.2
const TONEMAP_MODE := Environment.TONE_MAPPER_ACES
const TONEMAP_EXPOSURE := 0.9
const TONEMAP_WHITE := 4.0  # white point: higher keeps ivory highlights from clipping
const SATURATION := 1.15  # ACES desaturates a little; paint colour back
const SSAO_RADIUS := 0.9  # metres, contact darkening at feet and foundations
const SSAO_INTENSITY := 2.0
const SSAO_POWER := 1.5
const SSIL_INTENSITY := 0.5  # bounced colour in the shade

const HAZE_SUN_DIM := 0.6  # share of sun energy a full haze takes away
const HAZE_AMBIENT_MIX := 0.8  # how far a full haze pulls sky and ambient light toward its colour

var sun: DirectionalLight3D
var env: Environment
var haze_color := Color.WHITE  # weather tint (Weather.haze); strength 0 = clear
var haze_strength := 0.0
var _daylight := 1.0


func _ready() -> void:
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = SHADOW_DISTANCE
	sun.shadow_blur = SHADOW_BLUR
	sun.shadow_opacity = SHADOW_OPACITY
	sun.shadow_bias = SHADOW_BIAS
	sun.shadow_normal_bias = SHADOW_NORMAL_BIAS
	add_child(sun)
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = TONEMAP_MODE
	env.tonemap_exposure = TONEMAP_EXPOSURE
	env.tonemap_white = TONEMAP_WHITE
	env.adjustment_enabled = true
	env.adjustment_saturation = SATURATION
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.ssao_enabled = true  # Forward+ only; the Compatibility renderer ignores it
	env.ssao_radius = SSAO_RADIUS
	env.ssao_intensity = SSAO_INTENSITY
	env.ssao_power = SSAO_POWER
	env.ssil_enabled = true  # Forward+ only
	env.ssil_intensity = SSIL_INTENSITY
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)
	set_daylight(1.0)


## Tints sun, sky and ambient light for a dust storm (strength 0..1); 0 puts everything back.
func set_haze(color: Color, strength: float) -> void:
	if is_equal_approx(strength, haze_strength) and color == haze_color:
		return
	haze_color = color
	haze_strength = strength
	set_daylight(_daylight)


func set_daylight(light: float) -> void:
	_daylight = light
	var day := smoothstep(0.0, 0.35, light)
	sun.light_color = DUSK_SUN.lerp(DAY_SUN, smoothstep(0.15, 0.8, light))
	sun.light_energy = SUN_ENERGY * day
	sun.shadow_enabled = day > 0.02
	sun.rotation_degrees = Vector3(lerpf(SUN_PITCH_LOW, SUN_PITCH_DAY, light), SUN_YAW, 0.0)
	env.background_color = NIGHT_SKY.lerp(DAY_SKY, light)
	env.ambient_light_color = NIGHT_AMBIENT.lerp(DAY_AMBIENT, light)
	env.ambient_light_energy = lerpf(NIGHT_AMBIENT_ENERGY, DAY_AMBIENT_ENERGY, light)
	if haze_strength > 0.0:
		sun.light_color = sun.light_color.lerp(haze_color, haze_strength)
		sun.light_energy *= 1.0 - HAZE_SUN_DIM * haze_strength
		env.background_color = env.background_color.lerp(haze_color, haze_strength * HAZE_AMBIENT_MIX)
		env.ambient_light_color = env.ambient_light_color.lerp(haze_color, haze_strength * HAZE_AMBIENT_MIX)
