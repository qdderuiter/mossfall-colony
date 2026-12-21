@tool
extends Node3D
## Orbital set for the intro. The shot owns its camera and pod. Run the scene
## directly for a standalone lighting study from crescent to half phase.

const PREVIEW_FOV := 48.0
const HALF_YAW := -101.0
const SUNRISE_SECONDS := 8.0

@onready var _sun: DirectionalLight3D = $Sun
@onready var _planet: MeshInstance3D = $Planet
@onready var _clouds: MeshInstance3D = $Planet/Clouds


func _ready() -> void:
	if not Engine.is_editor_hint() and get_tree().current_scene == self:
		_preview()
	_sync_light()


func _process(_delta: float) -> void:
	_sync_light()


func _sync_light() -> void:
	# Directional lights shine along -Z. Both shells need the vector back to the sun.
	var sunlight := _sun.global_basis.z.normalized()
	_planet.set_instance_shader_parameter("sunlight", sunlight)
	_clouds.set_instance_shader_parameter("sunlight", sunlight)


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
