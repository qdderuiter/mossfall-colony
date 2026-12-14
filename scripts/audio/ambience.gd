class_name Ambience
extends Node
## Ambient soundscape that follows the player: wind (louder on the highlands),
## lapping water near lakes and shores, insects by day in green areas,
## droplets while it rains, and occasional birdsong. Sounds are synthesised by tools/audio/make_sounds.py.

const DIR := "res://assets/audio/"
const CHECK_INTERVAL := 0.25  # seconds between looking at the surroundings
const WATER_RADIUS := 7  # cells scanned for water around the player
const WIND_BASE_DB := -16.0
const WIND_HIGHLANDS_DB := -9.0
const WATER_MAX_DB := -8.0
const SILENT_DB := -60.0
const INSECT_DB := -22.0
const RAIN_DB := -12.0  # droplets at full rain
const BIRD_DB := -17.0
const BIRD_GAP := Vector2(6.0, 16.0)  # seconds between bird calls
const FADE_SPEED := 3.0  # dB-per-second factor for smooth volume changes

var world: World
var player: Node2D
var _wind: AudioStreamPlayer
var _water: AudioStreamPlayer
var _insects: AudioStreamPlayer
var _bird: AudioStreamPlayer
var _rain: AudioStreamPlayer
var _target_wind := WIND_BASE_DB
var _target_water := SILENT_DB
var _target_insects := SILENT_DB
var _timer := 0.0
var _bird_timer := 4.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_wind = _loop("wind", WIND_BASE_DB)
	_water = _loop("water", SILENT_DB)
	_insects = _loop("insects", SILENT_DB)
	_rain = _loop("rain", SILENT_DB)
	_bird = AudioStreamPlayer.new()
	_bird.volume_db = BIRD_DB
	add_child(_bird)


## Loads a looping ambience stream and starts it silent.
func _loop(file: String, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	var s: AudioStreamWAV = load(DIR + file + ".wav")
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_end = s.data.size() / 2  # 16-bit mono samples
	p.stream = s
	p.volume_db = db
	add_child(p)
	p.play()
	return p


func _process(delta: float) -> void:
	if world == null or player == null:
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = CHECK_INTERVAL
		_look_around()
	var k := clampf(delta * FADE_SPEED, 0.0, 1.0)
	_wind.volume_db = lerpf(_wind.volume_db, _target_wind, k)
	_water.volume_db = lerpf(_water.volume_db, _target_water, k)
	_insects.volume_db = lerpf(_insects.volume_db, _target_insects, k)
	_rain.volume_db = lerpf(SILENT_DB, RAIN_DB, Weather.intensity_now("rain"))
	_rain.stream_paused = GameClock.speed() == 0.0  # the drops hang still on pause, so they are silent too
	_bird_timer -= delta
	if _bird_timer <= 0.0:
		_bird_timer = _rng.randf_range(BIRD_GAP.x, BIRD_GAP.y)
		if _insects.volume_db > INSECT_DB - 6.0 and GameClock.daylight() > 0.5:
			_bird.stream = load(DIR + "bird_%d.wav" % _rng.randi_range(0, 2))
			_bird.pitch_scale = _rng.randf_range(0.9, 1.15)
			_bird.play()


func _look_around() -> void:
	var cell := world.cell_of(player.global_position)
	var region := world.gen.region_at(cell)
	_target_wind = WIND_HIGHLANDS_DB if region == WorldGen.Region.HIGHLANDS else WIND_BASE_DB
	var water := 0
	for dy in range(-WATER_RADIUS, WATER_RADIUS + 1):
		for dx in range(-WATER_RADIUS, WATER_RADIUS + 1):
			if world.is_water(cell + Vector2i(dx, dy)):
				water += 1
	_target_water = lerpf(SILENT_DB, WATER_MAX_DB, clampf(water / 40.0, 0.0, 1.0))
	var green := region == WorldGen.Region.JUNGLE or region == WorldGen.Region.RED_PLAINS
	_target_insects = INSECT_DB if green and GameClock.daylight() > 0.4 else SILENT_DB
