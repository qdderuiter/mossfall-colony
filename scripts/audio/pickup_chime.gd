class_name PickupChime
extends Node
## Soft rising chime played when items are collected. Each pickup within RESET_IDLE game seconds
## steps the pitch up by one semitone, capped at +MAX_SEMITONES, and resets after RESET_IDLE idle.

const RESET_IDLE := 2.0  # game seconds without a pickup before the pitch streak resets to +0
const MAX_SEMITONES := 8  # maximum pitch rise (+8 semitones, a minor sixth)
const SEMITONES_PER_OCTAVE := 12.0  # equal-temperament semitones per octave
const CLIP := preload("res://assets/audio/pickup.wav")  # the owner's pick (#1017)
const VOLUME_DB := -14.0  # playback volume matching footsteps
const VOICE_POOL := 4  # pooled AudioStreamPlayers so rapid pickups overlap cleanly

var semitones := 0
var idle_time := RESET_IDLE
var _has_streak := false
var _voices: Array[AudioStreamPlayer] = []
var _voice_index := 0


func _ready() -> void:
	GameSettings.ensure_buses()
	for i in VOICE_POOL:
		var p := AudioStreamPlayer.new()
		p.stream = CLIP
		p.bus = GameSettings.BUS_SFX
		p.volume_db = VOLUME_DB
		add_child(p)
		_voices.append(p)


func _process(delta: float) -> void:
	if GameClock.menu_freezes_world():
		return
	advance(GameClock.scaled(delta))


## Pitch multiplier (1.0 at +0 semitones) for a given semitone step, clamped to 0..MAX_SEMITONES.
static func pitch_for_step(step: int) -> float:
	return pow(2.0, float(clampi(step, 0, MAX_SEMITONES)) / SEMITONES_PER_OCTAVE)


## Advances the idle timer in game seconds; resets the semitone streak once idle reaches RESET_IDLE.
func advance(game_dt: float) -> void:
	if game_dt <= 0.0:
		return
	idle_time += game_dt
	if idle_time >= RESET_IDLE:
		reset()


## Resets the streak immediately back to the base pitch (+0 semitones).
func reset() -> void:
	semitones = 0
	idle_time = RESET_IDLE
	_has_streak = false


## Registers one collected item, stepping +1 semitone if still within RESET_IDLE (max +MAX_SEMITONES), and returns pitch_scale.
func next_pitch() -> float:
	if _has_streak and idle_time < RESET_IDLE:
		semitones = mini(semitones + 1, MAX_SEMITONES)
	else:
		semitones = 0
		_has_streak = true
	idle_time = 0.0
	return pitch_for_step(semitones)


## Steps and plays the pickup chime on the next pooled voice. Returns the pitch_scale played.
func play_pickup() -> float:
	var pitch := next_pitch()
	if not _voices.is_empty() and is_inside_tree():
		var voice := _voices[_voice_index]
		_voice_index = (_voice_index + 1) % _voices.size()
		voice.pitch_scale = pitch
		voice.play()
	return pitch
