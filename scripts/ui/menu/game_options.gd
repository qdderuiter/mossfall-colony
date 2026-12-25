extends Control
## Game options screen shown between character select and launching a new run (#379).
## Displays a description per rule preset, a world seed field, rule sliders, and a Back button.

const GAME := "res://scenes/main.tscn"
const CHARACTER_SELECT := "res://scenes/menu/character_select.tscn"
const PANEL_W := 960.0
const PRESET_COL_W := 460.0
const OPTIONS_COL_W := 390.0
const RADIO_ICON_PX := 16  # the size of the theme's picked radio icon
const CHOSEN_GREEN := Color(0.45, 0.92, 0.45)  # the picked map size, mark and name
const CHECK_HALF_WIDTH := 0.1  # of the check mark's stroke, as a share of the icon

var preset_buttons: Dictionary = {}  # id -> Button
var preset_descriptions: Dictionary = {}  # id -> Label
var selected_preset: String = GameRules.DEFAULT_PRESET
var seed_input: LineEdit
var map_size_buttons := {}  # map size -> its radio button
var resource_slider: HSlider
var resource_value_label: Label
var storm_slider: HSlider
var storm_value_label: Label
var wildlife_toggle: CheckButton
var wildlife_note_label: Label
var back_button: NeonButton
var launch_button: NeonButton

var _active_rules: Dictionary = {}
var _syncing_ui: bool = false
var _card_normal: StyleBoxFlat
var _card_hover: StyleBoxFlat
var _card_selected: StyleBoxFlat


func _ready() -> void:
	theme = MenuTheme.make()
	set_anchors_preset(PRESET_FULL_RECT)
	add_child(SpaceBackground.new(SpaceBackground.Layout.HORIZON))
	_init_card_styles()
	_active_rules = GameRules.normalize(GameSession.rules)
	selected_preset = str(_active_rules.get("id", GameRules.DEFAULT_PRESET))

	_build_header()
	_build_panel()
	_build_bottom_buttons()
	_sync_controls_from_rules()
	_refresh_preset_styles()
	if preset_buttons.has(selected_preset):
		(preset_buttons[selected_preset] as Button).grab_focus.call_deferred()


func _exit_tree() -> void:
	GameSession.typing = false


func _init_card_styles() -> void:
	_card_normal = StyleBoxFlat.new()
	_card_normal.bg_color = Color(0.06, 0.09, 0.14, 0.78)
	_card_normal.border_color = Color(MenuTheme.DIM, 0.35)
	_card_normal.set_border_width_all(1)
	_card_normal.set_corner_radius_all(UiSpace.RADIUS_PANEL)
	_card_normal.content_margin_left = UiSpace.M
	_card_normal.content_margin_right = UiSpace.M
	_card_normal.content_margin_top = UiSpace.S
	_card_normal.content_margin_bottom = UiSpace.S

	_card_hover = _card_normal.duplicate() as StyleBoxFlat
	_card_hover.bg_color = Color(0.09, 0.13, 0.2, 0.9)
	_card_hover.border_color = Color(MenuTheme.TEAL, 0.75)

	_card_selected = _card_normal.duplicate() as StyleBoxFlat
	_card_selected.bg_color = Color(0.11, 0.14, 0.22, 0.95)
	_card_selected.border_color = MenuTheme.SUN
	_card_selected.set_border_width_all(2)


func _build_header() -> void:
	var header := VBoxContainer.new()
	header.position = Vector2(110, 56)
	header.add_theme_constant_override("separation", UiSpace.TIGHT)
	header.add_child(MenuTheme.label("%s  //  STEP 2 OF 2" % GameSession.mode_title(), 14, MenuTheme.TEAL, 6))
	header.add_child(MenuTheme.label("GAME OPTIONS", 48, MenuTheme.TEXT, 6, 0.5))
	header.add_child(MenuTheme.label("Choose a rule preset and world seed before landing.", 16, MenuTheme.DIM, 1))
	add_child(header)


func _build_panel() -> void:
	var panel := GlassPanel.new()
	panel.name = "GameOptionsPanel"
	panel.set_anchors_preset(PRESET_CENTER)
	panel.grow_horizontal = GROW_DIRECTION_BOTH
	panel.grow_vertical = GROW_DIRECTION_BOTH
	panel.custom_minimum_size = Vector2(PANEL_W, 0)
	panel.position = Vector2(0, 14)

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", UiSpace.L)
	cols.add_child(_build_presets_column())
	cols.add_child(_build_options_column())
	panel.add_child(cols)
	add_child(panel)


func _build_presets_column() -> VBoxContainer:
	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(PRESET_COL_W, 0)
	col.add_theme_constant_override("separation", UiSpace.M)
	col.add_child(MenuTheme.label("RULE PRESETS", 14, MenuTheme.SUN, 4, 0.3))

	for id: String in GameRules.preset_ids():
		var data: Dictionary = GameRules.preset(id)
		var btn := Button.new()
		btn.name = "Preset_" + id
		btn.custom_minimum_size = Vector2(PRESET_COL_W, 82)
		btn.focus_mode = FOCUS_ALL
		btn.pressed.connect(select_preset.bind(id))
		btn.mouse_default_cursor_shape = CURSOR_POINTING_HAND

		var inner := VBoxContainer.new()
		inner.set_anchors_preset(PRESET_FULL_RECT)
		inner.mouse_filter = MOUSE_FILTER_IGNORE
		inner.add_theme_constant_override("separation", UiSpace.TIGHT)
		inner.offset_left = UiSpace.M
		inner.offset_right = -UiSpace.M
		inner.offset_top = UiSpace.S
		inner.offset_bottom = -UiSpace.S

		var top_row := HBoxContainer.new()
		top_row.mouse_filter = MOUSE_FILTER_IGNORE
		var title_lbl := MenuTheme.label(str(data["label"]).to_upper(), 18, MenuTheme.TEXT, 3, 0.3)
		title_lbl.size_flags_horizontal = SIZE_EXPAND_FILL
		title_lbl.mouse_filter = MOUSE_FILTER_IGNORE
		top_row.add_child(title_lbl)
		var stats_text := "RES %.1fx  ·  STORMS %.1fx" % [float(data["resource_richness"]), float(data["storm_frequency"])]
		var stats_lbl := MenuTheme.label(stats_text, 12, MenuTheme.TEAL, 2)
		stats_lbl.mouse_filter = MOUSE_FILTER_IGNORE
		stats_lbl.size_flags_vertical = SIZE_SHRINK_CENTER
		top_row.add_child(stats_lbl)
		inner.add_child(top_row)

		var desc_lbl := MenuTheme.label(str(data["description"]), 13, MenuTheme.DIM, 0)
		desc_lbl.name = "PresetDesc_" + id
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_lbl.mouse_filter = MOUSE_FILTER_IGNORE
		inner.add_child(desc_lbl)

		btn.add_child(inner)
		col.add_child(btn)
		preset_buttons[id] = btn
		preset_descriptions[id] = desc_lbl

	return col


func _build_options_column() -> VBoxContainer:
	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(OPTIONS_COL_W, 0)
	col.add_theme_constant_override("separation", UiSpace.M)
	col.add_child(MenuTheme.label("WORLD & CUSTOM RULES", 14, MenuTheme.SUN, 4, 0.3))

	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.06, 0.09, 0.14, 0.92)
	box.border_color = Color(MenuTheme.TEAL, 0.65)
	box.set_border_width_all(1)
	box.set_corner_radius_all(UiSpace.RADIUS_CONTROL)
	box.content_margin_left = UiSpace.M
	box.content_margin_right = UiSpace.M
	box.content_margin_top = UiSpace.S
	box.content_margin_bottom = UiSpace.S
	var box_focus := box.duplicate() as StyleBoxFlat
	box_focus.border_color = MenuTheme.SUN
	box_focus.set_border_width_all(2)

	# Seed field
	var seed_group := VBoxContainer.new()
	seed_group.add_theme_constant_override("separation", UiSpace.TIGHT)
	seed_group.add_child(MenuTheme.label("WORLD SEED", 13, MenuTheme.TEAL, 3))
	seed_input = LineEdit.new()
	seed_input.name = "SeedInput"
	seed_input.placeholder_text = "Random (leave blank)"
	seed_input.text = str(GameSession.world_seed) if GameSession.world_seed != 0 else ""
	seed_input.custom_minimum_size = Vector2(OPTIONS_COL_W, 40)
	seed_input.add_theme_font_size_override("font_size", 16)
	seed_input.add_theme_color_override("font_color", MenuTheme.TEXT)
	seed_input.add_theme_stylebox_override("normal", box)
	seed_input.add_theme_stylebox_override("focus", box_focus)
	seed_input.focus_entered.connect(func() -> void: GameSession.typing = true)
	seed_input.focus_exited.connect(func() -> void: GameSession.typing = false)
	seed_input.text_submitted.connect(func(_t: String) -> void: seed_input.release_focus())
	seed_group.add_child(seed_input)
	col.add_child(seed_group)

	# Map size
	var size_group := VBoxContainer.new()
	size_group.add_theme_constant_override("separation", UiSpace.TIGHT)
	size_group.add_child(MenuTheme.label("MAP SIZE", 13, MenuTheme.TEAL, 3))
	var size_row := HBoxContainer.new()
	size_row.add_theme_constant_override("separation", UiSpace.S)
	var one_of := ButtonGroup.new()  # makes the boxes radio buttons
	var empty_ring := _empty_radio_icon()  # the built-in one is nearly invisible on the dark panel
	var check_mark := _check_icon()
	for sz: int in GameRules.MAP_SIZES:
		var radio := CheckBox.new()
		radio.name = "MapSize" + GameRules.map_size_name(sz)
		radio.text = GameRules.map_size_name(sz)
		radio.button_group = one_of
		radio.add_theme_icon_override("radio_unchecked", empty_ring)
		radio.add_theme_icon_override("radio_checked", check_mark)
		for state: String in ["font_pressed_color", "font_hover_pressed_color"]:
			radio.add_theme_color_override(state, CHOSEN_GREEN)
		radio.add_theme_font_size_override("font_size", 15)
		radio.toggled.connect(_on_map_size_toggled.bind(sz))
		size_row.add_child(radio)
		map_size_buttons[sz] = radio
	size_group.add_child(size_row)
	col.add_child(size_group)

	# Resource richness slider
	var res_group := VBoxContainer.new()
	res_group.add_theme_constant_override("separation", UiSpace.TIGHT)
	var res_header := HBoxContainer.new()
	var res_lbl := MenuTheme.label("RESOURCE RICHNESS", 13, MenuTheme.TEAL, 3)
	res_lbl.size_flags_horizontal = SIZE_EXPAND_FILL
	res_header.add_child(res_lbl)
	resource_value_label = MenuTheme.label("1.0x", 14, MenuTheme.SUN, 2)
	res_header.add_child(resource_value_label)
	res_group.add_child(res_header)
	resource_slider = HSlider.new()
	resource_slider.name = "ResourceSlider"
	resource_slider.min_value = GameRules.RESOURCE_RICHNESS_MIN
	resource_slider.max_value = GameRules.RESOURCE_RICHNESS_MAX
	resource_slider.step = 0.1
	resource_slider.custom_minimum_size = Vector2(OPTIONS_COL_W, 24)
	resource_slider.value_changed.connect(_on_resource_changed)
	res_group.add_child(resource_slider)
	col.add_child(res_group)

	# Storm frequency slider
	var storm_group := VBoxContainer.new()
	storm_group.add_theme_constant_override("separation", UiSpace.TIGHT)
	var storm_header := HBoxContainer.new()
	var storm_lbl := MenuTheme.label("STORM FREQUENCY", 13, MenuTheme.TEAL, 3)
	storm_lbl.size_flags_horizontal = SIZE_EXPAND_FILL
	storm_header.add_child(storm_lbl)
	storm_value_label = MenuTheme.label("1.0x", 14, MenuTheme.SUN, 2)
	storm_header.add_child(storm_value_label)
	storm_group.add_child(storm_header)
	storm_slider = HSlider.new()
	storm_slider.name = "StormSlider"
	storm_slider.min_value = GameRules.STORM_FREQUENCY_MIN
	storm_slider.max_value = GameRules.STORM_FREQUENCY_MAX
	storm_slider.step = 0.1
	storm_slider.custom_minimum_size = Vector2(OPTIONS_COL_W, 24)
	storm_slider.value_changed.connect(_on_storm_changed)
	storm_group.add_child(storm_slider)
	col.add_child(storm_group)

	# Wildlife richness toggle (guarded no-op until #163 unblocks)
	var wildlife_group := VBoxContainer.new()
	wildlife_group.add_theme_constant_override("separation", UiSpace.TIGHT)
	wildlife_toggle = CheckButton.new()
	wildlife_toggle.name = "WildlifeToggle"
	wildlife_toggle.text = "WILDLIFE RICHNESS" if GameRules.WILDLIFE_SUPPORTED else "WILDLIFE RICHNESS (SOON)"
	wildlife_toggle.disabled = not GameRules.WILDLIFE_SUPPORTED
	wildlife_toggle.tooltip_text = "Toggle fauna spawning." if GameRules.WILDLIFE_SUPPORTED else "Guarded no-op until wildlife (#163) unblocks."
	wildlife_toggle.add_theme_font_size_override("font_size", 14)
	wildlife_toggle.toggled.connect(_on_wildlife_toggled)
	wildlife_group.add_child(wildlife_toggle)
	wildlife_note_label = MenuTheme.label(
		"" if GameRules.WILDLIFE_SUPPORTED else "Guarded no-op until #163 unblocks.",
		12, MenuTheme.DIM, 0)
	wildlife_note_label.name = "WildlifeNoteLabel"
	wildlife_note_label.visible = not GameRules.WILDLIFE_SUPPORTED
	wildlife_group.add_child(wildlife_note_label)
	col.add_child(wildlife_group)

	return col


func _build_bottom_buttons() -> void:
	back_button = NeonButton.new("BACK")
	back_button.name = "BackButton"
	back_button.custom_minimum_size = Vector2(200, 54)
	back_button.set_anchors_preset(PRESET_BOTTOM_LEFT)
	back_button.position = Vector2(110, -104)
	back_button.pressed.connect(_on_back)
	add_child(back_button)

	launch_button = NeonButton.new("LAUNCH")
	launch_button.name = "LaunchButton"
	launch_button.custom_minimum_size = Vector2(280, 54)
	launch_button.set_anchors_preset(PRESET_BOTTOM_RIGHT)
	launch_button.grow_horizontal = GROW_DIRECTION_BEGIN
	launch_button.position = Vector2(-390, -104)
	launch_button.pressed.connect(launch)
	add_child(launch_button)


func select_preset(preset_id: String) -> void:
	var data: Dictionary = GameRules.preset(preset_id)
	selected_preset = str(data["id"])
	_active_rules = data
	_sync_controls_from_rules()
	_refresh_preset_styles()


func _refresh_preset_styles() -> void:
	for id: String in preset_buttons.keys():
		var btn: Button = preset_buttons[id]
		var is_sel: bool = id == selected_preset
		btn.add_theme_stylebox_override("normal", _card_selected if is_sel else _card_normal)
		btn.add_theme_stylebox_override("hover", _card_selected if is_sel else _card_hover)
		btn.add_theme_stylebox_override("focus", _card_selected if is_sel else _card_hover)
		btn.add_theme_stylebox_override("pressed", _card_selected)
		if preset_descriptions.has(id):
			var lbl: Label = preset_descriptions[id]
			lbl.add_theme_color_override("font_color", MenuTheme.TEXT if is_sel else MenuTheme.DIM)


func _sync_controls_from_rules() -> void:
	_syncing_ui = true
	var sz: int = GameRules.clamp_map_size(int(_active_rules.get("map_size", GameRules.DEFAULT_MAP_SIZE)))
	(map_size_buttons[sz] as CheckBox).button_pressed = true
	var richness: float = float(_active_rules.get("resource_richness", 1.0))
	resource_slider.value = richness
	resource_value_label.text = "%.1fx" % richness
	var storms: float = float(_active_rules.get("storm_frequency", 1.0))
	storm_slider.value = storms
	storm_value_label.text = "%.1fx" % storms
	wildlife_toggle.button_pressed = bool(_active_rules.get("wildlife", true))
	_syncing_ui = false


## A thin ring, the look of a radio button that is not picked.
static func _empty_radio_icon() -> Texture2D:
	var ring := Gradient.new()
	ring.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	ring.offsets = PackedFloat32Array([0.0, 0.65, 0.95])  # shares of the radius: hole, ring, clear corners
	ring.colors = PackedColorArray([Color.TRANSPARENT, MenuTheme.DIM, Color.TRANSPARENT])
	var icon := GradientTexture2D.new()
	icon.gradient = ring
	icon.width = RADIO_ICON_PX
	icon.height = RADIO_ICON_PX
	icon.fill = GradientTexture2D.FILL_RADIAL
	icon.fill_from = Vector2(0.5, 0.5)
	icon.fill_to = Vector2(1.0, 0.5)
	return icon


## A green check mark, the look of the radio button that is picked.
static func _check_icon() -> Texture2D:
	var image := Image.create_empty(RADIO_ICON_PX, RADIO_ICON_PX, false, Image.FORMAT_RGBA8)
	var tip := Vector2(0.4, 0.8) * RADIO_ICON_PX  # the low point, where the two strokes meet
	var ends: Array[Vector2] = [Vector2(0.1, 0.5) * RADIO_ICON_PX, Vector2(0.92, 0.18) * RADIO_ICON_PX]
	for y in RADIO_ICON_PX:
		for x in RADIO_ICON_PX:
			var at := Vector2(x, y) + Vector2(0.5, 0.5)
			var far := minf(at.distance_to(Geometry2D.get_closest_point_to_segment(at, ends[0], tip)),
				at.distance_to(Geometry2D.get_closest_point_to_segment(at, tip, ends[1])))
			var cover := clampf(RADIO_ICON_PX * CHECK_HALF_WIDTH + 0.5 - far, 0.0, 1.0)  # a soft edge one px wide
			image.set_pixel(x, y, Color(CHOSEN_GREEN, cover))
	return ImageTexture.create_from_image(image)


func _on_map_size_toggled(on: bool, map_size: int) -> void:
	if on and not _syncing_ui:
		_active_rules["map_size"] = map_size


func _on_resource_changed(value: float) -> void:
	resource_value_label.text = "%.1fx" % value
	if _syncing_ui:
		return
	_active_rules["resource_richness"] = GameRules.clamp_resource_richness(value)


func _on_storm_changed(value: float) -> void:
	storm_value_label.text = "%.1fx" % value
	if _syncing_ui:
		return
	_active_rules["storm_frequency"] = GameRules.clamp_storm_frequency(value)


func _on_wildlife_toggled(pressed: bool) -> void:
	if _syncing_ui or not GameRules.WILDLIFE_SUPPORTED:
		return
	_active_rules["wildlife"] = pressed


func apply_to_session() -> void:
	GameSession.set_rules(_active_rules)
	GameSession.set_world_seed(seed_input.text if seed_input != null else "")


func launch() -> void:
	GameSession.typing = false
	apply_to_session()
	GameSession.play_intro = true
	Transition.go(self, GAME)


func _on_back() -> void:
	GameSession.typing = false
	Transition.go(self, CHARACTER_SELECT)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if seed_input != null and seed_input.has_focus():
			seed_input.release_focus()
			get_viewport().set_input_as_handled()
			return
		_on_back()
		get_viewport().set_input_as_handled()
