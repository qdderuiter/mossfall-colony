class_name WeatherFx
extends Node3D
## What the weather looks like around the camera: falling rain, wet ground, the morning fog veil and the
## storm wind in the foliage. The rules live in `Weather`; this only reads them.

const VEIL_SHADER := preload("res://scripts/world/fog_veil.gdshader")

## One emitter, the most drops ever alive. Cost at 1600x900 on an RX 6650 XT: +0.04 ms GPU, under +0.01 ms CPU
## per frame (the ticket allows 0.8 ms).
const RAIN_DROPS := 400
const RAIN_BOX_THICKNESS_M := 0.1  # half height of the emission box: a thin sheet of sky
const RAIN_HEIGHT_M := 9.0  # drops start this far above the camera focus
const RAIN_SPEED_M := 16.0  # metres per second
const DROP_SIZE_M := Vector2(0.025, 0.5)  # a thin streak
const DROP_COLOR := Color(0.78, 0.88, 1.0, 0.5)
const RAIN_AABB := AABB(Vector3(-45.0, -15.0, -35.0), Vector3(90.0, 30.0, 70.0))  # covers the widest zoom

const FOG_CLEAR_M := 3.5  # metres round the screen centre that stay clear
const FOG_FULL_M := 12.0  # metres from the centre where the veil is thickest
const FOG_DAY := Color(0.86, 0.89, 0.92)
const FOG_DARK := Color(0.30, 0.36, 0.50)  # fog before sunrise, so it does not shine in the dark
const FOG_LAYER := 0  # above the 3D world, below every HUD layer

const WIND_CALM := 0.03  # metres of peak foliage travel (the `wind_strength` shader global)
const WIND_STORM := 0.08

var camera: CameraRig
var terrain: TerrainView
var rain: GPUParticles3D
var veil: ColorRect
var _rain_box: ParticleProcessMaterial
var _veil_material: ShaderMaterial
var _wind := WIND_CALM


func _ready() -> void:
	_build_rain()
	_build_veil()
	# The global outlives a scene reload, so a run loaded after a storm starts calm again.
	RenderingServer.global_shader_parameter_set("wind_strength", WIND_CALM)


func _process(_delta: float) -> void:
	var rain_strength := Weather.intensity_now("rain")
	terrain.set_wetness(rain_strength)
	rain.emitting = rain_strength > 0.0
	rain.visible = rain.emitting
	rain.amount_ratio = rain_strength
	rain.speed_scale = 0.0 if GameClock.is_paused() else 1.0  # like anim_time: no speed-up at 2x to 5x
	if rain.emitting:
		_follow_camera()
	_update_veil(Weather.intensity_now("fog"))
	var wind := lerpf(WIND_CALM, WIND_STORM, Weather.storm_now())
	if wind != _wind:  # written on change only, so a screenshot's wind_strength= preview survives calm weather
		_wind = wind
		RenderingServer.global_shader_parameter_set("wind_strength", wind)


## Centres the emitter over the visible ground. A drop high up shows further up the screen than the spot it
## falls on, so the box sits half the fall height "down-screen" of the focus.
func _follow_camera() -> void:
	var pitch := deg_to_rad(CameraRig.PITCH_DEG)
	var focus := Space.to_3d(camera.focus_px())
	var view := get_viewport().get_visible_rect().size
	var half_w := camera.size * view.x / maxf(view.y, 1.0) * 0.5
	var half_d := camera.size / sin(pitch) * 0.5
	rain.position = focus + Vector3(0.0, RAIN_HEIGHT_M, RAIN_HEIGHT_M * 0.5 / tan(pitch))
	_rain_box.emission_box_extents = Vector3(half_w, RAIN_BOX_THICKNESS_M, half_d)


func _update_veil(strength: float) -> void:
	veil.visible = strength > 0.0
	if not veil.visible:
		return
	var view := get_viewport().get_visible_rect().size
	_veil_material.set_shader_parameter("strength", strength)
	_veil_material.set_shader_parameter("aspect", view.x / maxf(view.y, 1.0))
	# The shader measures in screen heights and `camera.size` is the screen height in metres.
	_veil_material.set_shader_parameter("clear_radius", FOG_CLEAR_M / camera.size)
	_veil_material.set_shader_parameter("full_radius", FOG_FULL_M / camera.size)
	_veil_material.set_shader_parameter("fog_color", FOG_DARK.lerp(FOG_DAY, GameClock.daylight()))


func _build_rain() -> void:
	var drop_material := StandardMaterial3D.new()
	drop_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	drop_material.albedo_color = DROP_COLOR
	var drop := QuadMesh.new()
	drop.size = DROP_SIZE_M
	drop.material = drop_material
	_rain_box = ParticleProcessMaterial.new()
	_rain_box.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_rain_box.direction = Vector3.DOWN
	_rain_box.spread = 0.0
	_rain_box.gravity = Vector3.ZERO
	_rain_box.initial_velocity_min = RAIN_SPEED_M
	_rain_box.initial_velocity_max = RAIN_SPEED_M
	rain = GPUParticles3D.new()
	rain.name = "Rain"
	rain.amount = RAIN_DROPS
	rain.lifetime = RAIN_HEIGHT_M / RAIN_SPEED_M  # a drop dies as it reaches the ground
	rain.preprocess = rain.lifetime  # already falling on the first frame
	rain.local_coords = false  # drops stay where they fall while the camera moves on
	rain.visibility_aabb = RAIN_AABB
	rain.process_material = _rain_box
	rain.draw_pass_1 = drop
	rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rain.emitting = false
	add_child(rain)


func _build_veil() -> void:
	var layer := CanvasLayer.new()
	layer.layer = FOG_LAYER
	add_child(layer)
	_veil_material = ShaderMaterial.new()
	_veil_material.shader = VEIL_SHADER
	veil = ColorRect.new()
	veil.name = "FogVeil"
	veil.material = _veil_material
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.visible = false
	layer.add_child(veil)
