@tool
class_name ReentryFire
extends Node3D
## What the air does to the falling pod: the glowing sheath, the hot shield and the light they throw on the hull.
## The Timeline moves `heat`.

const HEAT_SKIN := preload("res://scripts/cinematic/heat_glow.gdshader")
const SHIELD_DEPTH := 0.78  # Metres from the middle of the pod to the front of its shield.
const LIGHT_AHEAD := 1.5  # Metres from the middle of the pod to the lamp that stands in for the plasma.
const LIGHT_ENERGY := 1.6
const BAND_GLOW := 1.6  # Emission of the hot rings in the shield.
const FLICKER := 0.16  # The fire breathes by this share. More would read as flashing.
const FLICKER_SPEED := 7.0

@export_range(0.0, 1.0) var heat := 0.0

var _noise := FastNoiseLite.new()
var _skin := ShaderMaterial.new()
var _bands: StandardMaterial3D

@onready var _light: OmniLight3D = $Light
@onready var _sheath: MeshInstance3D = $Sheath


func _ready() -> void:
	_noise.frequency = 1.0
	_skin.shader = HEAT_SKIN
	(_sheath.material_override as ShaderMaterial).set_shader_parameter("flow_noise", VolumeNoise.texture())


## Lays the glowing skin over the pod that flies through the fire. `bands` is the material of its hot rings.
func wrap(hull: Node3D, bands: StandardMaterial3D) -> void:
	_bands = bands
	for mesh: MeshInstance3D in hull.find_children("*", "MeshInstance3D", true, false):
		mesh.material_overlay = _skin


## `wind` points from the shield toward the wake.
func show_at(clock: float, wind: Vector3) -> void:
	visible = heat > 0.0
	var breath := 1.0 + FLICKER * _noise.get_noise_1d(clock * FLICKER_SPEED) * 2.0
	_bands.emission_energy_multiplier = BAND_GLOW * heat * breath
	_skin.set_shader_parameter("wind", wind)
	_skin.set_shader_parameter("heat", heat)
	_skin.set_shader_parameter("flicker", breath)
	_light.global_position = global_position - wind * LIGHT_AHEAD
	_light.light_energy = LIGHT_ENERGY * heat * breath
	var sheath := _sheath.material_override as ShaderMaterial
	sheath.set_shader_parameter("nose", global_position - wind * SHIELD_DEPTH)
	sheath.set_shader_parameter("wind", wind)
	sheath.set_shader_parameter("heat", heat)
	sheath.set_shader_parameter("clock", clock)
