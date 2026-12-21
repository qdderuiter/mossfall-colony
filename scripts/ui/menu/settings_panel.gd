class_name SettingsPanel
## Shared tabbed settings content (Video, Audio, Controls, Gameplay) used by MainMenu and PauseMenu (#449).

const TAB_NAMES := ["VIDEO", "AUDIO", "CONTROLS", "GAMEPLAY"]
const ROW_GAP := 8
const PANEL_W := 620.0
const TAB_FONT := 14
const DESC_FONT := 13
const VOLUME_LABEL_W := 100.0
const VOLUME_SLIDER_SIZE := Vector2(240, 26)
const VOLUME_PCT_W := 52.0
const VOLUME_CELL_GAP := 12
const VOLUME_LABEL_FONT := 15
const VOLUME_LABEL_SPACING := 2
const VOLUME_PCT_FONT := 16
const VOLUME_MAX_PCT := 100.0
const VOLUME_STEP_PCT := 5.0
const ACTION_LABELS := {
	"up": "Move up", "down": "Move down", "left": "Move left", "right": "Move right",
	"use": "Use / Mine / Greet", "build": "Build menu", "next": "Next", "prev": "Previous",
	"demolish": "Demolish", "rotate": "Rotate building", "cancel": "Cancel / Pause menu",
	"undo": "Undo build", "load": "Load machine / crate", "fish": "Fish at shore",
	"slow": "Walk slowly", "game_pause": "Pause world", "toggle_help": "Help",
	"toggle_zones": "Zones", "toggle_names": "Always show names", "toggle_log": "Colony log",
	"toggle_stats": "Stats", "quick_save": "Quick save", "quick_load": "Quick load",
	"game_faster": "Speed up", "game_slower": "Slow down",
}

const GLOBAL_ACTIONS := [
	"game_pause", "toggle_help", "toggle_zones", "toggle_names",
	"toggle_log", "toggle_stats", "quick_save", "quick_load",
	"game_faster", "game_slower",
]


## Builds the read-only Controls binding list directly from InputSetup + InputMap (#449).
static func controls_rows() -> Array[Array]:
	var rows: Array[Array] = []
	for action: String in InputSetup.ACTIONS:
		var full := "p1_" + action
		var key_text := _format_action_keys(full)
		if key_text != "":
			rows.append([ACTION_LABELS.get(action, action.capitalize()), key_text])
	for action: String in GLOBAL_ACTIONS:
		if InputMap.has_action(action):
			var key_text := _format_action_keys(action)
			if key_text != "":
				rows.append([ACTION_LABELS.get(action, action.capitalize()), key_text])
	rows.append(["FPS overlay", "F3"])
	return rows


static func _format_action_keys(action: String) -> String:
	if not InputMap.has_action(action):
		return ""
	var seen: Array[String] = []
	for ev: InputEvent in InputMap.action_get_events(action):
		if ev is InputEventKey:
			var label := (ev as InputEventKey).as_text_physical_keycode()
			if label != "" and label not in seen:
				seen.append(label)
	return " / ".join(seen)

var tab_index := 0
var tab_buttons: Array[Button] = []
var tab_pages: Array[Control] = []
var desc_label: Label = null


static func build_into(box: VBoxContainer, on_back: Callable, on_reset: Callable, start_tab := 0) -> SettingsPanel:
	var ctrl := SettingsPanel.new()
	box.add_theme_constant_override("separation", 10)

	# Tab bar
	var tab_bar := HBoxContainer.new()
	tab_bar.add_theme_constant_override("separation", 8)
	for i in TAB_NAMES.size():
		var tab_btn := Button.new()
		tab_btn.text = TAB_NAMES[i]
		tab_btn.toggle_mode = true
		tab_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab_btn.add_theme_font_size_override("font_size", TAB_FONT)
		var tab_i := i
		tab_btn.pressed.connect(func(): ctrl.select_tab(tab_i))
		tab_btn.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventKey and ev.pressed and not ev.echo:
				if ev.keycode == KEY_RIGHT or ev.keycode == KEY_E:
					ctrl.select_tab((ctrl.tab_index + 1) % TAB_NAMES.size())
					ctrl.tab_buttons[ctrl.tab_index].grab_focus()
					tab_btn.accept_event()
				elif ev.keycode == KEY_LEFT or ev.keycode == KEY_Q:
					ctrl.select_tab((ctrl.tab_index - 1 + TAB_NAMES.size()) % TAB_NAMES.size())
					ctrl.tab_buttons[ctrl.tab_index].grab_focus()
					tab_btn.accept_event())
		tab_bar.add_child(tab_btn)
		ctrl.tab_buttons.append(tab_btn)
	box.add_child(tab_bar)

	# Page stack (all pages stay mounted inside parent so find_children works across tabs)
	var stack := VBoxContainer.new()
	stack.custom_minimum_size.y = 228.0
	box.add_child(stack)

	# --- VIDEO tab ---
	var video_page := VBoxContainer.new()
	video_page.name = "VideoTab"
	video_page.add_theme_constant_override("separation", ROW_GAP)
	var fs_cb := _toggle("FULLSCREEN", GameSettings.fullscreen, func(on: bool): GameSettings.fullscreen = on)
	ctrl.bind_desc(fs_cb, "Switches between borderless fullscreen and windowed display.")
	var vs_cb := _toggle("V-SYNC", GameSettings.vsync, func(on: bool): GameSettings.vsync = on)
	ctrl.bind_desc(vs_cb, "Synchronises frames with monitor refresh rate to prevent tearing.")
	var fps_cb := _toggle("SHOW FPS (F3)", GameSettings.show_fps, func(on: bool): GameSettings.show_fps = on)
	ctrl.bind_desc(fps_cb, "Displays FPS and frame-time overlay in the corner (shortcut: F3).")
	var nm_cb := _toggle("ALWAYS SHOW NAMES", GameSettings.always_names, func(on: bool): GameSettings.always_names = on)
	ctrl.bind_desc(nm_cb, "Keeps short names visible above nearby buildings and deposits (shortcut: N).")
	var fn_cb := _toggle("FLOATING NUMBERS", GameSettings.floating_numbers, func(on: bool): GameSettings.floating_numbers = on)
	ctrl.bind_desc(fn_cb, "Shows '+N Item' popups when harvesting or collecting resources.")
	var ml_cb := _toggle("MACHINE LAMPS", GameSettings.machine_lamps, func(on: bool): GameSettings.machine_lamps = on)
	ctrl.bind_desc(ml_cb, "Shows compact status indicator badges above nearby machines.")
	for c: Control in [fs_cb, vs_cb, fps_cb, nm_cb, fn_cb, ml_cb]:
		video_page.add_child(c)
	stack.add_child(video_page)
	ctrl.tab_pages.append(video_page)

	# --- AUDIO tab ---
	var audio_page := VBoxContainer.new()
	audio_page.name = "AudioTab"
	audio_page.add_theme_constant_override("separation", ROW_GAP)
	var vol_list := VBoxContainer.new()
	vol_list.add_theme_constant_override("separation", ROW_GAP)
	var master_slider := _add_volume_cell(vol_list, "MASTER", GameSettings.master_volume, func(v: float): GameSettings.master_volume = v)
	ctrl.bind_desc(master_slider, "Overall volume level for all game audio.")
	var music_slider := _add_volume_cell(vol_list, "MUSIC", GameSettings.music_volume, func(v: float): GameSettings.music_volume = v)
	ctrl.bind_desc(music_slider, "Volume of the adaptive day/night colony soundtrack.")
	var amb_slider := _add_volume_cell(vol_list, "AMBIENCE", GameSettings.ambience_volume, func(v: float): GameSettings.ambience_volume = v)
	ctrl.bind_desc(amb_slider, "Volume of wind, water, rain, birds and night insects.")
	var sfx_slider := _add_volume_cell(vol_list, "SFX", GameSettings.sfx_volume, func(v: float): GameSettings.sfx_volume = v)
	ctrl.bind_desc(sfx_slider, "Volume of footsteps, mining, UI clicks and machine sounds.")
	audio_page.add_child(vol_list)
	var chime_cb := _toggle("SOFT CHIME FOR NEW ALERTS", GameSettings.alert_chime, func(on: bool): GameSettings.alert_chime = on)
	ctrl.bind_desc(chime_cb, "Plays a gentle chime whenever a new colony alert appears.")
	audio_page.add_child(chime_cb)
	stack.add_child(audio_page)
	ctrl.tab_pages.append(audio_page)

	# --- CONTROLS tab ---
	var controls_page := VBoxContainer.new()
	controls_page.name = "ControlsTab"
	controls_page.add_theme_constant_override("separation", 4)
	var ctrl_grid := GridContainer.new()
	ctrl_grid.columns = 2
	ctrl_grid.add_theme_constant_override("h_separation", 28)
	ctrl_grid.add_theme_constant_override("v_separation", 4)
	for pair: Array in controls_rows():
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var action_lbl := MenuTheme.label(String(pair[0]), 13, MenuTheme.DIM, 1)
		action_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var key_lbl := MenuTheme.label(String(pair[1]), 13, MenuTheme.TEXT, 1)
		row.add_child(action_lbl)
		row.add_child(key_lbl)
		ctrl_grid.add_child(row)
	controls_page.add_child(ctrl_grid)
	stack.add_child(controls_page)
	ctrl.tab_pages.append(controls_page)

	# --- GAMEPLAY tab ---
	var gameplay_page := VBoxContainer.new()
	gameplay_page.name = "GameplayTab"
	gameplay_page.add_theme_constant_override("separation", ROW_GAP)
	var handoff_cb := _toggle("ADJACENT HAND-OFF", GameSettings.adjacent_handoff, func(on: bool): GameSettings.adjacent_handoff = on)
	ctrl.bind_desc(handoff_cb, "Producers automatically push finished output into adjacent buildings.")
	gameplay_page.add_child(handoff_cb)
	var chatter_cb := _toggle("CHATTER", GameSettings.chatter, func(on: bool): GameSettings.chatter = on)
	ctrl.bind_desc(chatter_cb, "Shows small floating speech bubbles above nearby settlers.")
	gameplay_page.add_child(chatter_cb)
	gameplay_page.add_child(MenuTheme.label("SHOW ALERTS FOR", 14, MenuTheme.DIM, 3))
	var alert_grid := GridContainer.new()
	alert_grid.columns = 3
	alert_grid.add_theme_constant_override("h_separation", 24)
	for id: String in Alerts.ALERTS:
		var shown_now: bool = id not in GameSettings.muted_alerts
		var cb := _toggle(String(Alerts.ALERTS[id].short).to_upper(), shown_now, func(on: bool):
			if on:
				GameSettings.muted_alerts.erase(id)
			elif id not in GameSettings.muted_alerts:
				GameSettings.muted_alerts.append(id))
		cb.add_theme_font_size_override("font_size", 13)
		ctrl.bind_desc(cb, "Toggle whether '%s' alerts appear on the HUD strip." % String(Alerts.ALERTS[id].short))
		alert_grid.add_child(cb)
	gameplay_page.add_child(alert_grid)
	stack.add_child(gameplay_page)
	ctrl.tab_pages.append(gameplay_page)

	# Description helper box
	var desc_frame := PanelContainer.new()
	var desc_sb := StyleBoxFlat.new()
	desc_sb.bg_color = Color(MenuTheme.DEEP, 0.55)
	desc_sb.border_color = Color(MenuTheme.TEAL, 0.25)
	desc_sb.set_border_width_all(1)
	desc_sb.set_corner_radius_all(4)
	desc_sb.content_margin_left = 10
	desc_sb.content_margin_right = 10
	desc_sb.content_margin_top = 6
	desc_sb.content_margin_bottom = 6
	desc_frame.add_theme_stylebox_override("panel", desc_sb)
	ctrl.desc_label = MenuTheme.label("Hover or focus a setting to see what it does.", DESC_FONT, MenuTheme.DIM, 1)
	ctrl.desc_label.name = "SettingsDescLabel"
	desc_frame.add_child(ctrl.desc_label)
	box.add_child(desc_frame)

	# Footer row
	var footer := HBoxContainer.new()
	var reset_btn := Button.new()
	reset_btn.text = "RESET DEFAULTS"
	reset_btn.add_theme_font_size_override("font_size", 14)
	reset_btn.pressed.connect(func():
		var keep_tab := ctrl.tab_index
		GameSettings.reset_defaults()
		on_reset.call(keep_tab))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var back_btn := Button.new()
	back_btn.text = "BACK"
	back_btn.add_theme_font_size_override("font_size", 16)
	back_btn.pressed.connect(on_back)
	footer.add_child(reset_btn)
	footer.add_child(spacer)
	footer.add_child(back_btn)
	box.add_child(footer)

	ctrl.select_tab(start_tab)
	return ctrl


func select_tab(idx: int) -> void:
	if tab_pages.is_empty():
		return
	tab_index = clampi(idx, 0, tab_pages.size() - 1)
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
		sb.border_width_bottom = 2 if active else 0
		sb.border_color = MenuTheme.SUN
		sb.set_corner_radius_all(4)
		sb.content_margin_left = 10
		sb.content_margin_right = 10
		sb.content_margin_top = 6
		sb.content_margin_bottom = 6
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("pressed", sb)
		btn.add_theme_stylebox_override("hover", sb)


func bind_desc(ctrl: Control, desc: String) -> void:
	ctrl.mouse_entered.connect(func(): desc_label.text = desc)
	ctrl.focus_entered.connect(func(): desc_label.text = desc)


static func _add_volume_cell(parent: Control, bus_label: String, current: float, setter: Callable) -> HSlider:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", VOLUME_CELL_GAP)
	var lbl := MenuTheme.label(bus_label, VOLUME_LABEL_FONT, MenuTheme.DIM, VOLUME_LABEL_SPACING)
	lbl.custom_minimum_size.x = VOLUME_LABEL_W
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var slider := HSlider.new()
	slider.name = bus_label + "Slider"
	slider.min_value = 0.0
	slider.max_value = VOLUME_MAX_PCT
	slider.step = VOLUME_STEP_PCT
	slider.value = round(current * VOLUME_MAX_PCT)
	slider.custom_minimum_size = VOLUME_SLIDER_SIZE
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var pct := MenuTheme.label("%d%%" % int(slider.value), VOLUME_PCT_FONT)
	pct.custom_minimum_size.x = VOLUME_PCT_W
	pct.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value_changed.connect(func(v: float):
		pct.text = "%d%%" % int(v)
		setter.call(v / VOLUME_MAX_PCT)
		GameSettings.apply()
		GameSettings.save())
	row.add_child(lbl)
	row.add_child(slider)
	row.add_child(pct)
	parent.add_child(row)
	return slider


static func _toggle(text: String, value: bool, setter: Callable) -> CheckButton:
	var cb := CheckButton.new()
	cb.text = text
	cb.button_pressed = value
	cb.add_theme_font_size_override("font_size", 18)
	cb.toggled.connect(func(on: bool):
		setter.call(on)
		GameSettings.apply()
		GameSettings.save())
	return cb
