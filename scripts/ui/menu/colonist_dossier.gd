class_name ColonistDossier
extends Control
## Everything about one colonist, opened from character select: a turning preview, the story and both
## perks. Left and right flip through the colonists; Choose picks the one on screen.

signal chosen(index: int)
signal closed

const PANEL_WIDTH := 1000.0
const BUTTON_HEIGHT := 54.0
const STAGE := Vector2(320, 440)
const SPRITE_SCALE := 1.7
const TURN_SECONDS := 0.6  # one of the eight facings
const DRAG_STEP := 36.0  # px of horizontal drag per facing
const SHADE := Color(0.01, 0.02, 0.05, 0.82)

var shown := 0
var title: Label
var choose_button: NeonButton
var close_button: NeonButton
var _tabs: Array[Button] = []
var _role: Label
var _bio: Label
var _off_duty: Label
var _perks: VBoxContainer
var _stage: Control
var _preview: ColonistSprite
var _turn := 1.0  # facing, fractional while it turns on its own
var _drag := 0.0
var _dragging := false


func _init(start: int) -> void:
	shown = start
	set_anchors_preset(PRESET_FULL_RECT)


func _ready() -> void:
	var shade := ColorRect.new()  # also keeps clicks off the screen behind
	shade.color = SHADE
	shade.set_anchors_preset(PRESET_FULL_RECT)
	add_child(shade)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(PRESET_FULL_RECT)
	add_child(centre)
	var panel := GlassPanel.new()
	panel.custom_minimum_size.x = PANEL_WIDTH
	centre.add_child(panel)
	var inset := MarginContainer.new()  # breathing room on top of the panel's own
	for side in ["left", "top", "right", "bottom"]:
		inset.add_theme_constant_override("margin_" + side, UiSpace.M)
	panel.add_child(inset)
	var page := _box(VBoxContainer.new(), UiSpace.L, inset)

	var tabs := _box(HBoxContainer.new(), UiSpace.S, page)
	for i in Characters.PRESETS.size():
		var tab := Button.new()
		tab.text = String(Characters.PRESETS[i].name)
		tab.toggle_mode = true
		tab.focus_mode = FOCUS_NONE  # left and right flip instead
		tab.custom_minimum_size.y = UiSpace.CONTROL_H
		tab.size_flags_horizontal = SIZE_EXPAND_FILL
		tab.add_theme_font_size_override("font_size", 15)
		tab.pressed.connect(show_colonist.bind(i))
		tabs.add_child(tab)
		_tabs.append(tab)

	var body := _box(HBoxContainer.new(), UiSpace.L, page)
	_stage = Control.new()
	_stage.custom_minimum_size = STAGE
	_stage.mouse_default_cursor_shape = CURSOR_DRAG
	_stage.draw.connect(_draw_stage)
	_stage.gui_input.connect(_on_stage_input)
	body.add_child(_stage)
	_preview = ColonistSprite.new()
	_preview.scale = Vector2.ONE * SPRITE_SCALE
	_preview.position = Vector2(STAGE.x * 0.5, STAGE.y - 60.0)
	_stage.add_child(_preview)

	var text := _box(VBoxContainer.new(), UiSpace.L, body)  # who, story, perks, off duty
	text.size_flags_horizontal = SIZE_EXPAND_FILL
	var who := _box(VBoxContainer.new(), UiSpace.TIGHT, text)
	title = MenuTheme.label("", 36, MenuTheme.TEXT, 4, 0.5)
	who.add_child(title)
	_role = MenuTheme.label("", 15, MenuTheme.TEAL, 6)
	who.add_child(_role)
	_bio = MenuTheme.label("", 16, MenuTheme.TEXT, 1)
	text.add_child(_bio)
	text.add_child(HSeparator.new())
	var section := _box(VBoxContainer.new(), UiSpace.M, text)
	section.add_child(MenuTheme.label("PERKS", 18, MenuTheme.SUN, 5, 0.3))
	_perks = _box(VBoxContainer.new(), UiSpace.M, section)
	_off_duty = MenuTheme.label("", 14, MenuTheme.DIM, 1)
	_off_duty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_child(_off_duty)

	var buttons := _box(HBoxContainer.new(), UiSpace.M, page)  # the two ends of the dialog
	close_button = NeonButton.new("CLOSE")
	close_button.custom_minimum_size.y = BUTTON_HEIGHT
	close_button.fit_width()
	close_button.pressed.connect(func() -> void: closed.emit())
	buttons.add_child(close_button)
	choose_button = NeonButton.new("CHOOSE")
	choose_button.custom_minimum_size.y = BUTTON_HEIGHT
	choose_button.size_flags_horizontal = SIZE_SHRINK_END | SIZE_EXPAND
	choose_button.pressed.connect(choose)
	buttons.add_child(choose_button)
	_keep_focus(close_button, choose_button)
	_keep_focus(choose_button, close_button)
	show_colonist(shown)
	choose_button.grab_focus.call_deferred()


## Up, down and Tab never leave the dialog: the screen behind it is only dimmed, so its buttons could take focus.
func _keep_focus(button: Control, other: Control) -> void:
	button.focus_neighbor_top = button.get_path_to(button)
	button.focus_neighbor_bottom = button.get_path_to(button)
	button.focus_next = button.get_path_to(other)
	button.focus_previous = button.get_path_to(other)


func show_colonist(index: int) -> void:
	shown = posmod(index, Characters.PRESETS.size())
	var c: Dictionary = Characters.PRESETS[shown]
	for i in _tabs.size():
		_tabs[i].set_pressed_no_signal(i == shown)
		var tint: Color = c.accent if i == shown else MenuTheme.DIM
		for state in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color"]:
			_tabs[i].add_theme_color_override(state, tint)
	title.text = String(c.name).to_upper()
	_role.text = String(c.role).to_upper()
	_role.add_theme_color_override("font_color", c.accent)
	_bio.text = c.bio
	_off_duty.text = "Off duty: %s" % c.off_duty
	choose_button.text = "CHOOSE %s" % String(c.name).get_slice(" ", 0).to_upper()
	choose_button.fit_width()
	choose_button.queue_redraw()
	_preview.suit_color = c.suit
	_preview.accent_color = c.accent
	for old in _perks.get_children():
		_perks.remove_child(old)
		old.queue_free()
	for perk: Dictionary in c.perks:
		var row := _box(VBoxContainer.new(), UiSpace.TIGHT, _perks)
		row.add_child(MenuTheme.label(perk.name, 20, c.accent, 2, 0.3))
		var effect := MenuTheme.label(perk.text, 15, MenuTheme.TEXT, 1)
		effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(effect)
	_stage.queue_redraw()


func step(by: int) -> void:
	show_colonist(shown + by)


func choose() -> void:
	chosen.emit(shown)


func _process(delta: float) -> void:
	if not _dragging:
		_turn += delta / TURN_SECONDS
	_preview.direction = int(_turn)


func _input(event: InputEvent) -> void:
	var by := int(event.is_action_pressed("ui_right")) - int(event.is_action_pressed("ui_left"))
	var cancel := event.is_action_pressed("ui_cancel")
	if by == 0 and not cancel:
		return
	get_viewport().set_input_as_handled()  # first: closing takes this screen out of the tree
	if cancel:
		closed.emit()
	else:
		step(by)


func _on_stage_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
		_drag = 0.0
	elif event is InputEventMouseMotion and _dragging:
		_drag += event.relative.x
		while absf(_drag) >= DRAG_STEP:
			_turn = posmod(int(_turn) - int(signf(_drag)), ColonistSprite.DIRS)
			_drag -= signf(_drag) * DRAG_STEP


## The glow and pedestal under the preview, in the colonist's accent colour.
func _draw_stage() -> void:
	var accent: Color = Characters.PRESETS[shown].accent
	var base := _preview.position - Vector2(0, 6)
	for i in 6:
		_stage.draw_circle(base - Vector2(0, 100), 130.0 - i * 20.0, Color(accent, 0.025))
	_stage.draw_set_transform(base, 0, Vector2(1, 0.3))
	_stage.draw_circle(Vector2.ZERO, 105, Color(accent, 0.2))
	_stage.draw_arc(Vector2.ZERO, 105, 0, TAU, 48, Color(accent, 0.8), 2.0, true)
	_stage.draw_set_transform(Vector2.ZERO)
	_stage.draw_string(MenuTheme.font(2), Vector2(0, STAGE.y - 6.0), "DRAG TO TURN",
		HORIZONTAL_ALIGNMENT_CENTER, STAGE.x, 12, Color(MenuTheme.DIM, 0.8))


func _box(box: BoxContainer, gap: int, parent: Control) -> BoxContainer:
	box.add_theme_constant_override("separation", gap)
	parent.add_child(box)
	return box
