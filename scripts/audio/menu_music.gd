class_name MenuMusic
extends Node
## The menus' track on the Music bus. It lives beside the scenes, so it plays on from screen to screen and behind
## the loading screen, and fades away once a run is ready.

const FILE := "menu.ogg"
const FADE_IN_SECONDS := 2.0
const FADE_OUT_SECONDS := 3.0

static var current: MenuMusic  # the one that plays, null in a run

var player: AudioStreamPlayer
var _fade: Tween


## Starts the track, or leaves it alone when it already plays.
static func start(tree: SceneTree) -> void:
	if is_instance_valid(current):
		return
	current = MenuMusic.new()
	current.name = "MenuMusic"
	tree.root.add_child.call_deferred(current)  # the root is busy while a scene is being set up


## Fades the track away and frees it. Harmless when none plays.
static func fade_out() -> void:
	if not is_instance_valid(current):
		return
	var going := current
	current = null
	if going.is_inside_tree():
		going._fade_to(0.0, FADE_OUT_SECONDS).tween_callback(going.queue_free)
	else:
		going.queue_free()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	GameSettings.ensure_buses()
	player = Music.make_player(FILE)
	add_child(player)
	player.play()
	_fade_to(Music.LEVEL, FADE_IN_SECONDS)


func _fade_to(gain: float, seconds: float) -> Tween:
	if _fade != null:
		_fade.kill()
	_fade = create_tween()
	_fade.tween_property(player, "volume_linear", gain, seconds)
	return _fade
