extends Control
## Pick a preset colonist, then launch into the game.

const GAME := "res://scenes/main.tscn"
const MENU := "res://scenes/menu/main_menu.tscn"

var cards: Array[CharacterCard] = []
var selected: CharacterCard
var launch_button: NeonButton
var name_input: LineEdit
var _row: HBoxContainer
var _name_edited := false


func _ready() -> void:
	theme = MenuTheme.make()
	set_anchors_preset(PRESET_FULL_RECT)
	add_child(SpaceBackground.new(SpaceBackground.Layout.HORIZON))

	var header := VBoxContainer.new()
	header.position = Vector2(110, 70)
	header.add_theme_constant_override("separation", 2)
	header.add_child(MenuTheme.label("SINGLE PLAYER  //  STEP 1 OF 1", 14, MenuTheme.TEAL, 6))
	header.add_child(MenuTheme.label("CHOOSE YOUR COLONIST", 48, MenuTheme.TEXT, 6, 0.5))
	header.add_child(MenuTheme.label("Who steps out of the lander first? Roles are just for show in the prototype.", 16, MenuTheme.DIM, 1))
	add_child(header)

	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", 34)
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.set_anchors_preset(PRESET_CENTER)
	_row.grow_horizontal = GROW_DIRECTION_BOTH
	_row.grow_vertical = GROW_DIRECTION_BOTH
	add_child(_row)
	for c in Characters.PRESETS:
		var card := CharacterCard.new(c)
		card.pressed.connect(_on_card_pressed.bind(card))
		card.focus_entered.connect(_select.bind(card))
		_row.add_child(card)
		cards.append(card)

	var name_panel := GlassPanel.new()
	name_panel.name = "NameBar"
	name_panel.set_anchors_preset(PRESET_CENTER_BOTTOM)
	name_panel.grow_horizontal = GROW_DIRECTION_BOTH
	name_panel.grow_vertical = GROW_DIRECTION_BEGIN
	name_panel.position = Vector2(0, -104)
	var name_bar := HBoxContainer.new()
	name_bar.add_theme_constant_override("separation", 12)
	name_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	name_bar.add_child(MenuTheme.label("NAME", 14, MenuTheme.TEAL, 4))
	name_input = LineEdit.new()
	name_input.name = "ColonistNameInput"
	name_input.max_length = Characters.MAX_NAME_LEN
	name_input.placeholder_text = "Colonist name"
	name_input.custom_minimum_size = Vector2(220, 38)
	name_input.add_theme_font_size_override("font_size", 18)
	name_input.add_theme_color_override("font_color", MenuTheme.TEXT)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.06, 0.09, 0.14, 0.92)
	box.border_color = Color(MenuTheme.TEAL, 0.65)
	box.set_border_width_all(1)
	box.set_corner_radius_all(8)
	box.content_margin_left = 12.0
	box.content_margin_right = 12.0
	name_input.add_theme_stylebox_override("normal", box)
	var box_focus := box.duplicate() as StyleBoxFlat
	box_focus.border_color = MenuTheme.SUN
	box_focus.set_border_width_all(2)
	name_input.add_theme_stylebox_override("focus", box_focus)
	name_input.text_changed.connect(_on_name_changed)
	name_input.text_submitted.connect(func(_t: String) -> void:
		_update_launch_label()
		name_input.release_focus())
	name_input.focus_entered.connect(func() -> void: GameSession.typing = true)
	name_input.focus_exited.connect(func() -> void: GameSession.typing = false)
	name_bar.add_child(name_input)
	name_panel.add_child(name_bar)
	add_child(name_panel)

	var back := NeonButton.new("BACK")
	back.custom_minimum_size = Vector2(200, 54)
	back.set_anchors_preset(PRESET_BOTTOM_LEFT)
	back.position = Vector2(110, -130)
	back.pressed.connect(_on_back)
	add_child(back)
	launch_button = NeonButton.new("LAUNCH")
	launch_button.custom_minimum_size = Vector2(330, 54)
	launch_button.set_anchors_preset(PRESET_BOTTOM_RIGHT)
	launch_button.grow_horizontal = GROW_DIRECTION_BEGIN
	launch_button.position = Vector2(-440, -130)
	launch_button.pressed.connect(launch)
	add_child(launch_button)
	# Keyboard/gamepad: down from the cards goes to Launch.
	for card in cards:
		card.focus_neighbor_bottom = card.get_path_to(launch_button)
	launch_button.focus_neighbor_top = launch_button.get_path_to(cards[0])
	back.focus_neighbor_top = back.get_path_to(cards[0])

	var start := 0
	if GameSession.character_ids.size() > 0:
		for i in cards.size():
			if cards[i].character.id == GameSession.character_ids[0]:
				start = i
	_select(cards[start])
	cards[start].grab_focus.call_deferred()
	_intro()


func _exit_tree() -> void:
	GameSession.typing = false


func _intro() -> void:
	var tw := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	for i in cards.size():
		cards[i].modulate.a = 0.0
		tw.tween_property(cards[i], "modulate:a", 1.0, 0.4).set_delay(0.1 + i * 0.08)


func _on_name_changed(_new_text: String) -> void:
	_name_edited = true
	_update_launch_label()


func _update_launch_label() -> void:
	if selected == null or launch_button == null:
		return
	var fallback := String(selected.character.name).get_slice(" ", 0)
	var shown := Characters.sanitize_name(name_input.text, fallback) if name_input != null else fallback
	launch_button.text = "LAUNCH AS %s" % shown.to_upper()


func _select(card: CharacterCard) -> void:
	selected = card
	for c in cards:
		c.selected = c == card
	if name_input != null and not _name_edited:
		name_input.text = String(card.character.name).get_slice(" ", 0)
	_update_launch_label()


func _on_card_pressed(card: CharacterCard) -> void:
	# First press selects, pressing the selected card again launches.
	if selected == card:
		launch()
	else:
		_select(card)


func launch() -> void:
	GameSession.typing = false
	GameSession.set_character(1, selected.character.id)
	GameSession.set_character_name(1, name_input.text if name_input != null else "")
	Transition.go(self, GAME)


func _on_back() -> void:
	GameSession.typing = false
	Transition.go(self, MENU)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if name_input != null and name_input.has_focus():
			name_input.release_focus()
			get_viewport().set_input_as_handled()
			return
		_on_back()
		get_viewport().set_input_as_handled()
