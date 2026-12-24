class_name MachineSparkle
extends RefCounted
## Now and then one running machine sparkles (#878). Using it then doubles its speed for a while; ignoring it costs
## nothing. World runs this, so on a co-op client only the host's picks show. The machine keeps its own timers.

const EVERY_MIN := 75.0  # game seconds from one sparkle to the next: about 90, but not on the clock
const EVERY_MAX := 105.0

var _world: World
var _wait := 0.0
var _rng := RandomNumberGenerator.new()


func _init(world: World) -> void:
	_world = world
	_rng.randomize()
	_wait = _next_wait()


func update(dt: float) -> void:
	_wait -= dt
	if _wait > 0.0:
		return
	_wait = _next_wait()
	var running: Array[Machine] = []
	for b: Building in _world.buildings.values():
		if b is Machine and b.status_state() == Building.State.RUNNING:
			running.append(b)
	if not running.is_empty():
		running[_rng.randi_range(0, running.size() - 1)].start_sparkle()


## Longer than a sparkle lasts, so there is never a second one.
func _next_wait() -> float:
	return _rng.randf_range(EVERY_MIN, EVERY_MAX)
