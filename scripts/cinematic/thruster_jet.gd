@tool
class_name ThrusterJet
extends MultiMeshInstance3D
## One nozzle that blows soft puffs of gas along its local -Y. Every puff follows from the clock alone,
## so any frame of the Timeline can be shown on its own.

const LIFE := 0.9  # Seconds a puff takes to thin out.
const PUFFS := 64
const GAS_SPEED := 5.2  # Metres per second at the nozzle.
const SPREAD := 0.24  # Sideways drift as a share of the speed.
const FLASH_ENERGY := 2.6
const GAS := Color(0.55, 0.80, 1.0)
const HOT_GAS := Color(1.0, 0.86, 0.66)
const HOT_SECONDS := 0.10  # How long a puff keeps the colour of the flame.

## One burst per entry: start in Timeline seconds, length in seconds, strength from 0 to 1.
@export var bursts: Array[Vector3] = []

var _drift: Array[Vector3] = []

@onready var _flash: OmniLight3D = $Flash


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(name)
	multimesh.instance_count = PUFFS
	for i in PUFFS:
		_drift.append(Vector3(rng.randfn(0.0, SPREAD), -rng.randf_range(0.65, 1.0), rng.randfn(0.0, SPREAD)))


func show_at(clock: float) -> void:
	var push := _push_at(clock)
	_flash.light_energy = FLASH_ENERGY * push
	for i in PUFFS:
		# Each slot fires once per LIFE. Its last launch decides how strong the puff is.
		var offset := LIFE * i / PUFFS
		var age := fposmod(clock - offset, LIFE)
		var strength := _push_at(clock - age)
		var share := age / LIFE
		# Gas shoots out and slows as it spreads.
		var travel := GAS_SPEED * LIFE * (1.0 - exp(-2.4 * share)) / 2.4
		var size := lerpf(0.16, 1.35, sqrt(share)) * (0.7 + 0.3 * strength)
		multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * size), _drift[i] * travel))
		var gas := HOT_GAS.lerp(GAS, clampf(age / HOT_SECONDS, 0.0, 1.0))
		gas.a = strength * pow(1.0 - share, 2.0) * 0.42
		multimesh.set_instance_color(i, gas)


## How hard the nozzle blows, 0 to 1. Each burst snaps on and tails off.
func _push_at(clock: float) -> float:
	var push := 0.0
	for burst in bursts:
		var share := (clock - burst.x) / burst.y
		if share >= 0.0 and share < 1.0:
			push = maxf(push, burst.z * minf(share * 8.0, 1.0) * (1.0 - share * share))
	return push
