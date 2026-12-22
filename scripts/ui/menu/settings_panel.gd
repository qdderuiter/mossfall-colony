class_name SettingsPanel
## Shared tabbed settings content (Video, Audio, Controls, Gameplay) used by MainMenu and PauseMenu (#449).

const TAB_NAMES := ["VIDEO", "AUDIO", "CONTROLS", "GAMEPLAY"]
const ROW_GAP := 8
const PANEL_W := 620.0
const PANEL_MARGIN_X := 30.0
const CONTENT_W := PANEL_W - PANEL_MARGIN_X * 2.0
const OPTION_LABEL_W := 180.0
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
var _preset_option: OptionButton = null
var _syncing_graphics := false
var _graphics_sync_callbacks: Array[Callable] = []


static func build_into(box: VBoxContainer, on_back: Callable, on_reset: Callable, start_tab := 0) -> SettingsPanel:
	var ctrl := SettingsPanel.new()
	box.custom_minimum_size.x = CONTENT_W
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
	stack.custom_minimum_size = Vector2(CONTENT_W, 228.0)
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(stack)

	# --- VIDEO tab ---
	var video_page := VBoxContainer.new()
	video_page.name = "VideoTab"
	video_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	video_page.add_theme_constant_override("separation", 6)
	var video_scroll := ScrollContainer.new()
	video_scroll.name = "VideoScroll"
	video_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	video_scroll.clip_contents = true
	video_scroll.custom_minimum_size = Vector2(CONTENT_W, 260.0)
	video_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	video_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var video_margin := MarginContainer.new()
	video_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	video_margin.add_theme_constant_override("margin_right", 10)
	var video_content := VBoxContainer.new()
	video_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	video_content.add_theme_constant_override("separation", ROW_GAP)
	video_margin.add_child(video_content)
	video_scroll.add_child(video_margin)
	video_page.add_child(video_scroll)

	var fs_cb := _toggle("FULLSCREEN", GameSettings.fullscreen, func(on: bool): GameSettings.fullscreen = on)
	ctrl.bind_desc(fs_cb, "Switches between borderless fullscreen and windowed display.")
	var vs_cb := _toggle("V-SYNC", GameSettings.vsync, func(on: bool): GameSettings.vsync = on)
	ctrl.bind_desc(vs_cb, "Synchronises frames with monitor refresh rate to prevent tearing.")
	for c: Control in [fs_cb, vs_cb]:
		video_content.add_child(c)

	var res_items: Array[Dictionary] = []
	for res: Vector2i in GameSettings.RESOLUTIONS:
		res_items.append({"label": "%d x %d" % [res.x, res.y], "value": res})
	ctrl._add_option_row(video_content, "RESOLUTION", "ResolutionOption", res_items, GameSettings.resolution,
		func(val: Variant) -> void:
			GameSettings.resolution = val as Vector2i
			GameSettings.graphics_preset = GameSettings.PRESET_CUSTOM
			GameSettings.apply()
			GameSettings.save()
			ctrl._sync_graphics_ui(),
		"Sets the windowed display resolution (applied when Fullscreen is off).")

	var ui_scale_slider := ctrl._add_scale_slider(video_content, "UI SCALE", "UiScaleSlider",
		GameSettings.UI_SCALE_MIN, GameSettings.UI_SCALE_MAX, GameSettings.UI_SCALE_STEP,
		GameSettings.ui_scale,
		func(v: float) -> void:
			GameSettings.ui_scale = v
			GameSettings.apply()
			GameSettings.save(),
		"Scales the HUD, menus and build dock from 80% to 150% in 10% steps.")
	ui_scale_slider.set_meta("is_ui_scale", true)

	var hint_size_items: Array[Dictionary] = [
		{"label": "Small", "value": GameSettings.HINT_TEXT_SMALL},
		{"label": "Normal", "value": GameSettings.HINT_TEXT_NORMAL},
		{"label": "Large", "value": GameSettings.HINT_TEXT_LARGE},
	]
	ctrl._add_option_row(video_content, "HINT TEXT SIZE", "HintTextSizeOption", hint_size_items, GameSettings.hint_text_size,
		func(val: Variant) -> void:
			GameSettings.hint_text_size = String(val)
			GameSettings.apply()
			GameSettings.save(),
		"Sets the HUD goal hint line text size: Small, Normal or Large.")

	video_content.add_child(MenuTheme.label("GRAPHICS PRESET & QUALITY", 14, MenuTheme.DIM, 3))
	ctrl._build_graphics_controls(video_content)
	stack.add_child(video_page)
	ctrl.tab_pages.append(video_page)

	# --- AUDIO tab ---
	var audio_page := VBoxContainer.new()
	audio_page.name = "AudioTab"
	audio_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
	controls_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controls_page.add_theme_constant_override("separation", 4)
	var ctrl_grid := GridContainer.new()
	ctrl_grid.columns = 2
	ctrl_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ctrl_grid.add_theme_constant_override("h_separation", 28)
	ctrl_grid.add_theme_constant_override("v_separation", 4)
	for pair: Array in controls_rows():
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var action_lbl := MenuTheme.label(String(pair[0]), 13, MenuTheme.DIM, 1)
		action_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		action_lbl.clip_text = true
		action_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		action_lbl.tooltip_text = String(pair[0])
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
	gameplay_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gameplay_page.add_theme_constant_override("separation", 6)
	var gameplay_scroll := ScrollContainer.new()
	gameplay_scroll.name = "GameplayScroll"
	gameplay_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	gameplay_scroll.clip_contents = true
	gameplay_scroll.custom_minimum_size = Vector2(CONTENT_W, 260.0)
	gameplay_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gameplay_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var gameplay_margin := MarginContainer.new()
	gameplay_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gameplay_margin.add_theme_constant_override("margin_right", 10)
	var gameplay_content := VBoxContainer.new()
	gameplay_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gameplay_content.add_theme_constant_override("separation", ROW_GAP)
	gameplay_margin.add_child(gameplay_content)
	gameplay_scroll.add_child(gameplay_margin)
	gameplay_page.add_child(gameplay_scroll)
	var handoff_cb := _toggle("ADJACENT HAND-OFF", GameSettings.adjacent_handoff, func(on: bool): GameSettings.adjacent_handoff = on)
	ctrl.bind_desc(handoff_cb, "Producers automatically push finished output into adjacent buildings.")
	gameplay_content.add_child(handoff_cb)
	var seasons_cb := _toggle("SEASONS", GameSettings.seasons, func(on: bool): GameSettings.seasons = on)
	ctrl.bind_desc(seasons_cb, "Four seasons of 8 days change the colours, sunlight, crop growth and weather mix. Off keeps the lush look.")
	gameplay_content.add_child(seasons_cb)
	var chatter_cb := _toggle("CHATTER", GameSettings.chatter, func(on: bool): GameSettings.chatter = on)
	ctrl.bind_desc(chatter_cb, "Shows small floating speech bubbles above nearby settlers.")
	gameplay_content.add_child(chatter_cb)
	var fps_cb := _toggle("SHOW FPS (F3)", GameSettings.show_fps, func(on: bool): GameSettings.show_fps = on)
	ctrl.bind_desc(fps_cb, "Displays FPS and frame-time overlay in the corner (shortcut: F3).")
	var nm_cb := _toggle("ALWAYS SHOW NAMES", GameSettings.always_names, func(on: bool): GameSettings.always_names = on)
	ctrl.bind_desc(nm_cb, "Keeps short names visible above nearby buildings and deposits (shortcut: N).")
	var fn_cb := _toggle("FLOATING NUMBERS", GameSettings.floating_numbers, func(on: bool): GameSettings.floating_numbers = on)
	ctrl.bind_desc(fn_cb, "Shows '+N Item' popups when harvesting or collecting resources.")
	var ml_cb := _toggle("MACHINE LAMPS", GameSettings.machine_lamps, func(on: bool): GameSettings.machine_lamps = on)
	ctrl.bind_desc(ml_cb, "Shows compact status indicator badges above nearby machines.")
	var dn_cb := _toggle("DRILL DEPOSIT NAME", GameSettings.drill_deposit_name, func(on: bool): GameSettings.drill_deposit_name = on)
	ctrl.bind_desc(dn_cb, "Shows the deposit name under the drill ghost and above placed drills.")
	var di_cb := _toggle("DRILL DEPOSIT ICON", GameSettings.drill_deposit_icon, func(on: bool): GameSettings.drill_deposit_icon = on)
	ctrl.bind_desc(di_cb, "Shows the resource icon next to the drill deposit name.")
	for c: Control in [fps_cb, nm_cb, fn_cb, ml_cb, dn_cb, di_cb]:
		gameplay_content.add_child(c)
	gameplay_content.add_child(MenuTheme.label("SHOW ALERTS FOR", 14, MenuTheme.DIM, 3))
	var alert_grid := GridContainer.new()
	alert_grid.columns = 3
	alert_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	alert_grid.add_theme_constant_override("h_separation", 12)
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
	gameplay_content.add_child(alert_grid)
	stack.add_child(gameplay_page)
	ctrl.tab_pages.append(gameplay_page)

	# Description helper box
	var desc_frame := PanelContainer.new()
	desc_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	desc_frame.clip_contents = true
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
	ctrl.desc_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ctrl.desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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
	cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cb.clip_text = true
	cb.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	cb.tooltip_text = text
	cb.add_theme_font_size_override("font_size", 18)
	cb.toggled.connect(func(on: bool):
		setter.call(on)
		GameSettings.apply()
		GameSettings.save())
	return cb


func _build_graphics_controls(parent: Control) -> void:
	# Preset selector
	var preset_items: Array[Dictionary] = [
		{"label": "Low", "value": "Low"},
		{"label": "Medium", "value": "Medium"},
		{"label": "High", "value": "High"},
		{"label": "Ultra", "value": "Ultra"},
		{"label": GameSettings.PRESET_CUSTOM, "value": GameSettings.PRESET_CUSTOM},
	]
	_preset_option = _add_option_row(parent, "QUALITY PRESET", "GraphicsPresetOption", preset_items, GameSettings.graphics_preset, func(val: Variant):
		var chosen := String(val)
		if chosen == GameSettings.PRESET_CUSTOM:
			GameSettings.graphics_preset = GameSettings.PRESET_CUSTOM
			GameSettings.save()
			return
		GameSettings.apply_graphics_preset(chosen, true, true)
		_sync_graphics_ui(),
		"Selects a graphics preset (Low, Medium, High, Ultra). Changing any option switches to Custom.")

	var shadow_sizes: Array[Dictionary] = [
		{"label": "1024", "value": 1024},
		{"label": "2048", "value": 2048},
		{"label": "4096", "value": 4096},
		{"label": "8192", "value": 8192},
	]
	_add_graphics_option(parent, "SHADOW ATLAS", "ShadowAtlasOption", shadow_sizes, "shadow_atlas_size",
		func() -> Variant: return GameSettings.shadow_atlas_size,
		"Directional shadow map resolution. Higher values sharpen shadows at extra GPU memory cost.")

	var shadow_filters: Array[Dictionary] = [
		{"label": "Soft Very Low", "value": RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW},
		{"label": "Soft Low", "value": RenderingServer.SHADOW_QUALITY_SOFT_LOW},
		{"label": "Soft Medium", "value": RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM},
		{"label": "Soft High", "value": RenderingServer.SHADOW_QUALITY_SOFT_HIGH},
	]
	_add_graphics_option(parent, "SHADOW FILTER", "ShadowFilterOption", shadow_filters, "shadow_filter_quality",
		func() -> Variant: return GameSettings.shadow_filter_quality,
		"Controls directional shadow edge softness from crisp (Very Low) to velvety (High).")

	var shadow_modes: Array[Dictionary] = [
		{"label": "Orthogonal", "value": DirectionalLight3D.SHADOW_ORTHOGONAL},
		{"label": "PSSM 2 Splits", "value": DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS},
		{"label": "PSSM 4 Splits", "value": DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS},
	]
	_add_graphics_option(parent, "SHADOW SPLITS", "ShadowModeOption", shadow_modes, "shadow_mode",
		func() -> Variant: return GameSettings.shadow_mode,
		"Directional shadow cascade count. More splits reduce shimmer on close-up machines.")

	var msaa_modes: Array[Dictionary] = [
		{"label": "Off", "value": Viewport.MSAA_DISABLED},
		{"label": "2x", "value": Viewport.MSAA_2X},
		{"label": "4x", "value": Viewport.MSAA_4X},
		{"label": "8x", "value": Viewport.MSAA_8X},
	]
	_add_graphics_option(parent, "MSAA 3D", "Msaa3DOption", msaa_modes, "msaa_3d",
		func() -> Variant: return GameSettings.msaa_3d,
		"Hardware multisample anti-aliasing for cleaner cables, foliage and silhouettes.")

	var ssaa_modes: Array[Dictionary] = [
		{"label": "Off", "value": Viewport.SCREEN_SPACE_AA_DISABLED},
		{"label": "FXAA", "value": Viewport.SCREEN_SPACE_AA_FXAA},
		{"label": "SMAA", "value": Viewport.SCREEN_SPACE_AA_SMAA},
	]
	_add_graphics_option(parent, "SCREEN-SPACE AA", "ScreenSpaceAAOption", ssaa_modes, "screen_space_aa",
		func() -> Variant: return GameSettings.screen_space_aa,
		"Post-process anti-aliasing that smooths specular and alpha-tested edges.")

	_add_graphics_toggle(parent, "TAA (OPT-IN)", "TaaToggle", "use_taa",
		func() -> bool: return GameSettings.use_taa,
		"Temporal anti-aliasing. Kept off by default so edges stay crisp; opt-in under Custom.")

	_add_graphics_slider(parent, "RENDER SCALE", "RenderScaleSlider",
		GameSettings.RENDER_SCALE_MIN, GameSettings.RENDER_SCALE_MAX, 0.05,
		func() -> float: return GameSettings.render_scale,
		func(v: float) -> String: return "%d%%" % roundi(v * 100.0),
		"render_scale",
		"3D viewport resolution scale (0.50–1.00). Lower values boost FPS on modest GPUs.")

	var scaling_modes: Array[Dictionary] = [
		{"label": "Bilinear", "value": Viewport.SCALING_3D_MODE_BILINEAR},
		{"label": "FSR 2.2", "value": Viewport.SCALING_3D_MODE_FSR2},
	]
	_add_graphics_option(parent, "UPSCALING MODE", "ScalingModeOption", scaling_modes, "scaling_3d_mode",
		func() -> Variant: return GameSettings.scaling_3d_mode,
		"Filter used when Render Scale is below 100%: fast Bilinear or temporal FSR 2.2.")

	var aniso_modes: Array[Dictionary] = [
		{"label": "Off", "value": Viewport.ANISOTROPY_DISABLED},
		{"label": "2x", "value": Viewport.ANISOTROPY_2X},
		{"label": "4x", "value": Viewport.ANISOTROPY_4X},
		{"label": "8x", "value": Viewport.ANISOTROPY_8X},
		{"label": "16x", "value": Viewport.ANISOTROPY_16X},
	]
	_add_graphics_option(parent, "ANISOTROPIC FILTER", "AnisoOption", aniso_modes, "anisotropic_filtering",
		func() -> Variant: return GameSettings.anisotropic_filtering,
		"Sharpens terrain and meadow textures viewed at shallow angles.")

	_add_graphics_toggle(parent, "SSAO", "SsaoToggle", "ssao_enabled",
		func() -> bool: return GameSettings.ssao_enabled,
		"Screen-space ambient occlusion adds soft contact shadows under machines, silos and rocks.")

	var ssao_qualities: Array[Dictionary] = [
		{"label": "Medium", "value": RenderingServer.ENV_SSAO_QUALITY_MEDIUM},
		{"label": "High", "value": RenderingServer.ENV_SSAO_QUALITY_HIGH},
	]
	_add_graphics_option(parent, "SSAO QUALITY", "SsaoQualityOption", ssao_qualities, "ssao_quality",
		func() -> Variant: return GameSettings.ssao_quality,
		"Quality of SSAO contact grounding (Medium on High preset, High on Ultra).")

	_add_graphics_toggle(parent, "SSIL", "SsilToggle", "ssil_enabled",
		func() -> bool: return GameSettings.ssil_enabled,
		"Screen-space indirect lighting adds soft colour bounce from glowing smelters and foliage.")

	_add_graphics_toggle(parent, "SDFGI (HIGH GPU COST)", "SdfgiToggle", "sdfgi_enabled",
		func() -> bool: return GameSettings.sdfgi_enabled,
		"Real-time signed-distance-field global illumination (closest native RT-like GI; high GPU cost).")

	_add_graphics_toggle(parent, "SSR REFLECTIONS", "SsrToggle", "ssr_enabled",
		func() -> bool: return GameSettings.ssr_enabled,
		"Screen-space reflections on water and brushed-metal surfaces.")

	var fog_modes: Array[Dictionary] = [
		{"label": "Off", "value": GameSettings.VOLUMETRIC_FOG_OFF},
		{"label": "Weather Only", "value": GameSettings.VOLUMETRIC_FOG_WEATHER},
		{"label": "On", "value": GameSettings.VOLUMETRIC_FOG_ON},
	]
	_add_graphics_option(parent, "VOLUMETRIC FOG", "VolumetricFogOption", fog_modes, "volumetric_fog_mode",
		func() -> Variant: return GameSettings.volumetric_fog_mode,
		"Atmospheric depth fog during rain/dusk/storms (Weather Only) or always on.")

	_add_graphics_slider(parent, "SCATTER DENSITY", "ScatterDensitySlider",
		GameSettings.DENSITY_MIN, GameSettings.DENSITY_MAX, 0.1,
		func() -> float: return GameSettings.scatter_density,
		func(v: float) -> String: return "%d%%" % roundi(v * 100.0),
		"scatter_density",
		"Density of meadow grass, flowers and highland flora (rebuilds live).")

	_add_graphics_slider(parent, "PARTICLE DENSITY", "ParticleDensitySlider",
		GameSettings.DENSITY_MIN, GameSettings.DENSITY_MAX, 0.1,
		func() -> float: return GameSettings.particle_density,
		func(v: float) -> String: return "%d%%" % roundi(v * 100.0),
		"particle_density",
		"Density of rain streaks, impact dust and particle effects.")

	var fps_caps: Array[Dictionary] = [
		{"label": "Unlimited", "value": 0},
		{"label": "30", "value": 30},
		{"label": "60", "value": 60},
		{"label": "120", "value": 120},
		{"label": "144", "value": 144},
		{"label": "165", "value": 165},
		{"label": "240", "value": 240},
	]
	_add_graphics_option(parent, "FRAME RATE CAP", "FpsCapOption", fps_caps, "fps_cap",
		func() -> Variant: return GameSettings.fps_cap,
		"Maximum frame rate limit (pairs with V-Sync and F3 FPS readout).")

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
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 12)
	var lbl := MenuTheme.label(label_text, 14, MenuTheme.DIM, 1)
	lbl.custom_minimum_size.x = OPTION_LABEL_W
	lbl.clip_text = true
	lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lbl.tooltip_text = label_text
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var opt := OptionButton.new()
	opt.name = node_name
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt.fit_to_longest_item = false
	opt.clip_text = true
	opt.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	opt.add_theme_font_size_override("font_size", 14)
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
	bind_desc(opt, desc)
	row.add_child(lbl)
	row.add_child(opt)
	parent.add_child(row)
	return opt


func _add_graphics_option(parent: Control, label_text: String, node_name: String, items: Array[Dictionary], key: String, getter: Callable, desc: String) -> OptionButton:
	var opt := _add_option_row(parent, label_text, node_name, items, getter.call(), func(val: Variant):
		GameSettings.set_graphics_option(key, val, true, true)
		_sync_graphics_ui(), desc)
	_graphics_sync_callbacks.append(func(): _select_option_by_meta(opt, getter.call()))
	return opt


func _add_graphics_toggle(parent: Control, label_text: String, node_name: String, key: String, getter: Callable, desc: String) -> CheckButton:
	var cb := CheckButton.new()
	cb.name = node_name
	cb.text = label_text
	cb.button_pressed = bool(getter.call())
	cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cb.clip_text = true
	cb.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	cb.tooltip_text = label_text
	cb.add_theme_font_size_override("font_size", 15)
	cb.toggled.connect(func(on: bool):
		if _syncing_graphics:
			return
		GameSettings.set_graphics_option(key, on, true, true)
		_sync_graphics_ui())
	bind_desc(cb, desc)
	parent.add_child(cb)
	_graphics_sync_callbacks.append(func(): cb.button_pressed = bool(getter.call()))
	return cb


func _add_scale_slider(parent: Control, label_text: String, node_name: String, min_v: float, max_v: float, step_v: float, current: float, on_change: Callable, desc: String) -> HSlider:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 12)
	var lbl := MenuTheme.label(label_text, 14, MenuTheme.DIM, 1)
	lbl.custom_minimum_size.x = OPTION_LABEL_W
	lbl.clip_text = true
	lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lbl.tooltip_text = label_text
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var slider := HSlider.new()
	slider.name = node_name
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step_v
	slider.value = current
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var val_lbl := MenuTheme.label("%d%%" % roundi(slider.value * 100.0), 14)
	val_lbl.name = node_name + "Value"
	val_lbl.custom_minimum_size.x = 52.0
	val_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value_changed.connect(func(v: float) -> void:
		var clamped := GameSettings.clamp_ui_scale(v)
		val_lbl.text = "%d%%" % roundi(clamped * 100.0)
		on_change.call(clamped))
	bind_desc(slider, desc)
	row.add_child(lbl)
	row.add_child(slider)
	row.add_child(val_lbl)
	parent.add_child(row)
	return slider


func _add_graphics_slider(parent: Control, label_text: String, node_name: String, min_v: float, max_v: float, step_v: float, getter: Callable, fmt: Callable, key: String, desc: String) -> HSlider:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 12)
	var lbl := MenuTheme.label(label_text, 14, MenuTheme.DIM, 1)
	lbl.custom_minimum_size.x = OPTION_LABEL_W
	lbl.clip_text = true
	lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lbl.tooltip_text = label_text
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var slider := HSlider.new()
	slider.name = node_name
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step_v
	slider.value = float(getter.call())
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var val_lbl := MenuTheme.label(String(fmt.call(slider.value)), 14)
	val_lbl.custom_minimum_size.x = 52.0
	val_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value_changed.connect(func(v: float):
		val_lbl.text = String(fmt.call(v))
		if _syncing_graphics:
			return
		GameSettings.set_graphics_option(key, v, true, true)
		_sync_graphics_ui())
	bind_desc(slider, desc)
	row.add_child(lbl)
	row.add_child(slider)
	row.add_child(val_lbl)
	parent.add_child(row)
	_graphics_sync_callbacks.append(func():
		var cur: float = float(getter.call())
		slider.value = cur
		val_lbl.text = String(fmt.call(cur)))
	return slider
