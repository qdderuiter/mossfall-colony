extends Control
## Pick a preset colonist, then launch into the game.

const GAME := "res://scenes/main.tscn"
const MENU := "res://scenes/menu/main_menu.tscn"

var cards: Array[CharacterCard] = []
var selected: CharacterCard
var launch_button: NeonButton
var _row: HBoxContainer


func _ready() -> void:
	theme = MenuTheme.make()
	set_anchors_preset(PRESET_FULL_RECT)
	add_child(SpaceBackground.new(SpaceBackground.Layout.HORIZON))

	var header := VBoxContainer.new()
	header.position = Vector2(110, 70)
	header.add_theme_constant_override("separation", 2)
	header.add_child(MenuTheme.label("SINGLE PLAYER  //  STEP 1 OF 1", 14, MenuTheme.CYAN, 6))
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

	var back := NeonButton.new("BACK")
	back.custom_minimum_size = Vector2(200, 54)
	back.set_anchors_preset(PRESET_BOTTOM_LEFT)
	back.position = Vector2(110, -130)
	back.pressed.connect(_on_back)
	add_child(back)
	launch_button = NeonButton.new("LAUNCH")
	launch_button.custom_minimum_size = Vector2(260, 54)
	launch_button.set_anchors_preset(PRESET_BOTTOM_RIGHT)
	launch_button.grow_horizontal = GROW_DIRECTION_BEGIN
	launch_button.position = Vector2(-370, -130)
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


func _intro() -> void:
	var tw := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	for i in cards.size():
		cards[i].modulate.a = 0.0
		tw.tween_property(cards[i], "modulate:a", 1.0, 0.4).set_delay(0.1 + i * 0.08)


func _select(card: CharacterCard) -> void:
	selected = card
	for c in cards:
		c.selected = c == card
	launch_button.text = "LAUNCH AS %s" % String(card.character.name).get_slice(" ", 0).to_upper()


func _on_card_pressed(card: CharacterCard) -> void:
	# First press selects, pressing the selected card again launches.
	if selected == card:
		launch()
	else:
		_select(card)


func launch() -> void:
	GameSession.set_character(1, selected.character.id)
	Transition.go(self, GAME)


func _on_back() -> void:
	Transition.go(self, MENU)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_on_back()
		get_viewport().set_input_as_handled()
