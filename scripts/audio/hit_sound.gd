class_name HitSound
extends Node
## The knock of the pickaxe on a deposit. Hits in a row step the pitch up a semitone each, capped at
## +MAX_SEMITONES; RESET_IDLE without a hit starts over. Synthesised once at runtime, like PickupChime.

const RESET_IDLE := 2.0  # game seconds without a hit that end the combo; the slowest deposit takes 1.5 s per hit
const MAX_SEMITONES := 9  # a rise that stays a knock instead of a squeak
const SEMITONES_PER_OCTAVE := 12.0
const KNOCK_HZ := 210.0  # body of the knock
const RING_HZ := 1370.0  # short metallic ring of the pick
const KNOCK_DECAY := 38.0  # higher = shorter
const RING_DECAY := 60.0
const GRIT_DECAY := 95.0
const RING_MIX := 0.22  # loudness relative to the knock
const GRIT_MIX := 0.45
const ATTACK_SECONDS := 0.002  # short fade-in to avoid clicks
const DURATION := 0.16  # clip length in seconds
const MIX_RATE := 22050  # PCM sample rate in Hz
const PEAK_AMP := 15000.0  # 16-bit PCM amplitude (out of MAX_SAMPLE)
const MAX_SAMPLE := 32767
const BYTES_PER_SAMPLE := 2
const GRIT_SEED := 746  # any fixed seed: the grit is the same every run
const VOLUME_DB := -13.0
const VOICE_POOL := 4  # fast tools overlap their knocks

static var _shared_stream: AudioStreamWAV

var semitones := 0
var _idle_time := RESET_IDLE  # game seconds since the last hit
var _voices: Array[AudioStreamPlayer] = []
var _voice_index := 0


func _ready() -> void:
	GameSettings.ensure_buses()
	for i in VOICE_POOL:
		var voice := AudioStreamPlayer.new()
		voice.stream = _stream()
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


static func _stream() -> AudioStreamWAV:
	if _shared_stream != null:
		return _shared_stream
	var grit := RandomNumberGenerator.new()
	grit.seed = GRIT_SEED
	var samples := int(MIX_RATE * DURATION)
	var data := PackedByteArray()
	data.resize(samples * BYTES_PER_SAMPLE)
	for i in samples:
		var t := float(i) / MIX_RATE
		var fade := minf(t / ATTACK_SECONDS, 1.0) * (1.0 - float(i) / samples)
		var wave := sin(TAU * KNOCK_HZ * t) * exp(-t * KNOCK_DECAY) \
			+ sin(TAU * RING_HZ * t) * RING_MIX * exp(-t * RING_DECAY) \
			+ grit.randf_range(-1.0, 1.0) * GRIT_MIX * exp(-t * GRIT_DECAY)
		data.encode_s16(i * BYTES_PER_SAMPLE, clampi(roundi(wave * fade * PEAK_AMP), -MAX_SAMPLE, MAX_SAMPLE))
	_shared_stream = AudioStreamWAV.new()
	_shared_stream.format = AudioStreamWAV.FORMAT_16_BITS
	_shared_stream.mix_rate = MIX_RATE
	_shared_stream.data = data
	return _shared_stream
