class_name RoverModel
extends Node3D
## The rover's model (#325) with its headlight beams, which come on whenever the daylight fades. The front is +Z, the
## ground is y = 0.

const HEADLIGHT_MATERIAL := "emit_headlight"
const WHEEL_RADIUS_M := 0.4  # as built in tools/blender/vehicle_models.py
const LAMP_AT := Vector3(0.44, 0.66, 1.2)  # metres; the right headlamp, just ahead of its lens in the model
const BEAM_RANGE := 9.0  # metres
const BEAM_ANGLE := 32.0  # degrees from the beam's middle to its edge
const BEAM_ENERGY := 4.0
const BEAM_TILT := -14.0  # degrees: the beams point a little down, so they light the ground ahead
const LAMP_COLOR := Color(1.0, 0.93, 0.7)

var lights_on := false
var _beams: Array[SpotLight3D] = []
var _wheels: Array[Node3D] = []
var _lamps: Array[Dictionary] = []  # {mesh, surface} of each headlight lens


func _init() -> void:
	var model := ModelLoader.instance(Buildings.def(Rover.ID).model)
	add_child(model)
	_wheels.assign(model.find_children("anim_wheel_*", "Node3D", true, false))
	for mi in ModelLoader.mesh_instances(model):
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i)
			if mat.resource_name == HEADLIGHT_MATERIAL:
				mi.set_surface_override_material(i, mat.duplicate())  # so switching one rover leaves the others alone
				_lamps.append({"mesh": mi, "surface": i})
	for x: float in [-1.0, 1.0]:
		var beam := SpotLight3D.new()
		beam.position = Vector3(x * LAMP_AT.x, LAMP_AT.y, LAMP_AT.z)
		beam.rotation_degrees = Vector3(BEAM_TILT, 180.0, 0.0)  # a spot light shines along -Z
		beam.spot_range = BEAM_RANGE
		beam.spot_angle = BEAM_ANGLE
		beam.light_color = LAMP_COLOR
		beam.light_energy = BEAM_ENERGY
		beam.visible = false
		add_child(beam)
		_beams.append(beam)


func _ready() -> void:
	refresh_lights()


func _process(_delta: float) -> void:
	refresh_lights()


## Switches the headlights to match the time of day.
func refresh_lights() -> void:
	lights_on = GameClock.daylight() < 1.0  # dusk, night and dawn
	for beam in _beams:
		beam.visible = lights_on
	for lamp in _lamps:
		# the active material: the building view swaps in its own copy to drive emit_* materials
		var mat: StandardMaterial3D = (lamp.mesh as MeshInstance3D).get_active_material(lamp.surface)
		mat.emission_enabled = lights_on


## Turns the wheels for `metres` driven forward, without slipping.
func roll(metres: float) -> void:
	for wheel in _wheels:
		wheel.rotate_x(metres / WHEEL_RADIUS_M)


## The headlight beams, for checks.
func beams() -> Array[SpotLight3D]:
	return _beams


## The wheel pivots, for checks.
func wheels() -> Array[Node3D]:
	return _wheels
