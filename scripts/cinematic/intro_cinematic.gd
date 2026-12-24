@tool
class_name IntroCinematic
extends Node3D
## Plays the intro on `Timeline`. The caller waits for `finished` or `skipped`; both leave the last frame up.
## The Timeline keys the numbers of each shot and `_compose` builds the picture from them, so every frame
## depends only on the time and can be shown by seeking. The last shot films the run that `play` was given.

signal finished
signal skipped

const ANIMATION := &"intro"
const MARKER_LENGTH := 7  # "shot_01" of "shot_01_approach"
const SOUND_FADE_SECONDS := 1.2
const SILENT_DB := -60.0

@export var clock := 0.0  ## Timeline seconds, keyed by the Timeline itself.

var _starts: Array[float] = []
var _active: CinematicShot
var _fade_out: Tween

@onready var _timeline: AnimationPlayer = $Timeline
@onready var _backdrop: SpaceBackdrop = $SpaceBackdrop
@onready var _pod: IntroPod = $Pod
@onready var _dust: MultiMeshInstance3D = $SpaceDust
@onready var _flare: MeshInstance3D = $LensFlare
@onready var _shots: Array[Node] = $Shots.get_children()
@onready var _aftermath: AftermathSet = $Shots/shot_05_aftermath/Set
@onready var _sounds: Array[Node] = $Sound.get_children()


func _ready() -> void:
	var intro := _timeline.get_animation(ANIMATION)
	for shot: CinematicShot in _shots:
		_starts.append(intro.get_marker_time(String(shot.name).left(MARKER_LENGTH)))
		if shot.stage == null:
			# A run brings its own world environment, so these cameras may not count on the one of the backdrop.
			shot.camera.environment = ($SpaceBackdrop/Space as WorldEnvironment).environment
	_timeline.mixer_applied.connect(_compose)
	_timeline.animation_finished.connect(_on_animation_finished)
	if Engine.is_editor_hint():
		return
	_timeline.play(ANIMATION)
	_timeline.seek(0.0, true, true)
	_timeline.pause()
	if get_tree().current_scene == self:
		play()


## Starts from the first black frame, also when it already ran. `run` is a new game (the `Main` scene) that has
## finished loading. The last shot films it, and it is playable once `finished` or `skipped` comes. Without a run
## that shot has nothing but smoke to show.
func play(run: Node3D = null) -> void:
	_silence()
	if run:
		_aftermath.hold(run)
	_active = null  # The run may have made its own camera current.
	_timeline.stop()
	_timeline.play(ANIMATION)
	_timeline.advance(0.0)  # Black from this frame on, not the next.


## How many times nearer than the game camera the last shot first shows the run. Whoever builds the run behind a
## loading screen gets its models ready for that picture, on which the first frame of the shot used to stall.
func opening_closer() -> float:
	return 1.0 / (_aftermath.get_parent() as AftermathShot).view_share


## Jumps to the last frame and holds it. Does nothing when the intro is not playing.
func skip() -> void:
	if not _timeline.is_playing():
		return
	_timeline.seek(length(), true, true)
	_timeline.pause()
	_fade_sound()
	_aftermath.hand_over()
	skipped.emit()


## Seconds from the first black frame to the handoff.
func length() -> float:
	return _timeline.get_animation(ANIMATION).length


func _on_animation_finished(_animation: StringName) -> void:
	_fade_sound()
	_aftermath.hand_over()
	finished.emit()


func _compose() -> void:
	var shot := _shot_at(clock)
	if shot != _active:
		_active = shot
		for other: CinematicShot in _shots:
			other.visible = other == shot
		shot.camera.make_current()
		var in_game := shot.stage == _aftermath
		_aftermath.roll(in_game)
		_pod.visible = not in_game  # The game has its own.
		_dust.visible = not in_game
	shot.frame(clock)
	var pod_at := shot.flight.pod_position()
	_pod.global_position = pod_at
	_pod.rotation_degrees = shot.pod_turn
	_pod.scorched = shot.scorched
	_pod.show_at(clock, shot.wind)
	_backdrop.visible = shot.stage == null
	if shot.stage == null:
		_backdrop.dress(shot.to_global(shot.planet_at), shot.planet_turn, shot.sun_angles)
		_backdrop.light_pod(pod_at, shot.camera)
		_show_flare(shot.camera)
	else:
		_flare.hide()
		shot.stage.show_at(clock, _pod)
	var motes := _dust.material_override as ShaderMaterial
	motes.set_shader_parameter("travel", shot.dust_flow * clock)
	motes.set_shader_parameter("streak", shot.dust_flow * shot.dust_streak)


## The last shot whose marker lies at or before `time`.
func _shot_at(time: float) -> CinematicShot:
	var index := 0
	while index + 1 < _starts.size() and _starts[index + 1] <= time:
		index += 1
	return _shots[index]


func _show_flare(camera: Camera3D) -> void:
	var toward_sun := camera.global_position + _backdrop.sunlight
	var strength := 0.0
	if not camera.is_position_behind(toward_sun):
		var size := get_viewport().get_visible_rect().size
		var sun_uv := camera.unproject_position(toward_sun) / size
		# Fade over the last stretch outside the frame, where a real lens still catches the light.
		var outside := maxf(absf(sun_uv.x - 0.5), absf(sun_uv.y - 0.5)) - 0.5
		strength = _backdrop.sun_visible_from(camera.global_position) * (1.0 - smoothstep(0.0, 0.35, outside))
		(_flare.material_override as ShaderMaterial).set_shader_parameter("sun_uv", sun_uv)
	(_flare.material_override as ShaderMaterial).set_shader_parameter("strength", strength)
	_flare.visible = strength > 0.0


func _fade_sound() -> void:
	_fade_out = create_tween().set_parallel()
	for player: AudioStreamPlayer in _sounds:
		_fade_out.tween_property(player, "volume_db", SILENT_DB, SOUND_FADE_SECONDS)
	_fade_out.chain().tween_callback(_silence)


## Stops every cue and puts its level back for the next run.
func _silence() -> void:
	if _fade_out:
		_fade_out.kill()
	for player: AudioStreamPlayer in _sounds:
		player.stop()
		player.volume_db = 0.0
