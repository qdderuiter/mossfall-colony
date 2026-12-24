extends Control
## Pick a preset colonist, then launch into the game.

const OPTIONS := "res://scenes/menu/game_options.tscn"
const MENU := "res://scenes/menu/main_menu.tscn"
const BUTTON_HEIGHT := 54.0

var cards: Array[CharacterCard] = []
var selected: CharacterCard
var launch_button: NeonButton
var dossier_button: NeonButton
var dossier: ColonistDossier  # open over the screen, else null
var name_input: LineEdit
var colony_name_input: LineEdit
var colony_flag_view: ColonyFlagView
var colony_dice_button: Button
var colony_emblem_button: Button
var colony_palette_button: Button
var _row: HBoxContainer
var _name_edited := false
var _colony_emblem := 0
var _colony_palette := 0
var _colony_suggest_idx := 0


func _ready() -> void:
	MenuMusic.start(get_tree())  # reached straight from the tutorial too
	theme = MenuTheme.make()
	set_anchors_preset(PRESET_FULL_RECT)
	add_child(SpaceBackground.new(SpaceBackground.Layout.HORIZON))

	var header := VBoxContainer.new()
	header.position = Vector2(110, 70)
	header.add_theme_constant_override("separation", UiSpace.TIGHT)
	header.add_child(MenuTheme.label("%s  //  STEP 1 OF 2" % GameSession.mode_title(), 14, MenuTheme.TEAL, 6))
	header.add_child(MenuTheme.label("CHOOSE YOUR COLONIST", 48, MenuTheme.TEXT, 6, 0.5))
	header.add_child(MenuTheme.label("Who steps out of the lander first? Each one has two perks of their own.", 16, MenuTheme.DIM, 1))
	add_child(header)

	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", UiSpace.L)
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.set_anchors_preset(PRESET_CENTER)
	_row.grow_horizontal = GROW_DIRECTION_BOTH
	_row.grow_vertical = GROW_DIRECTION_BOTH
	add_child(_row)
	for c in Characters.PRESETS:
		var card := CharacterCard.new(c)
		card.pressed.connect(_on_card_pressed.bind(card))
		card.focus_entered.connect(_on_card_focused.bind(card))
		_row.add_child(card)
		cards.append(card)

	var name_panel := GlassPanel.new()
	name_panel.name = "NameBar"
	name_panel.set_anchors_preset(PRESET_CENTER_BOTTOM)
	name_panel.grow_horizontal = GROW_DIRECTION_BOTH
	name_panel.grow_vertical = GROW_DIRECTION_BEGIN
	name_panel.position = Vector2(0, -(BUTTON_HEIGHT + UiSpace.M * 2))  # clear of the bottom buttons
	name_panel.position.x = -36  # shift slightly left to balance wider LAUNCH AS label on the right
	var name_bar := HBoxContainer.new()
	name_bar.add_theme_constant_override("separation", UiSpace.S)
	name_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	name_bar.add_child(MenuTheme.label("NAME", 13, MenuTheme.TEAL, 3))
	name_input = LineEdit.new()
	name_input.name = "ColonistNameInput"
	name_input.max_length = Characters.MAX_NAME_LEN
	name_input.placeholder_text = "Colonist name"
	name_input.custom_minimum_size = Vector2(140, 36)
	name_input.add_theme_font_size_override("font_size", 16)
	name_input.add_theme_color_override("font_color", MenuTheme.TEXT)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.06, 0.09, 0.14, 0.92)
	box.border_color = Color(MenuTheme.TEAL, 0.65)
	box.set_border_width_all(1)
	box.set_corner_radius_all(8)
	box.content_margin_left = UiSpace.M
	box.content_margin_right = UiSpace.M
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
	name_bar.add_child(MenuTheme.label("·", 16, MenuTheme.DIM, 0))
	_colony_emblem = GameSession.colony_emblem
	_colony_palette = GameSession.colony_palette
	colony_flag_view = ColonyFlagView.new(_colony_emblem, _colony_palette, Vector2(36, 24))
	colony_flag_view.name = "ColonyFlagPreview"
	colony_flag_view.size_flags_vertical = SIZE_SHRINK_CENTER
	name_bar.add_child(colony_flag_view)
	name_bar.add_child(MenuTheme.label("COLONY", 13, MenuTheme.TEAL, 3))
	colony_name_input = LineEdit.new()
	colony_name_input.name = "ColonyNameInput"
	colony_name_input.max_length = ColonyIdentity.MAX_NAME_LEN
	colony_name_input.placeholder_text = ColonyIdentity.DEFAULT_NAME
	colony_name_input.text = GameSession.colony_name
	colony_name_input.custom_minimum_size = Vector2(170, 36)
	colony_name_input.add_theme_font_size_override("font_size", 16)
	colony_name_input.add_theme_color_override("font_color", MenuTheme.TEXT)
	colony_name_input.add_theme_stylebox_override("normal", box)
	colony_name_input.add_theme_stylebox_override("focus", box_focus)
	colony_name_input.text_submitted.connect(func(_t: String) -> void: colony_name_input.release_focus())
	colony_name_input.focus_entered.connect(func() -> void: GameSession.typing = true)
	colony_name_input.focus_exited.connect(func() -> void: GameSession.typing = false)
	name_bar.add_child(colony_name_input)
	colony_dice_button = _make_small_button("DICE", "Suggest next colony name", box, box_focus)
	colony_dice_button.name = "ColonyDiceButton"
	colony_dice_button.custom_minimum_size = Vector2(54, 36)
	colony_dice_button.pressed.connect(_on_colony_dice)
	name_bar.add_child(colony_dice_button)
	colony_emblem_button = _make_small_button(ColonyIdentity.emblem_label(_colony_emblem).to_upper(), "Next flag emblem", box, box_focus)
	colony_emblem_button.name = "ColonyEmblemButton"
	colony_emblem_button.custom_minimum_size = Vector2(82, 36)
	colony_emblem_button.pressed.connect(_on_colony_next_emblem)
	name_bar.add_child(colony_emblem_button)
	colony_palette_button = _make_small_button(str(ColonyIdentity.palette_at(_colony_palette)["name"]).to_upper(), "Next flag colours", box, box_focus)
	colony_palette_button.name = "ColonyPaletteButton"
	colony_palette_button.custom_minimum_size = Vector2(82, 36)
	colony_palette_button.pressed.connect(_on_colony_next_palette)
	name_bar.add_child(colony_palette_button)
	name_panel.add_child(name_bar)
	add_child(name_panel)

	var back := NeonButton.new("BACK")
	back.custom_minimum_size.y = BUTTON_HEIGHT
	back.fit_width()
	back.set_anchors_and_offsets_preset(PRESET_BOTTOM_LEFT, PRESET_MODE_MINSIZE, UiSpace.M)
	back.pressed.connect(_on_back)
	add_child(back)
	launch_button = NeonButton.new("LAUNCH")
	launch_button.custom_minimum_size.y = BUTTON_HEIGHT
	launch_button.fit_width()  # again whenever the name on it changes
	launch_button.set_anchors_and_offsets_preset(PRESET_BOTTOM_RIGHT, PRESET_MODE_MINSIZE, UiSpace.M)
	launch_button.grow_horizontal = GROW_DIRECTION_BEGIN
	launch_button.pressed.connect(launch)
	add_child(launch_button)
	dossier_button = NeonButton.new("DOSSIER  (I)")
	dossier_button.name = "DossierButton"
	dossier_button.custom_minimum_size.y = BUTTON_HEIGHT
	dossier_button.fit_width()
	dossier_button.set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM, PRESET_MODE_MINSIZE, UiSpace.M)
	dossier_button.grow_horizontal = GROW_DIRECTION_BOTH
	dossier_button.pressed.connect(open_dossier)
	add_child(dossier_button)
	# Keyboard/gamepad: down from the cards goes to the dossier, then Launch.
	for card in cards:
		card.focus_neighbor_bottom = card.get_path_to(dossier_button)
	dossier_button.focus_neighbor_bottom = dossier_button.get_path_to(launch_button)
	launch_button.focus_neighbor_top = launch_button.get_path_to(dossier_button)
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
	launch_button.fit_width()
	launch_button.offset_left = launch_button.offset_right - launch_button.custom_minimum_size.x
	launch_button.queue_redraw()


func _select(card: CharacterCard) -> void:
	selected = card
	for c in cards:
		c.selected = c == card
	if name_input != null and not _name_edited:
		name_input.text = String(card.character.name).get_slice(" ", 0)
	_update_launch_label()


## Moving onto a card with the keys or a pad selects it. A click takes focus too, but `_on_card_pressed` selects
## it then: selecting here already would make the first click launch.
func _on_card_focused(card: CharacterCard) -> void:
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_select(card)


func _on_card_pressed(card: CharacterCard) -> void:
	# First press selects, pressing the selected card again launches.
	if selected == card:
		launch()
	else:
		_select(card)


## The selected colonist's dossier, over the screen.
func open_dossier() -> void:
	if dossier != null:
		return
	dossier = ColonistDossier.new(cards.find(selected))
	dossier.chosen.connect(func(index: int) -> void: _close_dossier(index))
	dossier.closed.connect(func() -> void: _close_dossier(cards.find(selected)))
	add_child(dossier)


func _close_dossier(index: int) -> void:
	_select(cards[index])
	remove_child(dossier)
	dossier.queue_free()
	dossier = null
	cards[index].grab_focus()


func _make_small_button(label_text: String, tip: String, normal: StyleBoxFlat, focus: StyleBoxFlat) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.tooltip_text = tip
	btn.custom_minimum_size = Vector2(58, 38)
	btn.add_theme_font_size_override("font_size", 13)
	btn.add_theme_color_override("font_color", MenuTheme.SUN)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", focus)
	btn.add_theme_stylebox_override("focus", focus)
	btn.add_theme_stylebox_override("pressed", focus)
	return btn


func _on_colony_dice() -> void:
	_colony_suggest_idx = posmod(_colony_suggest_idx + 1, ColonyIdentity.NAMES.size())
	if colony_name_input != null:
		colony_name_input.text = ColonyIdentity.suggest_name(_colony_suggest_idx)


func _on_colony_next_emblem() -> void:
	_colony_emblem = posmod(_colony_emblem + 1, ColonyIdentity.EMBLEMS.size())
	if colony_flag_view != null:
		colony_flag_view.emblem = _colony_emblem
	if colony_emblem_button != null:
		colony_emblem_button.text = ColonyIdentity.emblem_label(_colony_emblem).to_upper()


func _on_colony_next_palette() -> void:
	_colony_palette = posmod(_colony_palette + 1, ColonyIdentity.PALETTES.size())
	if colony_flag_view != null:
		colony_flag_view.palette = _colony_palette
	if colony_palette_button != null:
		colony_palette_button.text = str(ColonyIdentity.palette_at(_colony_palette)["name"]).to_upper()


func launch() -> void:
	GameSession.typing = false
	GameSession.set_character(1, selected.character.id)
	GameSession.set_character_name(1, name_input.text if name_input != null else "")
	var raw_colony := colony_name_input.text if colony_name_input != null else ColonyIdentity.DEFAULT_NAME
	GameSession.set_colony_identity(raw_colony, _colony_emblem, _colony_palette)
	Transition.go(self, OPTIONS)


func _on_back() -> void:
	GameSession.typing = false
	Transition.go(self, MENU)


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	var pad := event as InputEventJoypadButton
	if (key != null and key.pressed and not key.echo and key.keycode == KEY_I) \
			or (pad != null and pad.pressed and pad.button_index == JOY_BUTTON_Y):
		open_dossier()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel"):
		if name_input != null and name_input.has_focus():
			name_input.release_focus()
			get_viewport().set_input_as_handled()
			return
		if colony_name_input != null and colony_name_input.has_focus():
			colony_name_input.release_focus()
			get_viewport().set_input_as_handled()
			return
		_on_back()
		get_viewport().set_input_as_handled()
