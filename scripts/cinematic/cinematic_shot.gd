@tool
class_name CinematicShot
extends Node3D
## One shot of the intro: a camera, the line the pod flies and how the set is dressed for it. The node name
## starts with its Timeline marker (`shot_01_approach` starts at `shot_01`). The Timeline animates these fields.

const SHAKE_DEGREES := 0.55  # Camera turn at full shake. More makes the pod hard to follow.
const SHAKE_SPEED := 9.0
const DRIFT_DEGREES := 0.05  # Every shot breathes a little, like a held camera.
const DRIFT_SPEED := 0.35

@export_group("Camera")
@export var rides_flight := false  ## Camera position and aim are offsets from the pod, not places in the shot.
@export var eye := Vector3.ZERO  ## Where the camera stands.
@export var aim := Vector3.ZERO  ## Point the camera looks at.
@export var roll := 0.0  ## Degrees.
@export_range(0.0, 1.0) var shake := 0.0

@export_group("Pod")
@export var pod_turn := Vector3.ZERO  ## Degrees.
@export var scorched := false  ## Films the pod as it looks after the fire.
@export var wind := Vector3.UP  ## Which way the air streams past the pod. Unit vector.

@export_group("Set")
@export var planet_at := Vector3.ZERO
@export var planet_turn := Vector3.ZERO  ## Degrees. Chooses the coast that faces the camera.
@export var sun_angles := Vector2(-16.0, -144.0)  ## Pitch and yaw in degrees of the light it sends out.
@export var dust_flow := Vector3.ZERO  ## Metres per second the motes stream past.
@export var dust_streak := 0.0  ## Seconds of that flow smeared into each mote.

var _noise := FastNoiseLite.new()

@onready var camera: Camera3D = $Camera
@onready var flight: FlightPath = $Flight
@onready var stage := get_node_or_null("Set") as CinematicSet  ## Null for a shot in space.


func _ready() -> void:
	_noise.frequency = 1.0  # One feature per unit, so the speeds above are in shakes per second.


## Points the camera for one moment of the Timeline.
func frame(clock: float) -> void:
	flight.draw_ribbon()
	var base := flight.pod_position() if rides_flight else global_position
	camera.look_at_from_position(base + eye, base + aim)
	var wobble := _wobble(clock * SHAKE_SPEED) * SHAKE_DEGREES * shake + _wobble(clock * DRIFT_SPEED + 40.0) * DRIFT_DEGREES
	camera.rotate_object_local(Vector3.RIGHT, deg_to_rad(wobble.x))
	camera.rotate_object_local(Vector3.UP, deg_to_rad(wobble.y))
	camera.rotate_object_local(Vector3.BACK, deg_to_rad(roll + wobble.z))


func _wobble(at: float) -> Vector3:
	return Vector3(_noise.get_noise_2d(at, 0.0), _noise.get_noise_2d(at, 50.0), _noise.get_noise_2d(at, 100.0)) * 2.0
