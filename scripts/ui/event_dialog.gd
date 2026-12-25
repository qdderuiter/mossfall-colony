class_name EventDialog
extends GlassPanel
## Modal-style queued dialog for weather and sky event warnings/starts (#442).
## Queues concurrent events so they never stack, pauses GameClock while open,
## resumes on OK or Esc, and tracks shown occurrence keys for save/load dedupe.

signal closed(event_key: String)
signal show_requested(cell: Vector2i)

## This panel's row in the HUD: see PANEL_SHAPE in hud.gd.
const HUD_PANEL := {"name": "EventDialog", "when": "start", "order": 400, "anchor": Control.PRESET_CENTER, "at": Vector2(-WIDTH * 0.5, -110.0)}
const WIDTH := 460.0
const TITLE_SIZE := 22
const BODY_SIZE := 16
const ICON_SIZE := 28
const GAP := UiSpace.M

var queue: Array[Dictionary] = []
var current_event: Dictionary = {}
var last_event: Dictionary = {}
var shown_keys: Dictionary = {}  # "event_id:day:phase" -> true
var is_open := false
var covered := false  # true while the dawn card is up: the popup waits, hidden, and takes no keys

var _prev_speed := 1
var _box: VBoxContainer
var _icon_label: Label
var _title_label: Label
var _body_label: Label
var _show_btn: Button
var _ok_btn: Button


func _init() -> void:
	theme = MenuTheme.make()
	custom_minimum_size = Vector2(WIDTH, 0)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", GAP)
	add_child(_box)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", UiSpace.S)
	_icon_label = MenuTheme.label("!", ICON_SIZE, MenuTheme.SUN, 2, 0.4)
	_title_label = MenuTheme.label("", TITLE_SIZE, MenuTheme.TEXT, 2, 0.4)
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_icon_label)
	head.add_child(_title_label)
	_box.add_child(head)

	_body_label = MenuTheme.label("", BODY_SIZE, MenuTheme.DIM, 1)
	_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_label.custom_minimum_size = Vector2(WIDTH - UiSpace.L * 2, 0)
	_box.add_child(_body_label)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", UiSpace.S)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_show_btn = Button.new()
	_show_btn.name = "ShowMeButton"
	_show_btn.text = "SHOW ME"
	_show_btn.custom_minimum_size = Vector2(116, 36)
	_show_btn.visible = false
	_show_btn.add_theme_stylebox_override("normal", _btn_box(Color(MenuTheme.TEAL, 0.14), Color(MenuTheme.TEAL, 0.6)))
	_show_btn.add_theme_stylebox_override("hover", _btn_box(Color(MenuTheme.TEAL, 0.28), MenuTheme.TEAL))
	_show_btn.add_theme_stylebox_override("pressed", _btn_box(Color(MenuTheme.TEAL, 0.36), MenuTheme.TEAL))
	_show_btn.add_theme_stylebox_override("focus", _btn_box(Color(MenuTheme.TEAL, 0.22), MenuTheme.TEAL))
	_show_btn.add_theme_font_size_override("font_size", 15)
	_show_btn.add_theme_color_override("font_color", MenuTheme.TEXT)
	_show_btn.pressed.connect(_on_show_pressed)
	_ok_btn = Button.new()
	_ok_btn.name = "OkButton"
	_ok_btn.text = "OK"
	_ok_btn.custom_minimum_size = Vector2(96, 36)
	_ok_btn.add_theme_stylebox_override("normal", _btn_box(Color(MenuTheme.SUN, 0.9), MenuTheme.SUN))
	_ok_btn.add_theme_stylebox_override("hover", _btn_box(MenuTheme.SUN.lightened(0.12), Color.WHITE))
	_ok_btn.add_theme_stylebox_override("pressed", _btn_box(MenuTheme.SUN.darkened(0.1), MenuTheme.SUN))
	_ok_btn.add_theme_stylebox_override("focus", _btn_box(MenuTheme.SUN.lightened(0.08), Color.WHITE))
	_ok_btn.add_theme_font_size_override("font_size", 15)
	_ok_btn.add_theme_color_override("font_color", Color(0.14, 0.08, 0.04))
	_ok_btn.add_theme_color_override("font_hover_color", Color(0.14, 0.08, 0.04))
	_ok_btn.add_theme_color_override("font_focus_color", Color(0.14, 0.08, 0.04))
	_ok_btn.add_theme_color_override("font_pressed_color", Color(0.14, 0.08, 0.04))
	_ok_btn.pressed.connect(dismiss)
	buttons.add_child(spacer)
	buttons.add_child(_show_btn)
	buttons.add_child(_ok_btn)
	_box.add_child(buttons)


func _btn_box(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(UiSpace.RADIUS_CONTROL)
	sb.content_margin_left = UiSpace.M
	sb.content_margin_right = UiSpace.M
	sb.content_margin_top = UiSpace.S
	sb.content_margin_bottom = UiSpace.S
	return sb


## Queues an event dialog if its occurrence key has not been shown before.
## Returns true when queued/opened, false when deduplicated.
func enqueue(event_data: Dictionary, force := false) -> bool:
	var key := str(event_data.get("key", ""))
	if not force and key != "" and shown_keys.has(key):
		return false
	if key != "":
		shown_keys[key] = true
	queue.append(event_data.duplicate())
	if not is_open:
		_show_next()
	return true


## Reopens the most recently shown event dialog (from the compact weather icon chip).
func reopen_last() -> bool:
	if last_event.is_empty():
		return false
	if is_open:
		return true
	queue.push_front(last_event.duplicate())
	_show_next()
	return true


## Dismisses the active dialog, advancing the queue or resuming GameClock when empty.
func dismiss() -> void:
	if not is_open:
		return
	var done_key := str(current_event.get("key", ""))
	current_event = {}
	closed.emit(done_key)
	if not queue.is_empty():
		_show_next()
	else:
		is_open = false
		visible = false
		if GameClock.is_event_paused():
			GameClock.pause_reason = ""
		GameClock.set_speed_index(_prev_speed)


## Hides an open popup under a full-screen card and brings it back afterwards. Hiding also drops its button focus,
## so the key that closes the card cannot press OK.
func set_covered(value: bool) -> void:
	covered = value
	visible = is_open and not covered
	if visible:
		_ok_btn.grab_focus.call_deferred()


func _show_next() -> void:
	if queue.is_empty():
		return
	var was_open := is_open
	if not was_open:
		_prev_speed = GameClock.speed_index
		is_open = true
	current_event = queue.pop_front()
	last_event = current_event.duplicate()
	var title: String = str(current_event.get("title", "Event")).strip_edges()
	if title.is_empty():
		title = "Event"
	if not was_open or GameClock.is_event_paused():
		GameClock.pause_for_event(title)
	_icon_label.text = str(current_event.get("icon", "●"))
	_icon_label.add_theme_color_override("font_color", current_event.get("color", MenuTheme.SUN))
	_title_label.text = str(current_event.get("title", "Event"))
	_body_label.text = str(current_event.get("body", ""))
	var target: Variant = current_event.get("target_cell", null)
	_show_btn.visible = target is Vector2i
	visible = not covered
	if is_inside_tree():
		_ok_btn.grab_focus.call_deferred()


func _on_show_pressed() -> void:
	var target: Variant = current_event.get("target_cell", null)
	if target is Vector2i:
		show_requested.emit(target)
	dismiss()


func _unhandled_input(event: InputEvent) -> void:
	if is_open and event.is_action_pressed("p1_cancel"):
		dismiss()
		get_viewport().set_input_as_handled()


func to_save() -> Array[String]:
	var out: Array[String] = []
	for k: String in shown_keys:
		out.append(k)
	return out


func from_save(keys: Array) -> void:
	shown_keys.clear()
	for k: Variant in keys:
		shown_keys[str(k)] = true
