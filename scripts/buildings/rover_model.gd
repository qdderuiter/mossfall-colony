class_name RoverModel
extends Node3D
## Placeholder rover made in code until the vehicle model (#325) lands. The front is +Z, the ground is y = 0.
## Its headlights come on whenever the daylight fades.

const HULL_SIZE := Vector3(1.7, 0.5, 2.2)  # metres; the footprint is 2x2 cells, about 2.9 m a side
const HULL_Y := 0.62  # metres from the ground to the middle of the hull
const CAB_SIZE := Vector3(1.3, 0.55, 0.9)
const CAB_AT := Vector3(0.0, 1.14, -0.2)
const WHEEL_RADIUS := 0.4
const WHEEL_WIDTH := 0.28
const WHEEL_AT := Vector3(0.95, WHEEL_RADIUS, 0.72)  # offset of the front right wheel
const LAMP_SIZE := Vector3(0.24, 0.16, 0.08)
const LAMP_AT := Vector3(0.55, 0.68, 1.12)  # offset of the right headlamp
const BEAM_RANGE := 9.0  # metres
const BEAM_ANGLE := 32.0  # degrees from the beam's middle to its edge
const BEAM_ENERGY := 4.0
const BEAM_TILT := -14.0  # degrees: the beams point a little down, so they light the ground ahead
const LAMP_GLOW := 2.5  # emission of a lamp that is on
const HULL_COLOR := Color(0.91, 0.89, 0.83)
const TRIM_COLOR := Color(0.18, 0.2, 0.24)
const ACCENT_COLOR := Color(0.93, 0.52, 0.18)
const GLASS_COLOR := Color(0.28, 0.66, 0.78)
const LAMP_COLOR := Color(1.0, 0.93, 0.7)

var lights_on := false
var _beams: Array[SpotLight3D] = []
var _lamp_mat: StandardMaterial3D


func _init() -> void:
	_box(HULL_SIZE, Vector3(0.0, HULL_Y, 0.0), _material(HULL_COLOR))
	_box(Vector3(HULL_SIZE.x + 0.02, 0.12, HULL_SIZE.z + 0.02), Vector3(0.0, HULL_Y - 0.1, 0.0), _material(ACCENT_COLOR))
	_box(CAB_SIZE, CAB_AT, _material(GLASS_COLOR))
	_box(Vector3(CAB_SIZE.x + 0.08, 0.1, CAB_SIZE.z + 0.08), CAB_AT + Vector3(0.0, CAB_SIZE.y / 2.0, 0.0), _material(HULL_COLOR))
	var tyre := _material(TRIM_COLOR)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			var wheel := CylinderMesh.new()
			wheel.top_radius = WHEEL_RADIUS
			wheel.bottom_radius = WHEEL_RADIUS
			wheel.height = WHEEL_WIDTH
			var mi := _part(wheel, Vector3(x * WHEEL_AT.x, WHEEL_AT.y, z * WHEEL_AT.z), tyre)
			mi.rotation.z = PI / 2.0
	_lamp_mat = _material(LAMP_COLOR)
	_lamp_mat.emission = LAMP_COLOR
	_lamp_mat.emission_energy_multiplier = LAMP_GLOW
	for x: float in [-1.0, 1.0]:
		var at := Vector3(x * LAMP_AT.x, LAMP_AT.y, LAMP_AT.z)
		_box(LAMP_SIZE, at, _lamp_mat)
		var beam := SpotLight3D.new()
		beam.position = at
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
	_lamp_mat.emission_enabled = lights_on


## The headlight beams, for checks.
func beams() -> Array[SpotLight3D]:
	return _beams


func _material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.6
	return mat


func _box(size: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _part(mesh, at, mat)


func _part(mesh: PrimitiveMesh, at: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	add_child(mi)
	return mi
