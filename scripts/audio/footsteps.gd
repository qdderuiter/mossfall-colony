class_name Footsteps
extends AudioStreamPlayer
## Plays a footstep every STRIDE pixels walked, with a sound that depends on the
## ground under the colonist (dust, grass, rock, sand).

const DIR := "res://assets/audio/"
const STRIDE := 46.0  # pixels walked per step
const VARIANTS := 3
const STEP_DB := -18.0  # softer natural level (#417)
const VOL_JITTER_MIN := -2.5
const VOL_JITTER_MAX := 1.5
const PITCH_MIN := 0.88
const PITCH_MAX := 1.14
const MIN_STEP_INTERVAL := 0.18  # real seconds: prevents robotic double-triggering (#417)
const SURFACE := {
	WorldGen.Region.RED_PLAINS: "dust",
	WorldGen.Region.JUNGLE: "grass",
	WorldGen.Region.HIGHLANDS: "rock",
	WorldGen.Region.SHORE: "sand",
}

var _walked := 0.0
var _last_step_ms := -1000
var _last_variant := -1
var _streams := {}  # "dust_0" -> AudioStreamWAV


func _ready() -> void:
	GameSettings.ensure_buses()
	bus = GameSettings.BUS_SFX
	volume_db = STEP_DB


## Call each physics frame with the distance moved and the region under the feet.
func walk(distance: float, region: int, now_ms: int = -1) -> bool:
	if GameClock.is_paused() or GameClock.menu_freezes_world():
		return false
	_walked += distance
	if _walked < STRIDE:
		return false
	var t_ms := now_ms if now_ms >= 0 else Time.get_ticks_msec()
	if t_ms - _last_step_ms < int(MIN_STEP_INTERVAL * 1000.0):
		return false
	_walked = 0.0
	_last_step_ms = t_ms
	stream = _stream_for(surface_for(region))
	pitch_scale = randf_range(PITCH_MIN, PITCH_MAX)
	volume_db = STEP_DB + randf_range(VOL_JITTER_MIN, VOL_JITTER_MAX)
	play()
	return true


static func surface_for(region: int) -> String:
	return SURFACE.get(region, "sand")


func _stream_for(surface: String) -> AudioStream:
	var v := randi() % VARIANTS
	if VARIANTS > 1 and v == _last_variant:
		v = (v + 1 + randi() % (VARIANTS - 1)) % VARIANTS
	_last_variant = v
	var key := "%s_%d" % [surface, v]
	if not _streams.has(key):
		_streams[key] = load(DIR + "step_" + key + ".wav")
	return _streams[key]
