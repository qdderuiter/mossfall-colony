class_name Music
extends Node
## The run's soundtrack on the Music bus: one track for dawn and day, one for the night and one for dust storms and
## meteor showers, crossfaded as the day and the weather change. The menus have their own track, see MenuMusic.
## To swap a track, replace its file in assets/audio/music/ (keep the name; about -24 dB RMS sits level with the rest).

enum Track { DAY, NIGHT, STORM }

const DIR := "res://assets/audio/music/"
const FILES := {Track.DAY: "day.ogg", Track.NIGHT: "night.ogg", Track.STORM: "storm.ogg"}
const STORM_WEATHER: Array[String] = ["dust_storm", "meteor_shower"]
const DAWN_HOUR := 5.0
const NIGHT_HOUR := 21.0
const HOURS_PER_DAY := 24.0
const CROSSFADE_SECONDS := 4.0
const LEVEL := 0.5  # linear gain of the track that plays: under the footsteps and the wildlife
const PAUSE_DUCK_GAIN := 0.6  # share of LEVEL left while the game is paused
const SILENT_DB := -60.0

var active_track := Track.DAY
var gains: Array[float] = [0.0, 0.0, 0.0]  # linear, by Track
var _players: Array[AudioStreamPlayer] = []


func _ready() -> void:
	GameSettings.ensure_buses()
	active_track = track_for(GameClock.time_of_day() * HOURS_PER_DAY, Weather.active_now())
	for track: Track in FILES:
		_players.append(make_player(FILES[track]))
		add_child(_players[track])
	if not is_instance_valid(Transition.loading):  # behind a loading screen the menu track plays on, and this one
		MenuMusic.fade_out()  # swells from silence when the run starts
		gains[active_track] = _level(is_game_paused())
	_apply()


func _process(delta: float) -> void:
	advance(delta, GameClock.time_of_day() * HOURS_PER_DAY, Weather.active_now(), is_game_paused())


## A silent player that repeats `file` for as long as it plays.
static func make_player(file: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	var stream: AudioStreamOggVorbis = load(DIR + file)
	stream.loop = true  # set here and not in the import settings, so a swapped file needs nothing else
	player.stream = stream
	player.bus = GameSettings.BUS_MUSIC
	player.volume_db = SILENT_DB
	return player


## True when game speed is 0 (pause key or pause menu, #346) or the pause menu holds the world; online it does not (#678).
static func is_game_paused() -> bool:
	return GameClock.menu_freezes_world() or GameClock.is_paused()


## The track for an hour of the day (0..24) with the weather in `weather` (event ids) going on.
static func track_for(hour: float, weather: Array[String]) -> Track:
	if STORM_WEATHER.any(func(id: String) -> bool: return id in weather):
		return Track.STORM
	var h := fposmod(hour, HOURS_PER_DAY)
	return Track.DAY if h >= DAWN_HOUR and h < NIGHT_HOUR else Track.NIGHT


## Starts over from silence. The track swells to its usual level in one crossfade.
func fade_in() -> void:
	gains.fill(0.0)
	_apply()


## Moves every track `delta` seconds towards its level for this moment.
func advance(delta: float, hour: float, weather: Array[String], paused := false) -> void:
	active_track = track_for(hour, weather)
	var step := LEVEL * maxf(delta, 0.0) / CROSSFADE_SECONDS
	for track in gains.size():
		gains[track] = move_toward(gains[track], _level(paused) if track == active_track else 0.0, step)
	_apply()


static func _level(paused: bool) -> float:
	return LEVEL * PAUSE_DUCK_GAIN if paused else LEVEL


## A track that has faded away is held where it was, so it costs nothing and picks up there next time.
func _apply() -> void:
	for track in _players.size():
		var player := _players[track]
		var audible := gains[track] > 0.0
		if audible and not player.playing and not player.stream_paused:
			player.play()
		player.stream_paused = not audible and player.has_stream_playback()
		player.volume_db = maxf(linear_to_db(gains[track]), SILENT_DB) if audible else SILENT_DB
