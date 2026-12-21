class_name DevChat extends CanvasLayer
## F10 chat window for talking to the T3 thread that works on this game. Development only:
## `attach` builds it for debug builds that have user://dev_chat.cfg, and never otherwise.
## No _process: the window does nothing until you type, and the bridge polls on a timer.

const TOGGLE_KEY := KEY_F10
const ABOVE_MENUS := 101  # over the FPS counter
const PANEL_SIZE := Vector2(520, 340)
const PANEL_MARGIN := 16
const PANEL_CORNER := 8
const PANEL_PADDING := 10
const YOU_PREFIX := "you: "
const T3_PREFIX := "t3: "
const ERROR_PREFIX := "! "

var bridge := DevChatBridge.new()
var log_lines: Array[String] = []
var _panel := PanelContainer.new()
var _log := RichTextLabel.new()
var _input := LineEdit.new()


## Adds the chat window to `parent` when it is wanted, else returns null without touching the cfg file in release builds.
static func attach(parent: Node, debug_build := OS.is_debug_build(), path := DevChatBridge.CFG_PATH) -> DevChat:
	if not DevChatBridge.is_enabled(debug_build, path):
		return null
	var chat := DevChat.new()
	chat.bridge.load_config(path)
	parent.add_child(chat)
	return chat


func _ready() -> void:
	layer = ABOVE_MENUS
	process_mode = Node.PROCESS_MODE_ALWAYS  # still usable on the pause menu
	add_child(bridge)
	bridge.reply_received.connect(func(text: String) -> void: _append(T3_PREFIX + text))
	bridge.failed.connect(func(message: String) -> void: _append(ERROR_PREFIX + message))
	_panel.theme = MenuTheme.make()
	var backdrop := StyleBoxFlat.new()
	backdrop.bg_color = MenuTheme.DEEP
	backdrop.set_corner_radius_all(PANEL_CORNER)
	backdrop.set_content_margin_all(PANEL_PADDING)
	_panel.add_theme_stylebox_override("panel", backdrop)
	_panel.custom_minimum_size = PANEL_SIZE
	_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, PANEL_MARGIN)
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var column := VBoxContainer.new()
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log.scroll_following = true
	_log.selection_enabled = true
	_log.add_theme_font_size_override("normal_font_size", 16)
	_input.placeholder_text = "Ask T3 for a change, Enter to send"
	_input.text_submitted.connect(_on_submitted)
	_input.focus_entered.connect(func() -> void: GameSession.typing = true)  # same lock the rename fields use: no walking while typing
	_input.focus_exited.connect(func() -> void: GameSession.typing = false)
	column.add_child(_log)
	column.add_child(_input)
	_panel.add_child(column)
	add_child(_panel)
	visible = false


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or key.keycode != TOGGLE_KEY:
		return
	set_open(not visible)
	get_viewport().set_input_as_handled()


func set_open(open: bool) -> void:
	var held_lock := _input.has_focus()
	visible = open
	if open:
		_input.grab_focus()
	else:
		_input.release_focus()
		if held_lock:
			GameSession.typing = false  # a hidden field may never report losing focus; another field's lock stays


func _exit_tree() -> void:
	if _input.has_focus():
		GameSession.typing = false


func _on_submitted(text: String) -> void:
	var message := text.strip_edges()
	if message == "":
		return
	var refusal := bridge.refusal()
	if refusal != "":  # keep the typed text so it can be sent once the reply is in
		_append(ERROR_PREFIX + refusal)
		return
	_input.clear()
	_append(YOU_PREFIX + message)
	bridge.send(message)


func _append(line: String) -> void:
	log_lines.append(line)
	_log.append_text(line.replace("[", "[lb]") + "\n")
