class_name HitSound
extends Node
## The knock of the pickaxe on a deposit. Hits in a row step the pitch up a semitone each, capped at
## +MAX_SEMITONES; RESET_IDLE without a hit starts over.

const RESET_IDLE := 2.0  # game seconds without a hit that end the combo; the slowest deposit takes 1.5 s per hit
const MAX_SEMITONES := 9  # a rise that stays a knock instead of a squeak
const SEMITONES_PER_OCTAVE := 12.0
const CLIP := preload("res://assets/audio/hit_rock.wav")
const VOLUME_DB := -13.0
const VOICE_POOL := 4  # fast tools overlap their knocks

var semitones := 0
var _idle_time := RESET_IDLE  # game seconds since the last hit
var _voices: Array[AudioStreamPlayer] = []
var _voice_index := 0


func _ready() -> void:
	GameSettings.ensure_buses()
	for i in VOICE_POOL:
		var voice := AudioStreamPlayer.new()
		voice.stream = CLIP
		voice.bus = GameSettings.BUS_SFX
		voice.volume_db = VOLUME_DB
		add_child(voice)
		_voices.append(voice)


func _process(delta: float) -> void:
	if not GameClock.menu_freezes_world():
		_idle_time += GameClock.scaled(delta)


## Plays the knock of one hit and returns its pitch: 1.0 for the first of a combo.
func play_hit() -> float:
	semitones = mini(semitones + 1, MAX_SEMITONES) if _idle_time < RESET_IDLE else 0
	_idle_time = 0.0
	var pitch := pow(2.0, semitones / SEMITONES_PER_OCTAVE)
	var voice := _voices[_voice_index]
	_voice_index = (_voice_index + 1) % _voices.size()
	voice.pitch_scale = pitch
	voice.play()
	return pitch
