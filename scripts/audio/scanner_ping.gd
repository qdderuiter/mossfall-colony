class_name ScannerPing
extends Node
## Recorded pulse sweep and find ping for the handheld resource scanner (CC0, docs/audio-credits.md).
## Throttles dense deposit clusters into a gentle arpeggiated shimmer instead of overlapping bursts.

const PULSE_CLIP := preload("res://assets/audio/scanner_pulse.wav")  # as long as the scan ring
const FIND_CLIP := preload("res://assets/audio/scanner_find.wav")
const RARE_PITCH := 1.26  # major-third lift for rare mineral finds
const PITCH_STEPS := 5  # arpeggio steps cycled across consecutive finds
const QUARTER_TONES_PER_OCTAVE := 24.0  # gentle quarter-tone shimmer divisor
const PING_GAP := 0.05  # minimum game seconds between find pings so clusters shimmer gently
const VOLUME_DB := -15.0  # soft background-friendly level
const VOICE_POOL := 4  # pooled AudioStreamPlayers for overlapping soft tails

var _pulse_player: AudioStreamPlayer
var _voices: Array[AudioStreamPlayer] = []
var _voice_index := 0
var _cooldown := 0.0
var _step := 0


func _ready() -> void:
	_pulse_player = AudioStreamPlayer.new()
	_pulse_player.stream = PULSE_CLIP
	_pulse_player.volume_db = VOLUME_DB
	add_child(_pulse_player)
	for i in VOICE_POOL:
		var p := AudioStreamPlayer.new()
		p.stream = FIND_CLIP
		p.volume_db = VOLUME_DB
		add_child(p)
		_voices.append(p)


func _process(delta: float) -> void:
	if not GameClock.menu_freezes_world():
		_cooldown = maxf(0.0, _cooldown - GameClock.scaled(delta))


## Plays the warm outward sonar sweep at the start of a scan pulse.
func play_pulse() -> void:
	_step = 0
	_cooldown = 0.0
	if _pulse_player != null and is_inside_tree():
		_pulse_player.play()


## Plays a soft ping as the ring lights up a deposit; rare minerals step higher in pitch.
func play_find(is_rare: bool) -> void:
	if _cooldown > 0.0 and not is_rare:
		return
	_cooldown = PING_GAP
	var pitch := (RARE_PITCH if is_rare else 1.0) * pow(2.0, float(_step % PITCH_STEPS) / QUARTER_TONES_PER_OCTAVE)
	_step += 1
	if not _voices.is_empty() and is_inside_tree():
		var v := _voices[_voice_index]
		_voice_index = (_voice_index + 1) % _voices.size()
		v.pitch_scale = pitch
		v.play()
