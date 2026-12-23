class_name PhotoMode
extends Node
## Photo mode (F12 or the pause menu): hides the HUD, frees the camera (see CameraRig.start_photo), grades the
## picture and saves it at twice the window size. It follows the pause menu's rules: `GameSession.menu_open`
## keeps this machine's players still, and game time stops unless the run is shared online (#596).

const FILTER_SHADER := preload("res://scripts/ui/photo_filter.gdshader")
const FILTER_LAYER := 1  # over the weather veils (layer 0); everything from layer 1 up is hidden while in here
const UI_LAYER := PauseMenu.LAYER + 5
const SHOT_SCALE := 2  # saved width and height, as a multiple of the window's
const TOAST_SECONDS := 8.0  # long enough to read the path and reach the button
const SETTLE_FRAMES := 2  # one to resize the render target, one to draw into it
const ORBIT_SPEED := 70.0  # degrees per second
const ROLL_SPEED := 40.0  # degrees per second
const ZOOM_RATE := 2.0  # zoom factor per second of holding a zoom key or trigger
const DRAG_DEGREES := 0.3  # degrees of orbit per pixel dragged
const DRAG_PAN := 1.5  # makes a right-drag keep up with the pointer at zoom 1
const TRIGGER_DEADZONE := 0.2
const FILTERS: Array[Dictionary] = [
	{"name": "Natural", "tint": Vector3.ONE, "lift": Vector3.ZERO, "saturation": 1.0, "contrast": 1.0},
	{"name": "Warm", "tint": Vector3(1.1, 1.0, 0.85), "lift": Vector3(0.03, 0.01, 0.0), "saturation": 1.08, "contrast": 1.0},
	{"name": "Cool", "tint": Vector3(0.85, 0.98, 1.15), "lift": Vector3(0.0, 0.01, 0.04), "saturation": 0.92, "contrast": 1.0},
	{"name": "Golden hour", "tint": Vector3(1.2, 0.97, 0.7), "lift": Vector3(0.08, 0.03, 0.0), "saturation": 1.18, "contrast": 1.08},
]
const HINT := "{move} pan  ·  {camera_rotate_left}/{camera_rotate_right} orbit  ·  R/F tilt  ·  Z/C roll  ·  -/= zoom  ·  drag to orbit or pan
Tab filter  ·  G depth of field  ·  Space save  ·  O open folder  ·  Esc leave
Pad: sticks pan and orbit  ·  triggers zoom  ·  LB/RB roll  ·  X filter  ·  Y depth of field  ·  A save  ·  B leave"

## Where pictures go; tests and captures point it elsewhere.
static var dir := "user://photos"

var main: Node  # the run (main.gd): camera, status_lamps
var is_open := false
var filter_index := 0
var depth_of_field := true
var _hidden: Array[Node] = []  # what `open` hid, shown again by `close`
var _holds_clock := false
var _return_speed := 1
var _leaving := false  # the leave key is down; leaving waits for its release so the game never sees the press
var _taking := false
var _toast_left := 0.0
var _filter_layer := CanvasLayer.new()
var _ui_layer := CanvasLayer.new()
var _material := ShaderMaterial.new()
var _filter_label: Label
var _toast: GlassPanel
var _toast_label: Label


func _ready() -> void:
	_filter_layer.layer = FILTER_LAYER
	add_child(_filter_layer)
	_material.shader = FILTER_SHADER
	var grade := ColorRect.new()
	grade.material = _material
	grade.set_anchors_preset(Control.PRESET_FULL_RECT)
	grade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_filter_layer.add_child(grade)
	_ui_layer.layer = UI_LAYER
	add_child(_ui_layer)
	_build_ui()
	_filter_layer.visible = false
	_ui_layer.visible = false


func _exit_tree() -> void:
	if is_open:  # the scene changed under us, e.g. the host left
		GameSession.menu_open = false
		GameSession.photo_open = false


func open() -> void:
	if is_open or GameSession.menu_open or GameSession.typing:
		return
	is_open = true
	_leaving = false
	_sync_clock_hold()
	GameSession.menu_open = true
	GameSession.photo_open = true
	_hide_hud()
	main.camera.start_photo()
	main.camera.set_photo_depth_of_field(depth_of_field)
	set_filter(filter_index)
	_toast.visible = false
	_filter_layer.visible = true
	_ui_layer.visible = true


func close() -> void:
	if not is_open:
		return
	is_open = false
	GameSession.menu_open = false
	GameSession.photo_open = false
	_sync_clock_hold()
	main.camera.end_photo()
	for node: Node in _hidden:
		if is_instance_valid(node):
			node.set("visible", true)
	_hidden.clear()
	_filter_layer.visible = false
	_ui_layer.visible = false


func set_filter(index: int) -> void:
	filter_index = posmod(index, FILTERS.size())
	var filter: Dictionary = FILTERS[filter_index]
	for key: String in ["tint", "lift", "saturation", "contrast"]:
		_material.set_shader_parameter(key, filter[key])
	_filter_label.text = "PHOTO MODE  ·  %s" % filter.name


## Renders one frame at SHOT_SCALE times the window size, without the photo mode panels, and saves it.
func take() -> void:
	if _taking or not is_open:
		return
	_taking = true
	_ui_layer.visible = false
	var window := get_window()
	var mode := window.content_scale_mode
	var aspect := window.content_scale_aspect
	var size := window.content_scale_size
	# In viewport stretch mode the whole frame is drawn at content_scale_size, whatever the window shows.
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	window.content_scale_size = window.size * SHOT_SCALE
	for i in SETTLE_FRAMES:
		await RenderingServer.frame_post_draw
	var frame := get_viewport().get_texture().get_image()
	window.content_scale_mode = mode
	window.content_scale_aspect = aspect
	window.content_scale_size = size
	_ui_layer.visible = is_open
	_taking = false
	save_photo(frame)


## Writes `frame` as a dated PNG, SHOT_SCALE times the window size, and says where. Returns the path, "" on failure.
func save_photo(frame: Image) -> String:
	if frame == null or frame.is_empty():
		_show_toast("Could not save the photo")
		return ""
	var target := get_window().size * SHOT_SCALE
	if frame.get_size() != target:
		frame.resize(target.x, target.y, Image.INTERPOLATE_LANCZOS)
	DirAccess.make_dir_recursive_absolute(dir)
	# e.g. "2026-12-22T14:03:05" -> "colony_2026-12-22_14-03-05"
	var stem := "%s/colony_%s" % [dir, Time.get_datetime_string_from_system().replace("T", "_").replace(":", "-")]
	var path := stem + ".png"
	var n := 2
	while FileAccess.file_exists(path):  # two pictures within a second
		path = "%s_%d.png" % [stem, n]
		n += 1
	if frame.save_png(path) != OK:
		_show_toast("Could not save the photo")
		return ""
	_show_toast("Saved %s" % ProjectSettings.globalize_path(path))
	return path


func open_folder() -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	OS.shell_open(ProjectSettings.globalize_path(dir))


## Swallows every key and pad event while open, so nothing else in the run reacts. Mouse events go to the
## full screen catcher (`_on_mouse`); F3, F10, F11 and Alt+Enter keep working.
func _input(event: InputEvent) -> void:
	if not is_open or event is InputEventMouse:
		return
	var key := event as InputEventKey
	if key != null and (key.physical_keycode in InputSetup.RESERVED_KEYS or (key.alt_pressed and key.physical_keycode == KEY_ENTER)):
		return
	get_viewport().set_input_as_handled()
	if _is_leave(event):
		if event.is_pressed():
			_leaving = true
		elif _leaving:
			close()
	elif not event.is_pressed() or event.is_echo():
		return
	elif event.is_action_pressed("photo_mode"):
		close()
	elif key != null:
		_press_key(key.physical_keycode)
	elif event is InputEventJoypadButton:
		_press_button((event as InputEventJoypadButton).button_index)


func _unhandled_input(event: InputEvent) -> void:
	if not is_open and event.is_action_pressed("photo_mode") and not GameSession.menu_open and not GameSession.typing:
		open()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_toast_left = maxf(_toast_left - delta, 0.0)
	_toast.visible = _toast_left > 0.0
	_sync_clock_hold()  # a player on another machine may join or leave meanwhile
	if not is_open or _taking:
		return
	var cam: CameraRig = main.camera
	cam.photo_pan(Input.get_vector("p1_left", "p1_right", "p1_up", "p1_down"), delta)
	var turn := Input.get_vector("p1_aim_left", "p1_aim_right", "p1_aim_up", "p1_aim_down")
	turn.x += Input.get_axis("camera_rotate_left", "camera_rotate_right")
	turn.y += _key_axis(KEY_R, KEY_F)
	cam.photo_orbit(turn * ORBIT_SPEED * delta)
	cam.photo_roll_by((_key_axis(KEY_Z, KEY_C) + _pad_axis_of_buttons(JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER)) * ROLL_SPEED * delta)
	var zoom := _key_axis(KEY_MINUS, KEY_EQUAL) + _trigger(JOY_AXIS_TRIGGER_RIGHT) - _trigger(JOY_AXIS_TRIGGER_LEFT)
	cam.photo_zoom_by(pow(ZOOM_RATE, zoom * delta))


## Stops time while open offline, and puts the speed back when that no longer holds (as PauseMenu does).
func _sync_clock_hold() -> void:
	var hold := is_open and not GameClock.is_shared_online()
	if hold == _holds_clock:
		return
	_holds_clock = hold
	if hold:
		_return_speed = GameClock.speed_index
		GameClock.set_speed_index(0)
	else:
		GameClock.set_speed_index(_return_speed)


func _is_leave(event: InputEvent) -> bool:
	var button := event as InputEventJoypadButton
	if button != null:
		return button.button_index == JOY_BUTTON_B
	return event is InputEventKey and (event.is_action("p1_cancel") or event.is_action("p2_cancel"))


func _press_key(code: Key) -> void:
	match code:
		KEY_SPACE, KEY_ENTER:
			take()
		KEY_TAB:
			set_filter(filter_index + 1)
		KEY_G:
			_toggle_depth_of_field()
		KEY_O:
			open_folder()


func _press_button(button: JoyButton) -> void:
	match button:
		JOY_BUTTON_A:
			take()
		JOY_BUTTON_X:
			set_filter(filter_index + 1)
		JOY_BUTTON_Y:
			_toggle_depth_of_field()


func _toggle_depth_of_field() -> void:
	depth_of_field = not depth_of_field
	main.camera.set_photo_depth_of_field(depth_of_field)


func _on_mouse(event: InputEvent) -> void:
	var cam: CameraRig = main.camera
	var click := event as InputEventMouseButton
	var motion := event as InputEventMouseMotion
	if click != null and click.pressed:
		if click.button_index == MOUSE_BUTTON_WHEEL_UP:
			cam.photo_zoom_by(CameraRig.ZOOM_STEP)
		elif click.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			cam.photo_zoom_by(1.0 / CameraRig.ZOOM_STEP)
	elif motion != null and motion.button_mask & MOUSE_BUTTON_MASK_LEFT:
		cam.photo_orbit(Vector2(-motion.relative.x, motion.relative.y) * DRAG_DEGREES)
	elif motion != null and motion.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		# pan speed is per second, so feed it the drag as a distance: pixels over the view height
		var drag := -motion.relative / get_viewport().get_visible_rect().size.y
		cam.photo_pan(drag.normalized(), drag.length() * DRAG_PAN)


## Every HUD layer and 3D marker, so only the world (and its weather) is left in the picture.
func _hide_hud() -> void:
	var nodes := get_tree().root.find_children("*", "CanvasLayer", true, false).filter(
			func(n: Node) -> bool: return (n as CanvasLayer).layer > 0 and n != _filter_layer and n != _ui_layer)
	nodes.append(main.status_lamps)
	for node: Node in nodes:
		if node != null and node.get("visible"):
			node.set("visible", false)
			_hidden.append(node)


func _show_toast(text: String) -> void:
	_toast_label.text = text
	_toast_left = TOAST_SECONDS
	_toast.visible = true


static func _key_axis(negative: Key, positive: Key) -> float:
	return float(Input.is_physical_key_pressed(positive)) - float(Input.is_physical_key_pressed(negative))


static func _pad_axis_of_buttons(negative: JoyButton, positive: JoyButton) -> float:
	var out := 0.0
	for pad in Input.get_connected_joypads():
		out += float(Input.is_joy_button_pressed(pad, positive)) - float(Input.is_joy_button_pressed(pad, negative))
	return clampf(out, -1.0, 1.0)


static func _trigger(axis: JoyAxis) -> float:
	var out := 0.0
	for pad in Input.get_connected_joypads():
		out = maxf(out, Input.get_joy_axis(pad, axis))
	return out if out > TRIGGER_DEADZONE else 0.0


func _build_ui() -> void:
	var root := Control.new()
	root.theme = MenuTheme.make()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP  # clicks and the wheel must not reach the game
	root.gui_input.connect(_on_mouse)
	_ui_layer.add_child(root)
	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_FULL_RECT)
	column.alignment = BoxContainer.ALIGNMENT_END
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", UiSpace.M)
	root.add_child(column)
	_toast = GlassPanel.new()
	_toast.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(_toast)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UiSpace.M)
	_toast.add_child(row)
	_toast_label = MenuTheme.label("", 15, MenuTheme.TEXT, 1)
	row.add_child(_toast_label)
	var folder := Button.new()
	folder.text = "Open folder"
	folder.focus_mode = Control.FOCUS_NONE  # Space takes the picture
	folder.pressed.connect(open_folder)
	row.add_child(folder)
	_filter_label = MenuTheme.label("", 20, MenuTheme.SUN, 4, 0.4)
	_filter_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_filter_label)
	var hint := MenuTheme.label(InputSetup.with_keys(HINT), 14, MenuTheme.TEXT, 1, 0.4)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(hint)
	var margin := Control.new()
	margin.custom_minimum_size.y = UiSpace.S
	column.add_child(margin)
