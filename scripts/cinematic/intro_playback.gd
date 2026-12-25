class_name IntroPlayback
extends Node
## Plays the intro over a freshly started run and removes itself afterwards. In the tree it builds the cinematic,
## and `play` starts it: building takes 0.2 s, which the loading screen gets as a frame of its own. A key, mouse
## button or gamepad button skips it. A plain Node, so hiding and freezing the run does not reach the intro below
## it, and `AftermathSet.hold`, which hides the run's layers, passes over the intro's own.

const INTRO := preload("res://scenes/intro/intro_cinematic.tscn")

var _run: Node3D  # The `Main` scene, built.
var _intro: IntroCinematic
var _pressed := false


func _init(run: Node3D) -> void:
	name = "IntroPlayback"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run = run


func _ready() -> void:
	set_process_input(false)  # until `play`: the loading screen is still up and takes the clicks
	_intro = INTRO.instantiate()
	add_child(_intro)
	_intro.finished.connect(_end)
	_intro.skipped.connect(_end)


## See `IntroCinematic.opening_closer`.
func opening_closer() -> float:
	return _intro.opening_closer()


func play() -> void:
	set_process_input(true)
	_intro.play(_run)


## The game reads no press while the intro runs, so none turns into mining or `use` at the handoff. The skip
## waits for the release for the same reason: a button still down would count as held in the game.
func _input(event: InputEvent) -> void:
	if not (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton):
		return
	get_viewport().set_input_as_handled()
	if event.is_pressed():
		_pressed = true
	elif _pressed:  # not the release of the click or key that started the game
		_intro.skip()


## Leaves the game on screen while the intro's sound fades out.
func _end() -> void:
	set_process_input(false)
	_intro.visible = false
	var fade := create_tween()
	fade.tween_interval(IntroCinematic.SOUND_FADE_SECONDS)
	fade.tween_callback(queue_free)
