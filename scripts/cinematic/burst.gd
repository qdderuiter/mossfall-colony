@tool
class_name Burst
extends MultiMeshInstance3D
## Bits thrown up at one moment: soil, leaves, sparks or puffs of dust. Where a bit is follows from its age alone,
## so any frame can be shown by seeking. The mesh and material decide what it looks like.

const MAX_PIECES := 120  ## The most bits one burst may throw, so a crash stays readable and cheap.
const FAR_FUTURE := 1000.0  # Seconds. Bits without a floor never land.
const LANDING_STEPS := 24  # Halvings of the search for the moment a bit lands. Exact to a millisecond.
const RISE_SHARE := 0.08  # Share of its life in which a bit reaches full strength.

@export var piece: Mesh
@export var starts := 13.5  ## Timeline second the first bit leaves.
@export var lasts := 0.2  ## Seconds over which the bits leave.
@export_range(1, 120) var pieces := 30
@export var life := 0.0  ## Seconds until a bit is gone. 0 leaves it lying.

@export_group("Throw")
@export var spawn_box := Vector3(0.6, 0.2, 0.6)  ## Half the size of the box the bits start in.
@export var throw := Vector3(4.0, 4.0, 0.0)  ## Mean speed in metres per second.
@export var spread := Vector3(2.0, 1.5, 2.0)  ## Random part of that speed.
@export var source_speed := Vector3.ZERO  ## How the source moves while the bits leave it.
@export var fall := 9.8  ## Metres per second squared. Below 0 the bits rise.
@export var drag := 0.1  ## Share of the speed the air takes per second.
@export var lands := true
@export var floor_height := 0.0

@export_group("Look")
@export var sizes := Vector2(0.06, 0.18)
@export var growth := 1.0  ## Size at the end of its life, against the size at the start.
@export var spin := 7.0  ## Radians per second.
@export var from_color := Color.WHITE
@export var to_color := Color.WHITE  ## Each bit takes one colour between the two.
@export_range(0.0, 1.0) var strength := 1.0  ## Alpha, for materials that use it.

var _bits: Array[Bit] = []


class Bit:
	var delay: float
	var origin: Vector3
	var speed: Vector3
	var axis: Vector3
	var turn: float  # Radians it starts at.
	var spin: float
	var size: float
	var color: Color
	var lands_after: float


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(name)
	for i in mini(pieces, MAX_PIECES):
		_bits.append(_make_bit(rng))
	# The camera looks along -Z, so the far bits come first and the near ones cover them.
	_bits.sort_custom(func(a: Bit, b: Bit) -> bool: return a.origin.z < b.origin.z)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = piece
	multimesh.instance_count = _bits.size()


func show_at(clock: float) -> void:
	for i in _bits.size():
		var bit := _bits[i]
		var age := clock - starts - bit.delay
		if age < 0.0 or (life > 0.0 and age >= life):
			multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), bit.origin))
			continue
		var moving := minf(age, bit.lands_after)
		var share := age / life if life > 0.0 else 0.0
		# Puffs swell fast and then slow down.
		var size := bit.size * lerpf(1.0, growth, sqrt(share))
		var pose := Basis(bit.axis, bit.turn + bit.spin * moving).scaled(Vector3.ONE * size)
		multimesh.set_instance_transform(i, Transform3D(pose, bit.origin + _travel(bit.speed, moving)))
		var color := bit.color
		color.a = strength * minf(share / RISE_SHARE, 1.0) * pow(1.0 - share, 1.5) if life > 0.0 else strength
		multimesh.set_instance_color(i, color)


func _make_bit(rng: RandomNumberGenerator) -> Bit:
	var bit := Bit.new()
	bit.delay = lasts * rng.randf()
	bit.origin = _random_in(rng, spawn_box) + source_speed * bit.delay
	bit.speed = throw + Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * spread
	bit.axis = Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
	bit.turn = rng.randf() * TAU
	bit.spin = rng.randf_range(0.3, 1.0) * spin
	bit.size = lerpf(sizes.x, sizes.y, pow(rng.randf(), 2.0))
	bit.color = from_color.lerp(to_color, rng.randf())
	bit.lands_after = _landing(bit) if lands else FAR_FUTURE
	return bit


## Distance covered after `age` seconds with a steady pull and air that slows the bit down.
func _travel(speed: Vector3, age: float) -> Vector3:
	var falling := Vector3.DOWN * fall / drag  # The speed at which air and pull are in balance.
	return falling * age + (speed - falling) * (1.0 - exp(-drag * age)) / drag


func _landing(bit: Bit) -> float:
	var ground := floor_height - bit.origin.y
	var early := maxf(bit.speed.y, 0.0) / maxf(fall, 0.01) * 0.5  # Still on its way up.
	var late := 10.0
	for i in LANDING_STEPS:
		var middle := (early + late) / 2.0
		if _travel(bit.speed, middle).y > ground:
			early = middle
		else:
			late = middle
	return late


func _random_in(rng: RandomNumberGenerator, half: Vector3) -> Vector3:
	return Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * half
