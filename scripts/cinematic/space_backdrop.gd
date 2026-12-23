@tool
class_name SpaceBackdrop
extends Node3D
## Orbital set for the intro: planet, clouds, air, stars and sun. Each shot places it with `dress`. Run the
## scene directly for a standalone lighting study from crescent to half phase.

const PREVIEW_FOV := 48.0
const HALF_YAW := -101.0
const SUNRISE_SECONDS := 8.0
const RIM_FROM := Vector3(0.75, 0.55, -0.72)  # Where the rim light comes from in camera space, behind the pod.
const BOUNCE_ENERGY := 0.95  # Planet light on a hull hanging just above the full day side.
const UMBRA_SOFTNESS := 0.09  # Width of the planet's shadow edge at the pod, in planet radii.

var sunlight := Vector3.FORWARD  # Unit vector from the planet to the sun.

@onready var _sun: DirectionalLight3D = $Sun
@onready var _rim: DirectionalLight3D = $PodRim
@onready var _bounce: DirectionalLight3D = $PlanetBounce
@onready var _planet: MeshInstance3D = $Planet
@onready var _sun_energy := _sun.light_energy
@onready var _shells: Array[MeshInstance3D] = [_planet, $Planet/Clouds, $Planet/Air]


func _ready() -> void:
	if not Engine.is_editor_hint() and get_tree().current_scene == self:
		_preview()
	_sync_light()


func _process(_delta: float) -> void:
	_sync_light()


## Puts the planet and sun in place for one frame. `sun_angles` is pitch and yaw in degrees.
func dress(planet_at: Vector3, planet_turn: Vector3, sun_angles: Vector2) -> void:
	_planet.global_position = planet_at
	_planet.rotation_degrees = planet_turn
	_sun.rotation_degrees = Vector3(sun_angles.x, sun_angles.y, 0.0)
	_sync_light()


## Lights the pod from the same sun, its planet's glow and a rim that stays behind it. Only the pod
## takes real lights, because the set shades itself.
func light_pod(pod_at: Vector3, camera: Camera3D) -> void:
	# The sun is far away, so it keeps its place on the sky as the camera moves.
	_sun.global_position = camera.global_position
	var from_planet := pod_at - _planet.global_position
	var along := from_planet.dot(sunlight)
	var from_axis := (from_planet - sunlight * along).length() / radius()
	var lit := 1.0 if along > 0.0 else smoothstep(1.0 - UMBRA_SOFTNESS, 1.0 + UMBRA_SOFTNESS, from_axis)
	_sun.light_energy = _sun_energy * lit
	_rim.look_at_from_position(pod_at, pod_at - camera.global_basis * RIM_FROM)
	_bounce.look_at_from_position(pod_at, pod_at + from_planet, Vector3.UP if absf(from_planet.normalized().y) < 0.99 else Vector3.RIGHT)
	var day_side := smoothstep(-0.5, 1.0, from_planet.normalized().dot(sunlight))
	var nearness := pow(radius() / maxf(from_planet.length(), radius()), 2.0)
	_bounce.light_energy = BOUNCE_ENERGY * day_side * nearness


## Share of the sun the camera can see past the planet, 0 to 1.
func sun_visible_from(eye: Vector3) -> float:
	var to_planet := _planet.global_position - eye
	var along := to_planet.dot(sunlight)
	if along <= 0.0:
		return 1.0
	var gap := (to_planet - sunlight * along).length() / radius()
	return smoothstep(0.985, 1.05, gap)


## Metres from the middle of the planet to the sea.
func radius() -> float:
	return (_planet.mesh as SphereMesh).radius * _planet.global_basis.x.length()


func _sync_light() -> void:
	# Directional lights shine along -Z. The shells need the vector back to the sun.
	sunlight = _sun.global_basis.z.normalized()
	for shell in _shells:
		shell.set_instance_shader_parameter("sunlight", sunlight)


func _preview() -> void:
	var camera := Camera3D.new()
	camera.fov = PREVIEW_FOV
	add_child(camera)
	var pod := (load("res://assets/models/cinematic/pod_pristine.glb") as PackedScene).instantiate() as Node3D
	pod.position = Vector3(-3.4, -1.4, -8.0)
	pod.rotation_degrees = Vector3(18, -12, -24)
	add_child(pod)
	var sunrise := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	sunrise.tween_property(_sun, "rotation_degrees:y", HALF_YAW, SUNRISE_SECONDS)
	sunrise.tween_property(camera, "position", Vector3(0.55, 0, -0.5), SUNRISE_SECONDS)
