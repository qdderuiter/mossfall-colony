class_name HitSound
extends Node
## The pickaxe on a deposit: each type has its own clip, and a tougher one sounds lower with a thud under it.
## Hits in a row step the pitch up a semitone each, capped at +MAX_SEMITONES; RESET_IDLE without a hit starts over.

const RESET_IDLE := 2.0  # game seconds without a hit that end the combo; the slowest deposit takes 1.5 s per hit
const MAX_SEMITONES := 3  # more would drown out the difference in toughness
const SEMITONES_PER_OCTAVE := 12.0
const SOFT_HIT_TIME := 0.35  # hit_time of toughness 0
const HARD_HIT_TIME := 1.5  # hit_time of toughness 1
const TOUGH_SEMITONES := -4.4  # pitch of the hit at toughness 1
const THUD_SOFT_DB := -18.0  # thud against the hit, just above toughness 0
const THUD_TOUGH_DB := 0.0  # thud against the hit at toughness 1
const THUD_PITCH := 1.0  # never changes, so a tough deposit stays heavy during a combo
const PITCH_VARIATION := 0.3  # semitones, either way
const VOLUME_VARIATION_DB := 1.0  # either way
const SILENT_DB := -80.0
const FADE_OUT := 0.03  # s, when the next strike comes before the clip ends
const VOLUME_DB := -13.0
const VOICE_POOL := 4  # fast tools overlap their knocks
const FALLBACK_TYPE := "rock"
const CLIPS := {
	"rock": preload("res://assets/audio/hit_rock.wav"),
	"salt": preload("res://assets/audio/hit_salt.wav"),
	"coal": preload("res://assets/audio/hit_coal.wav"),
	"sulfur": preload("res://assets/audio/hit_sulfur.wav"),
	"bauxite": preload("res://assets/audio/hit_bauxite.wav"),
	"iron": preload("res://assets/audio/hit_iron.wav"),
	"lithium": preload("res://assets/audio/hit_iron.wav"),
	"copper": preload("res://assets/audio/hit_copper.wav"),
	"titanium": preload("res://assets/audio/hit_titanium.wav"),
	"gold": preload("res://assets/audio/hit_gold.wav"),
	"uranium": preload("res://assets/audio/hit_uranium.wav"),
	"crystal": preload("res://assets/audio/hit_crystal.wav"),
	"plant": preload("res://assets/audio/hit_plant.wav"),
	"tree_jungle": preload("res://assets/audio/hit_tree.wav"),
	"tree_golden": preload("res://assets/audio/hit_tree.wav"),
	"tree_palm": preload("res://assets/audio/hit_tree_palm.wav"),
}
const THUD := preload("res://assets/audio/hit_thud.wav")

var semitones := 0  # of the combo
var vary := true  # false plays every hit at its exact pitch and volume
var _idle_time := RESET_IDLE  # game seconds since the last hit
var _voices: Array[AudioStreamPlayer] = []
var _thuds: Array[AudioStreamPlayer] = []
var _cut_in: Array[float] = []  # real seconds until a voice and its thud must be silent; INF lets them ring out
var _voice_index := 0


func _ready() -> void:
	GameSettings.ensure_buses()
	for i in VOICE_POOL:
		_voices.append(_new_voice())
		_thuds.append(_new_voice())
		_thuds[i].stream = THUD
		_cut_in.append(INF)


func _new_voice() -> AudioStreamPlayer:
	var voice := AudioStreamPlayer.new()
	voice.bus = GameSettings.BUS_SFX
	voice.volume_db = VOLUME_DB
	add_child(voice)
	return voice


func _process(delta: float) -> void:
	if not GameClock.menu_freezes_world():
		_idle_time += GameClock.scaled(delta)
	for i in _cut_in.size():
		if _cut_in[i] == INF:
			continue
		_cut_in[i] -= delta
		if _cut_in[i] <= 0.0:
			_voices[i].stop()
			_thuds[i].stop()
			_cut_in[i] = INF
		elif _cut_in[i] < FADE_OUT:
			var fade := linear_to_db(_cut_in[i] / FADE_OUT)
			_voices[i].volume_db = minf(_voices[i].volume_db, VOLUME_DB + fade)
			_thuds[i].volume_db = minf(_thuds[i].volume_db, VOLUME_DB + fade)


## How tough a deposit is, 0..1. A tree's hit_time is the chopping speed, so wood counts as soft.
static func toughness(deposit_type: String) -> float:
	if Items.is_tree(deposit_type):
		return 0.0
	return clampf(inverse_lerp(SOFT_HIT_TIME, HARD_HIT_TIME, Items.DEPOSITS[deposit_type].hit_time), 0.0, 1.0)


## Plays one hit on `deposit_type` and returns the pitch of its clip. `swing` is the game seconds until the
## next strike: a clip that would still sound by then fades out just before it.
func play_hit(deposit_type: String, swing := 0.0) -> float:
	var type := deposit_type if CLIPS.has(deposit_type) else FALLBACK_TYPE
	semitones = mini(semitones + 1, MAX_SEMITONES) if _idle_time < RESET_IDLE else 0
	_idle_time = 0.0
	var tough := toughness(type)
	var vary_semitones := randf_range(-PITCH_VARIATION, PITCH_VARIATION) if vary else 0.0
	var volume := VOLUME_DB + (randf_range(-VOLUME_VARIATION_DB, VOLUME_VARIATION_DB) if vary else 0.0)
	var pitch := pow(2.0, (semitones + TOUGH_SEMITONES * tough + vary_semitones) / SEMITONES_PER_OCTAVE)
	var i := _voice_index
	_voice_index = (_voice_index + 1) % VOICE_POOL
	var voice := _voices[i]
	voice.stream = CLIPS[type]
	voice.pitch_scale = pitch
	voice.volume_db = volume
	voice.play()
	var thud := _thuds[i]
	thud.pitch_scale = THUD_PITCH
	if tough > 0.0:
		thud.volume_db = volume + lerpf(THUD_SOFT_DB, THUD_TOUGH_DB, tough)
		thud.play()
	else:
		thud.volume_db = SILENT_DB
		thud.stop()
	var next_strike := swing / GameClock.speed() if swing > 0.0 and GameClock.speed() > 0.0 else INF
	var rings := voice.stream.get_length() / pitch
	if tough > 0.0:
		rings = maxf(rings, THUD.get_length())
	_cut_in[i] = next_strike if rings > next_strike else INF
	return pitch
