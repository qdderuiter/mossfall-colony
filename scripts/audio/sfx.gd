class_name Sfx
extends Node
## Data-driven UI sound effects and nearest-first positional machine loops routed to the SFX bus.
## The WAV clips are CC0: recordings, except the machine loops made by tools/audio/make_sounds.py.

signal played(id: String, pitch: float, volume_db: float)

const PITCH_MIN := 0.95
const PITCH_MAX := 1.05
const MACHINE_FULL_CELLS := 1.0  # full gain up to here, measured from the footprint's nearest edge
const MACHINE_SILENT_CELLS := 3.0  # silent from here
const LOOP_FADE_SECONDS := 0.3  # a loop starting or stopping takes this long, so it does not click
const MAX_MACHINE_LOOPS := 6
const UI_VOICE_POOL := 8
const LOOP_CHECK_INTERVAL := 0.15
const SILENT_DB := -60.0
const MIN_GAIN := 0.001

## The 12 UI / colony feedback sound IDs triggered across menus, HUD, and building actions.
const UI_ACTIONS: Array[String] = [
	"ui_hover",
	"ui_click",
	"ui_back",
	"build_open",
	"build_close",
	"build_focus",
	"build_pick",
	"build_place",
	"build_remove",
	"build_error",
	"goal_chime",
	"alert_chime",
]

## Maps building ids to their positional machine loop sound id in SOUNDS.
const MACHINE_LOOP_IDS := {
	"smelter": "loop_smelter",
	"drill": "loop_drill",
	"vein_extractor": "loop_extractor",
	"solar": "loop_solar",
	"power_pole": "loop_pole",
}

## Central sound table: id -> {path, volume_db, jitter, loop}. Add a new sound with one row.
const SOUNDS := {
	"ui_hover": {"path": "res://assets/audio/ui_hover.wav", "volume_db": -16.0, "jitter": 0.03, "loop": false},
	"ui_click": {"path": "res://assets/audio/ui_click.wav", "volume_db": -12.0, "jitter": 0.04, "loop": false},
	"ui_back": {"path": "res://assets/audio/ui_back.wav", "volume_db": -13.0, "jitter": 0.03, "loop": false},
	"build_open": {"path": "res://assets/audio/build_open.wav", "volume_db": -12.0, "jitter": 0.02, "loop": false},
	"build_close": {"path": "res://assets/audio/build_close.wav", "volume_db": -13.0, "jitter": 0.02, "loop": false},
	"build_focus": {"path": "res://assets/audio/build_focus.wav", "volume_db": -18.0, "jitter": 0.03, "loop": false},
	"build_pick": {"path": "res://assets/audio/build_pick.wav", "volume_db": -12.0, "jitter": 0.04, "loop": false},
	"build_place": {"path": "res://assets/audio/build_place.wav", "volume_db": -9.0, "jitter": 0.05, "loop": false},
	"build_remove": {"path": "res://assets/audio/build_remove.wav", "volume_db": -10.0, "jitter": 0.05, "loop": false},
	"build_error": {"path": "res://assets/audio/build_error.wav", "volume_db": -12.0, "jitter": 0.03, "loop": false},
	"goal_chime": {"path": "res://assets/audio/goal_chime.wav", "volume_db": -10.0, "jitter": 0.0, "loop": false},
	"alert_chime": {"path": "res://assets/audio/alert_chime.wav", "volume_db": -14.0, "jitter": 0.0, "loop": false},
	"loop_smelter": {"path": "res://assets/audio/loop_smelter.wav", "volume_db": -14.0, "jitter": 0.0, "loop": true},
	"loop_drill": {"path": "res://assets/audio/loop_drill.wav", "volume_db": -15.0, "jitter": 0.0, "loop": true},
	"loop_extractor": {"path": "res://assets/audio/loop_extractor.wav", "volume_db": -14.0, "jitter": 0.0, "loop": true},
	"loop_solar": {"path": "res://assets/audio/loop_solar.wav", "volume_db": -22.0, "jitter": 0.0, "loop": true},
	"loop_pole": {"path": "res://assets/audio/loop_pole.wav", "volume_db": -26.0, "jitter": 0.0, "loop": true},
}

static var current: Sfx

var world: World
var listener: Node2D
var active_loops: Array[Dictionary] = []

var _streams := {}
var _ui_voices: Array[AudioStreamPlayer] = []
var _last_frame := {}  # sound id -> process frame it last started in
var _ui_index := 0
var _loop_voices: Array[AudioStreamPlayer3D] = []
var _loop_states: Array[Dictionary] = []  # per voice: building instance id (0 = free), gains and base volume
var _ear: AudioListener3D  # at the player, facing as the camera does
var _loop_timer := 0.0


func _ready() -> void:
	GameSettings.ensure_buses()
	current = self
	for i in UI_VOICE_POOL:
		var p := AudioStreamPlayer.new()
		p.bus = GameSettings.BUS_SFX
		add_child(p)
		_ui_voices.append(p)
	for i in MAX_MACHINE_LOOPS:
		var lp := AudioStreamPlayer3D.new()
		lp.bus = GameSettings.BUS_SFX
		lp.volume_db = SILENT_DB
		lp.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED  # the gain set here is the only fade
		lp.attenuation_filter_cutoff_hz = 20500.0  # and no muffling either
		add_child(lp)
		_loop_voices.append(lp)
		_loop_states.append({"key": 0, "fade": 0.0, "gain": 0.0, "heard": 0.0, "base_db": SILENT_DB})
	_ear = AudioListener3D.new()
	add_child(_ear)
	_ear.make_current()


func _exit_tree() -> void:
	if current == self:
		current = null


func _process(delta: float) -> void:
	if world == null or listener == null:
		return
	_place_ear()
	step_fades(delta)
	_loop_timer += delta
	if _loop_timer < LOOP_CHECK_INTERVAL:
		return
	_loop_timer = 0.0
	update_machine_loops()


## Convenience entry point used by UI and building hooks when an Sfx instance is active.
static func trigger(id: String) -> bool:
	if current == null:
		return false
	return current.play_sound(id)


## Returns the loop sound id for a building id, or "" if the building has no machine loop.
static func loop_id_for(building_id: String) -> String:
	if MACHINE_LOOP_IDS.has(building_id):
		return MACHINE_LOOP_IDS[building_id]
	for key: String in MACHINE_LOOP_IDS:
		if building_id.begins_with(key):
			return MACHINE_LOOP_IDS[key]
	return ""


## Gain in 0..1: full up to MACHINE_FULL_CELLS, then linear down to 0 at MACHINE_SILENT_CELLS.
static func linear_attenuation(dist_cells: float) -> float:
	return clampf((MACHINE_SILENT_CELLS - dist_cells) / (MACHINE_SILENT_CELLS - MACHINE_FULL_CELLS), 0.0, 1.0)


## Distance in cells from `point` (in cells) to the nearest edge of the footprint at `cell`, 0 inside it.
static func edge_distance(point: Vector2, cell: Vector2i, size: Vector2i) -> float:
	return point.distance_to(point.clamp(Vector2(cell), Vector2(cell + size)))


## Computes a pitch multiplier for `id`, strictly clamped to [PITCH_MIN, PITCH_MAX] (0.95..1.05).
static func sample_pitch(id: String, unit_rand: float = -1.0) -> float:
	if not SOUNDS.has(id):
		return 1.0
	var jitter := float(SOUNDS[id].get("jitter", 0.0))
	if jitter <= 0.0:
		return 1.0
	var r := clampf(unit_rand, 0.0, 1.0) if unit_rand >= 0.0 else randf()
	var pitch := 1.0 + (r * 2.0 - 1.0) * jitter
	return clampf(pitch, PITCH_MIN, PITCH_MAX)


## Filters candidates ({id, cell, size, key}) to audible machines, sorted nearest-first, capped at `max_loops`.
static func select_machine_loops(
	candidates: Array[Dictionary],
	listener_cell: Vector2,
	max_loops: int = MAX_MACHINE_LOOPS
) -> Array[Dictionary]:
	var audible: Array[Dictionary] = []
	for c: Dictionary in candidates:
		var bid := str(c.get("id", ""))
		var lid := loop_id_for(bid)
		if lid == "":
			continue
		var cell: Vector2i = c.get("cell", Vector2i.ZERO)
		var size: Vector2i = c.get("size", Vector2i.ONE)
		var dist := edge_distance(listener_cell, cell, size)
		var gain := linear_attenuation(dist)
		if gain <= 0.0:
			continue
		audible.append({
			"id": bid,
			"loop_id": lid,
			"key": int(c.get("key", 0)),
			"cell": cell,
			"size": size,
			"dist_cells": dist,
			"gain": gain,
		})
	audible.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.dist_cells) < float(b.dist_cells))
	if audible.size() > max_loops:
		audible.resize(max_loops)
	return audible


## Plays a sound id from SOUNDS on the SFX bus and emits `played(id, pitch, volume_db)`.
func play_sound(id: String) -> bool:
	if not SOUNDS.has(id):
		return false
	var entry: Dictionary = SOUNDS[id]
	var pitch := sample_pitch(id)
	var vol_db := float(entry.get("volume_db", -12.0))
	var again: bool = _last_frame.get(id, -1) == Engine.get_process_frames()  # a cable route places many pieces at once
	_last_frame[id] = Engine.get_process_frames()
	if not again and not _ui_voices.is_empty() and is_inside_tree():
		var voice := _ui_voices[_ui_index]
		_ui_index = (_ui_index + 1) % _ui_voices.size()
		voice.stream = _stream_for(id)
		voice.pitch_scale = pitch
		voice.volume_db = vol_db
		voice.play()
	played.emit(id, pitch, vol_db)
	return true


## Picks the running machines near `listener` and gives each a voice. A voice stays with its building until that
## building drops out of the selection, so a change of order never restarts a loop.
func update_machine_loops() -> void:
	if world == null or listener == null:
		return
	var listener_cell := listener.global_position / float(World.TILE)
	var candidates: Array[Dictionary] = []
	for b: Building in world.buildings.values():
		# Distance first: it is cheaper than asking every building in a big base whether it runs.
		if edge_distance(listener_cell, b.cell, b.size) < MACHINE_SILENT_CELLS and b.hums():
			candidates.append({"id": b.id, "cell": b.cell, "size": b.size, "key": b.get_instance_id()})
	active_loops = select_machine_loops(candidates, listener_cell)
	if not is_inside_tree():
		return
	_place_ear()
	for state in _loop_states:
		state.gain = 0.0
	for item in active_loops:
		var i := voice_index(item.key)
		if i < 0:
			i = voice_index(0)
			if i < 0:
				continue  # every voice is busy or still fading out: take one on a later check
			_start_voice(i, item)
		_loop_states[i].gain = item.gain
	step_fades(0.0)


## The voice playing the building with instance id `key` (0: a free voice), or -1.
func voice_index(key: int) -> int:
	for i in _loop_states.size():
		if _loop_states[i].key == key:
			return i
	return -1


## Moves every voice `delta` seconds along its fade: in while its building is selected, else out and then free.
func step_fades(delta: float) -> void:
	for i in _loop_states.size():
		var state := _loop_states[i]
		if state.key == 0:
			continue
		var voice := _loop_voices[i]
		var wanted: bool = state.gain > 0.0
		state.fade = move_toward(state.fade, 1.0 if wanted else 0.0, delta / LOOP_FADE_SECONDS)
		if wanted:
			state.heard = state.gain
		var level: float = state.heard * state.fade
		voice.volume_db = state.base_db + linear_to_db(level) if level > MIN_GAIN else SILENT_DB
		if not wanted and state.fade == 0.0:
			voice.stop()
			state.key = 0


func _start_voice(i: int, item: Dictionary) -> void:
	var voice := _loop_voices[i]
	voice.position = Space.to_3d((Vector2(item.cell) + Vector2(item.size) * 0.5) * World.TILE)
	voice.stream = _stream_for(item.loop_id)
	voice.volume_db = SILENT_DB
	_loop_states[i] = {"key": item.key, "fade": 0.0, "gain": 0.0, "heard": 0.0, "base_db": float(SOUNDS[item.loop_id].volume_db)}
	if voice.stream != null:
		voice.play()


## The ear sits at the player and turns with the camera, so left and right match the screen. The camera
## itself is orthographic and far away, so it cannot be the listener.
func _place_ear() -> void:
	var camera := get_viewport().get_camera_3d()
	var yaw := camera.global_rotation.y if camera != null else 0.0
	_ear.transform = Transform3D(Basis(Vector3.UP, yaw), Space.to_3d(listener.global_position))


func _stream_for(id: String) -> AudioStream:
	if _streams.has(id):
		return _streams[id]
	if not SOUNDS.has(id):
		return null
	var entry: Dictionary = SOUNDS[id]
	var path := str(entry.get("path", ""))
	if path == "" or not ResourceLoader.exists(path):
		return null
	var stream := load(path) as AudioStream
	if stream is AudioStreamWAV and bool(entry.get("loop", false)):
		var wav := stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = roundi(wav.get_length() * wav.mix_rate)  # in samples; the imported data is compressed
	_streams[id] = stream
	return stream
