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
const SUN_ENERGY := 1.15
const DAY_SKY := Color(0.45, 0.62, 0.72)
const NIGHT_SKY := Color(0.05, 0.07, 0.14)
const DAY_AMBIENT := Color(0.58, 0.72, 0.85)
const NIGHT_AMBIENT := Color(0.30, 0.34, 0.62)  # moonlight fill
const DAY_AMBIENT_ENERGY := 1.0
const NIGHT_AMBIENT_ENERGY := 0.38
const SHADOW_DISTANCE := 45.0  # metres; the camera sees about 20
const SHADOW_BLUR := 2.0
const SHADOW_OPACITY := 0.75

var sun: DirectionalLight3D
var env: Environment


func _ready() -> void:
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = SHADOW_DISTANCE
	sun.shadow_blur = SHADOW_BLUR
	sun.shadow_opacity = SHADOW_OPACITY
	add_child(sun)
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.7
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.ssao_enabled = true  # Forward+ only; the Compatibility renderer ignores it
	env.ssao_radius = 1.2
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)
	set_daylight(1.0)


func set_daylight(light: float) -> void:
	var day := smoothstep(0.0, 0.35, light)
	sun.light_color = DUSK_SUN.lerp(DAY_SUN, smoothstep(0.15, 0.8, light))
	sun.light_energy = SUN_ENERGY * day
	sun.shadow_enabled = day > 0.02
	sun.rotation_degrees = Vector3(lerpf(SUN_PITCH_LOW, SUN_PITCH_DAY, light), SUN_YAW, 0.0)
	env.background_color = NIGHT_SKY.lerp(DAY_SKY, light)
	env.ambient_light_color = NIGHT_AMBIENT.lerp(DAY_AMBIENT, light)
	env.ambient_light_energy = lerpf(NIGHT_AMBIENT_ENERGY, DAY_AMBIENT_ENERGY, light)
