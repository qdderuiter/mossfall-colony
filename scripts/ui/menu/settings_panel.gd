class_name SettingsPanel
## Full-screen settings (Video, Audio, Controls, Gameplay) used by MainMenu and PauseMenu (#449, #805): the
## categories down the left, then cards of options with a line of explanation under each name.

const TAB_NAMES := ["VIDEO", "AUDIO", "CONTROLS", "GAMEPLAY"]
const SIDEBAR_W := 240.0
const SCREEN_INSET := UiSpace.L  # the backdrop left showing round the screen
const BLOCK_GAP := UiSpace.L  # between cards, inside a card's edge and between two settings
const COLUMN_GAP := UiSpace.M  # between parts side by side, such as a slider and its value
const ROW_H := float(UiSpace.CONTROL_H)
const SWITCH_ROW_H := float(UiSpace.L)  # the name line of a switch, with its explanation under it
const TAB_H := 48.0
const CARD_MIN_W := 240.0  # what an explanation wraps against before the card is laid out
const ROW_FONT := 14
const TAB_FONT := 14
const DESC_FONT := 13
const VALUE_W := 52.0  # the percentage after a slider
const VOLUME_MAX_PCT := 100.0
const VOLUME_STEP_PCT := 5.0
var tab_index := 0
var tab_buttons: Array[Button] = []
var tab_pages: Array[Control] = []
var _preset_option: OptionButton = null
var _controls: ControlsTab = null
var _syncing_graphics := false
var _graphics_sync_callbacks: Array[Callable] = []


static func build_into(box: VBoxContainer, on_back: Callable, on_reset: Callable, start_tab := 0) -> SettingsPanel:
	var ctrl := SettingsPanel.new()
	box.add_theme_constant_override("separation", BLOCK_GAP)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", BLOCK_GAP)
	box.add_child(body)
	ctrl._build_sidebar(body)
	ctrl._build_video(ctrl._add_page(body, "VideoTab"))
	ctrl._build_audio(ctrl._add_page(body, "AudioTab"))
	ctrl._build_controls(ctrl._add_page(body, "ControlsPage"))
	ctrl._build_gameplay(ctrl._add_page(body, "GameplayTab"))

	var footer := HBoxContainer.new()
	var reset_btn := _box_button("RESET DEFAULTS")
	reset_btn.custom_minimum_size.x = SIDEBAR_W
	reset_btn.pressed.connect(func():
		var keep_tab := ctrl.tab_index
		GameSettings.reset_defaults()
		on_reset.call(keep_tab))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var back_btn := _box_button("BACK")
	back_btn.custom_minimum_size.x = SIDEBAR_W
	back_btn.pressed.connect(on_back)
	footer.add_child(reset_btn)
	footer.add_child(spacer)
	footer.add_child(back_btn)
	box.add_child(footer)

	ctrl.select_tab(start_tab)
	return ctrl


## Keeps `panel` filling the window, whatever the window and interface size. `panel` must be in the tree.
## Call the result to give the panel its own size back before it shows something else.
static func fill_screen(panel: Control) -> Callable:
	var viewport := panel.get_viewport()
	var own_size := panel.custom_minimum_size
	var fit := func() -> void:
		panel.custom_minimum_size = panel.get_viewport_rect().size - Vector2.ONE * 2 * SCREEN_INSET
		panel.reset_size.call_deferred()
	fit.call()
	viewport.size_changed.connect(fit)
	var release := func() -> void:
		if not viewport.size_changed.is_connected(fit):
			return
		viewport.size_changed.disconnect(fit)
		panel.custom_minimum_size = own_size
		panel.reset_size.call_deferred()
	panel.tree_exiting.connect(release, CONNECT_ONE_SHOT)
	return release


func select_tab(idx: int) -> void:
	if tab_pages.is_empty():
		return
	tab_index = clampi(idx, 0, tab_pages.size() - 1)
	if _controls != null:
		_controls.cancel()
	for i in tab_pages.size():
		tab_pages[i].visible = (i == tab_index)
	for i in tab_buttons.size():
		var active := (i == tab_index)
		var btn := tab_buttons[i]
		btn.button_pressed = active
		btn.add_theme_color_override("font_color", MenuTheme.SUN if active else MenuTheme.DIM)
		btn.add_theme_color_override("font_focus_color", MenuTheme.SUN)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(MenuTheme.SUN, 0.14) if active else Color(0, 0, 0, 0)
		sb.border_width_left = 2 if active else 0
		sb.border_color = MenuTheme.SUN
		sb.set_corner_radius_all(4)
		sb.content_margin_left = UiSpace.M
		sb.content_margin_right = UiSpace.M
		for state: String in ["normal", "pressed", "hover"]:
			btn.add_theme_stylebox_override(state, sb)


func _build_sidebar(body: Control) -> void:
	var card := _card(body)
	card.get_parent().size_flags_horizontal = Control.SIZE_FILL
	card.get_parent().custom_minimum_size.x = SIDEBAR_W
	card.add_theme_constant_override("separation", UiSpace.S)
	for i in TAB_NAMES.size():
		var tab_btn := Button.new()
		tab_btn.text = TAB_NAMES[i]
		tab_btn.toggle_mode = true
		tab_btn.custom_minimum_size.y = TAB_H
		tab_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		tab_btn.add_theme_font_size_override("font_size", TAB_FONT)
		var tab_i := i
		tab_btn.pressed.connect(func(): select_tab(tab_i))
		tab_btn.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventKey and ev.pressed and not ev.echo:
				var step := 0
				if ev.keycode == KEY_DOWN or ev.keycode == KEY_E:
					step = 1
				elif ev.keycode == KEY_UP or ev.keycode == KEY_Q:
					step = -1
				if step != 0:
					select_tab(posmod(tab_index + step, TAB_NAMES.size()))
					tab_buttons[tab_index].grab_focus()
					tab_btn.accept_event())
		card.add_child(tab_btn)
		tab_buttons.append(tab_btn)


## A category's page: cards side by side.
func _add_page(body: Control, node_name: String) -> HBoxContainer:
	var page := HBoxContainer.new()
	page.name = node_name
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", BLOCK_GAP)
	body.add_child(page)
	tab_pages.append(page)
	return page


## A faint framed card; returns the box its rows go in.
static func _card(parent: Control) -> VBoxContainer:
	var frame := PanelContainer.new()
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = Color(1, 1, 1, 0.03)
	style.border_color = Color(MenuTheme.TEAL, 0.18)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = UiSpace.L
	style.content_margin_right = UiSpace.L
	style.content_margin_top = BLOCK_GAP
	style.content_margin_bottom = BLOCK_GAP
	frame.add_theme_stylebox_override("panel", style)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", BLOCK_GAP)
	frame.add_child(rows)
	parent.add_child(frame)
	return rows


## A card with a heading whose rows scroll when the window is too short for them.
static func _section(page: Control, title: String, scroll_name := "") -> VBoxContainer:
	var card := _card(page)
	# the gutter beside the scrolled rows makes up the rest of the right-hand padding
	var frame_style := (card.get_parent() as PanelContainer).get_theme_stylebox("panel") as StyleBoxFlat
	frame_style.content_margin_right = UiSpace.L - COLUMN_GAP
	var heading := MenuTheme.label(title, ROW_FONT, MenuTheme.TEAL, 3, 0.4)
	card.add_child(heading)
	var scroll := ScrollContainer.new()
	if scroll_name != "":
		scroll.name = scroll_name
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", BLOCK_GAP)
	var gutter := MarginContainer.new()  # keeps the scrollbar off the switches and values
	gutter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gutter.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gutter.add_theme_constant_override("margin_right", COLUMN_GAP)
	gutter.add_child(rows)
	scroll.add_child(gutter)
	card.add_child(scroll)
	return rows


static func _desc_label(text: String, color := MenuTheme.DIM) -> Label:
	var lbl := MenuTheme.label(text, DESC_FONT, color, 1)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.custom_minimum_size.x = CARD_MIN_W
	return lbl


## A name, its explanation, and room under them for a dropdown or slider.
static func _add_field(parent: Control, label_text: String, desc: String) -> VBoxContainer:
	var field := VBoxContainer.new()
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.add_theme_constant_override("separation", UiSpace.S)
	var lbl := MenuTheme.label(label_text, ROW_FONT, MenuTheme.TEXT, 1)
	lbl.clip_text = true
	lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lbl.tooltip_text = label_text
	field.add_child(lbl)
	field.add_child(_desc_label(desc))
	parent.add_child(field)
	return field


## A switch with its explanation under it.
static func _add_switch(parent: Control, cb: CheckButton, desc: String) -> void:
	var item := VBoxContainer.new()
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	item.add_theme_constant_override("separation", UiSpace.TIGHT)
	item.add_child(cb)
	item.add_child(_desc_label(desc))
	cb.tooltip_text = desc
	parent.add_child(item)


func _build_video(page: Control) -> void:
	var graphics := _section(page, "GRAPHICS", "VideoScroll")
	_build_preset_controls(graphics)
	var advanced := VBoxContainer.new()
	advanced.name = "AdvancedOptions"
	advanced.add_theme_constant_override("separation", BLOCK_GAP)
	advanced.visible = GameSettings.graphics_preset == GameSettings.PRESET_CUSTOM
	var push_down := Control.new()  # holds the closed button at the foot of the card
	push_down.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var advanced_btn := _box_button("")
	advanced_btn.name = "AdvancedButton"
	var show_state := func() -> void:
		advanced_btn.text = "HIDE ADVANCED MODE" if advanced.visible else "ADVANCED MODE"
		push_down.visible = not advanced.visible
	show_state.call()
	advanced_btn.pressed.connect(func():
		advanced.visible = not advanced.visible
		show_state.call())
	advanced_btn.tooltip_text = "A few extra tweaks. Changing one switches the preset to Custom."
	graphics.add_child(push_down)
	graphics.add_child(advanced_btn)
	graphics.add_child(advanced)
	_build_graphics_controls(advanced)

	var display := _section(page, "DISPLAY")
	var fs_cb := _toggle("FULLSCREEN", GameSettings.fullscreen, func(on: bool): GameSettings.fullscreen = on)
	_add_switch(display, fs_cb, "Borderless fullscreen instead of a window.")
	var res_items: Array[Dictionary] = []
	for res: Vector2i in GameSettings.RESOLUTIONS:
		res_items.append({"label": "%d x %d" % [res.x, res.y], "value": res})
	var res_opt := _add_option_row(display, "WINDOW SIZE", "ResolutionOption", res_items, GameSettings.resolution,
		func(val: Variant) -> void:
			GameSettings.resolution = val as Vector2i
			GameSettings.apply()
			GameSettings.save(),
		"Turn Fullscreen off to change it.")
	res_opt.disabled = GameSettings.fullscreen
	fs_cb.toggled.connect(func(on: bool): res_opt.disabled = on)
	var vs_cb := _toggle("V-SYNC", GameSettings.vsync, func(on: bool): GameSettings.vsync = on)
	_add_switch(display, vs_cb, "Stops tearing by matching your monitor.")
	var ui_scale_slider := _add_scale_slider(display, "INTERFACE SIZE", "UiScaleSlider",
		GameSettings.UI_SCALE_MIN, GameSettings.UI_SCALE_MAX, GameSettings.UI_SCALE_STEP,
		GameSettings.ui_scale,
		func(v: float) -> void:
			GameSettings.ui_scale = v
			GameSettings.apply()
			GameSettings.save(),
		"Scales the HUD and menus.")
	ui_scale_slider.set_meta("is_ui_scale", true)
	var hint_size_items: Array[Dictionary] = [
		{"label": "Small", "value": GameSettings.HINT_TEXT_SMALL},
		{"label": "Normal", "value": GameSettings.HINT_TEXT_NORMAL},
		{"label": "Large", "value": GameSettings.HINT_TEXT_LARGE},
	]
	_add_option_row(display, "HINT TEXT SIZE", "HintTextSizeOption", hint_size_items, GameSettings.hint_text_size,
		func(val: Variant) -> void:
			GameSettings.hint_text_size = String(val)
			GameSettings.apply()
			GameSettings.save(),
		"The goal hint line in the game.")


func _build_audio(page: Control) -> void:
	var volume := _section(page, "VOLUME")
	_add_volume(volume, "MASTER", GameSettings.master_volume, func(v: float): GameSettings.master_volume = v,
		"All game audio.")
	_add_volume(volume, "MUSIC", GameSettings.music_volume, func(v: float): GameSettings.music_volume = v,
		"The day and night colony soundtrack.")
	_add_volume(volume, "AMBIENCE", GameSettings.ambience_volume, func(v: float): GameSettings.ambience_volume = v,
		"Wind, water and rain.")
	_add_volume(volume, "SFX", GameSettings.sfx_volume, func(v: float): GameSettings.sfx_volume = v,
		"Footsteps, mining, clicks and machines.")
	var alerts := _section(page, "ALERT SOUNDS")
	var chime_cb := _toggle("SOFT CHIME FOR NEW ALERTS", GameSettings.alert_chime, func(on: bool): GameSettings.alert_chime = on)
	_add_switch(alerts, chime_cb, "A gentle chime when a new colony alert appears.")


func _build_controls(page: Control) -> void:
	var card := _card(page)
	_controls = ControlsTab.new(func(c: Control, desc: String) -> void: c.tooltip_text = desc)
	_controls.name = "ControlsTab"
	_controls.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_child(_controls)


func _build_gameplay(page: Control) -> void:
	var colony := _section(page, "GAMEPLAY", "GameplayScroll")
	_add_switch(colony, _toggle("ADJACENT HAND-OFF", GameSettings.adjacent_handoff, func(on: bool): GameSettings.adjacent_handoff = on),
		"Producers push finished output into adjacent buildings.")
	_add_switch(colony, _toggle("CONFIRM BEFORE REMOVING", GameSettings.confirm_remove, func(on: bool): GameSettings.confirm_remove = on),
		"The remove key asks first, so a stray press deletes nothing.")
	_add_switch(colony, _toggle("SEASONS", GameSettings.seasons, func(on: bool): GameSettings.seasons = on),
		"Four seasons of 8 days change light, crops and weather. Off keeps the lush look.")
	_add_switch(colony, _toggle("CHATTER", GameSettings.chatter, func(on: bool): GameSettings.chatter = on),
		"Small speech bubbles above nearby settlers.")
	_add_switch(colony, _toggle("FOOTPRINTS", GameSettings.footprints, func(on: bool): GameSettings.footprints = on),
		"Walkers leave fading footprints and dust, and plants bend aside.")
	_add_switch(colony, _toggle("MINING CAMERA NUDGE", GameSettings.camera_nudge, func(on: bool): GameSettings.camera_nudge = on),
		"The view jumps slightly each time your pickaxe hits.")
	_add_switch(colony, _toggle("PLAY INTRO", GameSettings.play_intro, func(on: bool): GameSettings.play_intro = on),
		"The crash landing when you start a new game. Any key skips it.")

	var screen := _section(page, "ON SCREEN")
	_add_switch(screen, _toggle("SHOW FPS (F3)", GameSettings.show_fps, func(on: bool): GameSettings.show_fps = on),
		"Frame rate and frame time in the corner.")
	_add_switch(screen, _toggle("ALWAYS SHOW NAMES", GameSettings.always_names, func(on: bool): GameSettings.always_names = on),
		"Names above nearby buildings and deposits (shortcut: N).")
	_add_switch(screen, _toggle("FLOATING NUMBERS", GameSettings.floating_numbers, func(on: bool): GameSettings.floating_numbers = on),
		"'+N Item' popups when you collect resources.")
	_add_switch(screen, _toggle("MACHINE LAMPS", GameSettings.machine_lamps, func(on: bool): GameSettings.machine_lamps = on),
		"Status badges above nearby machines.")
	_add_switch(screen, _toggle("DRILL DEPOSIT NAME", GameSettings.drill_deposit_name, func(on: bool): GameSettings.drill_deposit_name = on),
		"The deposit name under the drill ghost and placed drills.")
	_add_switch(screen, _toggle("DRILL DEPOSIT ICON", GameSettings.drill_deposit_icon, func(on: bool): GameSettings.drill_deposit_icon = on),
		"The resource icon next to that name.")
	screen.add_child(MenuTheme.label("SHOW ALERTS FOR", ROW_FONT, MenuTheme.TEAL, 3))
	var alert_grid := GridContainer.new()
	alert_grid.columns = 2
	alert_grid.add_theme_constant_override("h_separation", BLOCK_GAP)
	alert_grid.add_theme_constant_override("v_separation", UiSpace.M)
	for id: String in Alerts.ALERTS:
		var shown_now: bool = id not in GameSettings.muted_alerts
		var cb := _toggle(String(Alerts.ALERTS[id].short).to_upper(), shown_now, func(on: bool):
			if on:
				GameSettings.muted_alerts.erase(id)
			elif id not in GameSettings.muted_alerts:
				GameSettings.muted_alerts.append(id))
		_add_switch(alert_grid, cb, String(Alerts.ALERTS[id].text_one) + ".")
	screen.add_child(alert_grid)


func _add_volume(parent: Control, bus_label: String, current: float, setter: Callable, desc: String) -> void:
	var row := _add_slider_row(parent, bus_label, desc)
	var slider := _slider(bus_label + "Slider", 0.0, VOLUME_MAX_PCT, VOLUME_STEP_PCT, round(current * VOLUME_MAX_PCT))
	var pct := _value_label("%d%%" % int(slider.value))
	slider.value_changed.connect(func(v: float):
		pct.text = "%d%%" % int(v)
		setter.call(v / VOLUME_MAX_PCT)
		GameSettings.apply()
		GameSettings.save())
	row.add_child(slider)
	row.add_child(pct)


static func _slider(node_name: String, min_v: float, max_v: float, step_v: float, current: float) -> HSlider:
	var slider := HSlider.new()
	slider.name = node_name
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step_v
	slider.value = current
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return slider


static func _toggle(text: String, value: bool, setter: Callable) -> CheckButton:
	var cb := CheckButton.new()
	cb.text = text
	cb.button_pressed = value
	cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cb.clip_text = true
	cb.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_style_toggle(cb)
	cb.toggled.connect(func(on: bool):
		setter.call(on)
		GameSettings.apply()
		GameSettings.save())
	return cb


static func _style_toggle(cb: CheckButton) -> void:
	cb.custom_minimum_size.y = SWITCH_ROW_H
	cb.add_theme_font_override("font", MenuTheme.font(1))
	cb.add_theme_font_size_override("font_size", ROW_FONT)
	# the label reads the same on or off; the switch shows the state
	for color_name: String in ["font_color", "font_pressed_color"]:
		cb.add_theme_color_override(color_name, MenuTheme.TEXT)


static func _add_slider_row(parent: Control, label_text: String, desc: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = ROW_H
	row.add_theme_constant_override("separation", COLUMN_GAP)
	_add_field(parent, label_text, desc).add_child(row)
	return row


static func _value_label(text: String) -> Label:
	var lbl := MenuTheme.label(text, ROW_FONT)
	lbl.custom_minimum_size.x = VALUE_W
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return lbl


static func _box_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = ROW_H
	button.add_theme_font_override("font", MenuTheme.font(1))
	button.add_theme_font_size_override("font_size", ROW_FONT)
	_style_box(button)
	return button


## A faint box, so a dropdown or button reads as something to click.
static func _style_box(button: Button) -> void:
	for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(1, 1, 1, 0.1 if state == "hover" else 0.05)
		box.set_corner_radius_all(4)
		box.content_margin_left = UiSpace.M
		box.content_margin_right = UiSpace.M
		if state == "focus":
			box.draw_center = false
			box.border_color = Color(MenuTheme.SUN, 0.7)
			box.set_border_width_all(1)
		button.add_theme_stylebox_override(state, box)


func _build_preset_controls(parent: Control) -> void:
	var preset_items: Array[Dictionary] = [
		{"label": GameSettings.PRESET_AUTO, "value": GameSettings.PRESET_AUTO},
		{"label": "Low", "value": "Low"},
		{"label": "Medium", "value": "Medium"},
		{"label": "High", "value": "High"},
		{"label": "Ultra", "value": "Ultra"},
		{"label": GameSettings.PRESET_CUSTOM, "value": GameSettings.PRESET_CUSTOM},
	]
	_preset_option = _add_option_row(parent, "QUALITY", "GraphicsPresetOption", preset_items, GameSettings.graphics_preset, func(val: Variant):
		var chosen := String(val)
		if chosen == GameSettings.PRESET_AUTO:
			GameSettings.auto_cap = ""  # picking Auto again gives the detected level a fresh try
		if chosen == GameSettings.PRESET_CUSTOM:
			GameSettings.graphics_preset = GameSettings.PRESET_CUSTOM
			GameSettings.save()
			return
		GameSettings.apply_graphics_preset(chosen, true, true)
		_sync_graphics_ui(),
		"Auto fits this PC and keeps headroom, or pick a preset.")
	var summary := _desc_label("", MenuTheme.TEAL)
	summary.name = "PresetSummaryLabel"
	_preset_option.get_parent().add_child(summary)
	_graphics_sync_callbacks.append(func():
		summary.visible = GameSettings.graphics_preset == GameSettings.PRESET_AUTO
		summary.text = "Auto chose %s for %s" % [GameSettings.auto_level(), RenderingServer.get_video_adapter_name()])


func _build_graphics_controls(parent: Control) -> void:
	_add_graphics_slider(parent, "3D RESOLUTION", "RenderScaleSlider",
		GameSettings.RENDER_SCALE_MIN, GameSettings.RENDER_SCALE_MAX, 0.05,
		func() -> float: return GameSettings.render_scale,
		func(v: float) -> String: return "%d%%" % roundi(v * 100.0),
		"render_scale",
		"Sharpness of the 3D world. Lower runs faster.")
	var limit_cb := _toggle("CAP 3D AT 1440P", GameSettings.limit_resolution, func(on: bool):
		GameSettings.limit_resolution = on
		GameSettings.apply())
	_add_switch(parent, limit_cb, "Much faster on screens larger than 2560 x 1440.")

	_add_graphics_slider(parent, "PLANT DENSITY", "ScatterDensitySlider",
		GameSettings.DENSITY_MIN, GameSettings.DENSITY_MAX, 0.1,
		func() -> float: return GameSettings.scatter_density,
		func(v: float) -> String: return "%d%%" % roundi(v * 100.0),
		"scatter_density",
		"Grass, flowers and highland plants.")

	var fps_caps: Array[Dictionary] = [
		{"label": "Unlimited", "value": 0},
		{"label": "30", "value": 30},
		{"label": "60", "value": 60},
		{"label": "120", "value": 120},
		{"label": "144", "value": 144},
		{"label": "165", "value": 165},
		{"label": "240", "value": 240},
	]
	_add_graphics_option(parent, "FRAME RATE LIMIT", "FpsCapOption", fps_caps, "fps_cap",
		func() -> Variant: return GameSettings.fps_cap,
		"The most frames drawn each second.")

	_sync_graphics_ui()


func _sync_graphics_ui() -> void:
	_syncing_graphics = true
	if _preset_option != null:
		_select_option_by_meta(_preset_option, GameSettings.graphics_preset)
	for cb: Callable in _graphics_sync_callbacks:
		if cb.is_valid():
			cb.call()
	_syncing_graphics = false


static func _sync_option_tooltip(opt: OptionButton) -> void:
	if opt.selected >= 0 and opt.selected < opt.item_count:
		opt.tooltip_text = opt.get_item_text(opt.selected)


static func _select_option_by_meta(opt: OptionButton, target: Variant) -> void:
	for i in opt.item_count:
		if opt.get_item_metadata(i) == target:
			opt.select(i)
			_sync_option_tooltip(opt)
			return
	if opt.item_count > 0:
		opt.select(0)
		_sync_option_tooltip(opt)


func _add_option_row(parent: Control, label_text: String, node_name: String, items: Array[Dictionary], current: Variant, on_select: Callable, desc: String) -> OptionButton:
	var field := _add_field(parent, label_text, desc)
	var opt := OptionButton.new()
	opt.name = node_name
	opt.custom_minimum_size.y = ROW_H
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt.fit_to_longest_item = false
	opt.clip_text = true
	opt.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	opt.add_theme_font_size_override("font_size", ROW_FONT)
	_style_box(opt)
	for i in items.size():
		var item: Dictionary = items[i]
		opt.add_item(String(item["label"]), i)
		opt.set_item_metadata(i, item["value"])
	_select_option_by_meta(opt, current)
	opt.item_selected.connect(func(idx: int):
		_sync_option_tooltip(opt)
		if _syncing_graphics:
			return
		on_select.call(opt.get_item_metadata(idx)))
	field.add_child(opt)
	return opt


func _add_graphics_option(parent: Control, label_text: String, node_name: String, items: Array[Dictionary], key: String, getter: Callable, desc: String) -> OptionButton:
	var opt := _add_option_row(parent, label_text, node_name, items, getter.call(), func(val: Variant):
		GameSettings.set_graphics_option(key, val, true, true)
		_sync_graphics_ui(), desc)
	_graphics_sync_callbacks.append(func(): _select_option_by_meta(opt, getter.call()))
	return opt


func _add_scale_slider(parent: Control, label_text: String, node_name: String, min_v: float, max_v: float, step_v: float, current: float, on_change: Callable, desc: String) -> HSlider:
	var row := _add_slider_row(parent, label_text, desc)
	var slider := HSlider.new()
	slider.name = node_name
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step_v
	slider.value = current
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var val_lbl := _value_label("%d%%" % roundi(slider.value * 100.0))
	val_lbl.name = node_name + "Value"
	slider.value_changed.connect(func(v: float) -> void:
		var clamped := GameSettings.clamp_ui_scale(v)
		val_lbl.text = "%d%%" % roundi(clamped * 100.0)
		on_change.call(clamped))
	row.add_child(slider)
	row.add_child(val_lbl)
	return slider


func _add_graphics_slider(parent: Control, label_text: String, node_name: String, min_v: float, max_v: float, step_v: float, getter: Callable, fmt: Callable, key: String, desc: String) -> HSlider:
	var row := _add_slider_row(parent, label_text, desc)
	var slider := HSlider.new()
	slider.name = node_name
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step_v
	slider.value = float(getter.call())
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var val_lbl := _value_label(String(fmt.call(slider.value)))
	slider.value_changed.connect(func(v: float):
		val_lbl.text = String(fmt.call(v))
		if _syncing_graphics:
			return
		GameSettings.set_graphics_option(key, v, true, true)
		_sync_graphics_ui())
	row.add_child(slider)
	row.add_child(val_lbl)
	_graphics_sync_callbacks.append(func():
		var cur: float = float(getter.call())
		slider.value = cur
		val_lbl.text = String(fmt.call(cur)))
	return slider
