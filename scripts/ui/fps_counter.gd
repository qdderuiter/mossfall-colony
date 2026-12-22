class_name FpsCounter extends CanvasLayer
## F3 readout of frames per second and frame time, on top of every scene.

const TOGGLE_KEY := KEY_F3
const REFRESH_SECONDS := 0.25  # fast enough to follow a hitch, slow enough to read
const ABOVE_MENUS := 100

var label := Label.new()
var _age := 0.0
var _frames := 0


func _ready() -> void:
	layer = ABOVE_MENUS
	process_mode = Node.PROCESS_MODE_ALWAYS  # keep measuring while paused
	label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 8)
	label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_constant_override("outline_size", 5)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	add_child(label)
	visible = GameSettings.show_fps


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or key.keycode != TOGGLE_KEY:
		return
	GameSettings.show_fps = not GameSettings.show_fps
	GameSettings.save()
	visible = _shown()
	get_viewport().set_input_as_handled()


func _shown() -> bool:
	return GameSettings.show_fps and not GameSession.photo_open


func _process(delta: float) -> void:
	# Settings load after this autoload is created, so follow them every frame.
	visible = _shown()
	# delta is scaled by game speed, so undo that to measure real frames.
	_age += delta / maxf(Engine.time_scale, 0.001)
	_frames += 1
	if _age < REFRESH_SECONDS:
		return
	label.text = "%d FPS  %.1f ms" % [roundi(_frames / _age), _age / _frames * 1000.0]
	_age = 0.0
	_frames = 0
