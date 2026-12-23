@tool
class_name IntroPod
extends Node3D
## The pod as the intro films it: the pristine model with a lit porthole, blinking lamps and thruster jets.

const NAV_PERIOD := 2.0  # Seconds between beacon pings in intro_flight.ogg.
const WARN_PERIOD := 1.25
const NAV_COLOR := Color(0.22, 0.90, 1.0)
const WARN_COLOR := Color(1.0, 0.60, 0.10)
const WINDOW_COLOR := Color(1.0, 0.70, 0.34)
const FULL_DETAIL := 16.0  # Keeps the porthole round at the size the pod has in a wide shot.
const LAMP_GLOW := 7.0  # Emission at the peak of a blink, bright enough to bloom.
const LAMP_LIGHT := 0.9  # Light a lamp throws on the hull at its peak.
const LAMP_REST := 0.06  # A lamp between blinks still shows its colour.
const WINDOW_GLOW := 1.15

@export var nav_from := 1.0  ## Timeline second of the first cyan beacon ping.
@export var warn_from := 17.6  ## Timeline second the amber warning starts.
@export_range(0.0, 1.0) var window_light := 0.0  ## Cabin light behind the porthole.

@onready var _nav := _own_material("emit_nav")
@onready var _warn := _own_material("emit_warn")
@onready var _window := _own_material("emit_pod_window")
@onready var _nav_halo: MeshInstance3D = $NavHalo
@onready var _warn_halo: MeshInstance3D = $WarnHalo
@onready var _window_halo: MeshInstance3D = $WindowHalo
@onready var _nav_light: OmniLight3D = $NavHalo/Light
@onready var _warn_light: OmniLight3D = $WarnHalo/Light
@onready var _jets: Array[Node] = $Jets.get_children()


func _ready() -> void:
	for mesh: MeshInstance3D in $Model.find_children("*", "MeshInstance3D", true, false):
		mesh.lod_bias = FULL_DETAIL


## Sets every light and puff for one moment of the Timeline.
func show_at(clock: float) -> void:
	# The beacon snaps like its ping. The warning swells, so it worries without alarming.
	var nav := _blink(clock - nav_from, NAV_PERIOD, 0.05, 5.5)
	var warn := _blink(clock - warn_from, WARN_PERIOD, 0.18, 3.2)
	_light_lamp(_nav, _nav_halo, _nav_light, NAV_COLOR, nav)
	_light_lamp(_warn, _warn_halo, _warn_light, WARN_COLOR, warn)
	_window.emission = WINDOW_COLOR
	_window.emission_energy_multiplier = WINDOW_GLOW * window_light
	_tint(_window_halo, WINDOW_COLOR, 0.30 * window_light)
	for jet: ThrusterJet in _jets:
		jet.show_at(clock)


## A pulse that rises over `attack` seconds and dies away, 0 before the first one.
func _blink(since: float, period: float, attack: float, decay: float) -> float:
	if since < -attack:
		return 0.0
	# Start the rise early, so the peak lands on the sound.
	var phase := fposmod(since + attack, period)
	return phase / attack if phase < attack else exp(-decay * (phase - attack))


func _light_lamp(lens: StandardMaterial3D, halo: MeshInstance3D, light: OmniLight3D, color: Color, power: float) -> void:
	lens.emission = color
	lens.emission_energy_multiplier = LAMP_REST + LAMP_GLOW * power
	light.light_color = color
	light.light_energy = LAMP_LIGHT * power
	_tint(halo, color, power)


func _tint(card: MeshInstance3D, color: Color, power: float) -> void:
	card.set_instance_shader_parameter("tint", Color(color, power))
	card.visible = power > 0.001


## Gives this pod its own copy of an imported material, because the glb shares it with every other pod.
func _own_material(material_name: String) -> StandardMaterial3D:
	for mesh: MeshInstance3D in $Model.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			var material := mesh.mesh.surface_get_material(i) as StandardMaterial3D
			if material.resource_name == material_name:
				var copy := material.duplicate() as StandardMaterial3D
				copy.emission_enabled = true
				mesh.set_surface_override_material(i, copy)
				return copy
	push_error("The pod model has no material named %s" % material_name)
	return StandardMaterial3D.new()
