extends Control
## Title screen: Continue and Load game (when a save exists), Single player, Co-op, Multiplayer (with the Steam plug-in),
## Settings, Quit.

const CHARACTER_SELECT := "res://scenes/menu/character_select.tscn"
const GAME := "res://scenes/main.tscn"
const MENU_LEFT := 110.0  # x of the button column before the orbit bend
const MENU_TOP := 388.0  # y of the button column, and its gap
const MENU_GAP := UiSpace.M
const MENU_TOP_SAVES := 330.0  # the same with the two extra buttons, which need the room
const MENU_GAP_SAVES := UiSpace.S
const MENU_GAP_FULL := UiSpace.TIGHT  # with Multiplayer as well, or Quit runs into the key hints
const LOAD_PANEL_TOP := 322.0  # the slot cards are tall, so their panel sits higher than the other panels
const NOTICE_TOP := 56.0
const OFFER_TITLE := "FIRST LANDING?"
const OFFER_TEXT := "A short tutorial shows you how to walk, mine, build and pause. You can leave it at any time."
const OFFER_FONT := 18
const KEY_HINT := "ARROWS  SELECT     ENTER  CONFIRM     ESC  BACK"
const PAD_HINT := "ARROWS / STICK  SELECT     ENTER / A  CONFIRM     ESC / B  BACK"  # with a gamepad connected
const BAR_SIZE := Vector2(260, 4)  # the sunrise bar under the title
const SUBTITLES := {
	"continue": "Back to the newest save", "single": "Land on a new world", "load": "Pick a saved colony",
	"coop": "This screen or your network", "multi": "Play with Steam friends", "settings": "Sound and screen", "quit": "See you in orbit"}

var buttons: Dictionary = {}  # name -> NeonButton
var notice: Label  # GameSession.menu_notice; null when there is nothing to say
var _menu: Control
var _title: Control  # the game name, hidden while settings is open
var _corner_text: Array[Label] = []  # version, key hints and telemetry: they would show through the settings screen
var _panel: GlassPanel  # the open sub-panel (settings / co-op / multiplayer), if any
var _multiplayer: MultiplayerPanel  # inside `_panel` while Co-op or Multiplayer is open
var _hint: Label  # the footer that names the menu controls
var _pads: Array[int] = []  # connected gamepads
var _telemetry: Label
var _telemetry_time := 0.0


func _ready() -> void:
	GameSettings.load_and_apply()
	MenuMusic.start(get_tree())
	StatusLamps.paint_icons_ahead()  # for the tip on the loading screen, see _exit_tree
	GameSession.host_online = false  # only the Co-op and Multiplayer panels ask for these two, on the way into a run
	GameSession.same_screen = false
	GameSession.tutorial = false
	InputSetup.set_menu_pad(true)  # through character select and game options; `main.gd` turns it off
	theme = MenuTheme.make()
	set_anchors_preset(PRESET_FULL_RECT)
	add_child(SpaceBackground.new(SpaceBackground.Layout.HERO))
	_build_title()
	_build_menu()
	_build_hud_details()
	_build_notice()
	_intro()
	(buttons.continue if buttons.has("continue") else buttons.single).grab_focus.call_deferred()
	if GameSession.reopen_multiplayer:  # a join failed after it left the menu
		GameSession.reopen_multiplayer = false
		_open_multiplayer.call_deferred(GameSession.host_on_steam)


## Takes in the icon tiles that `_ready` started, so that their task is waited for whichever way the menu is left.
func _exit_tree() -> void:
	StatusLamps.icon_atlas_image()


func _build_title() -> void:
	var box := VBoxContainer.new()
	box.position = Vector2(110, 120)
	box.add_theme_constant_override("separation", 0)
	box.add_child(MenuTheme.label("COLONY  LOG  //  UNCHARTED  WORLD", 15, MenuTheme.TEAL, 6))
	var t1 := MenuTheme.label("MOSSFALL", 74, MenuTheme.TEXT, 8, 0.6)
	t1.add_theme_color_override("font_shadow_color", Color(1.0, 0.6, 0.3, 0.12))
	t1.add_theme_constant_override("shadow_offset_x", 0)
	t1.add_theme_constant_override("shadow_offset_y", 0)
	t1.add_theme_constant_override("shadow_outline_size", 18)
	box.add_child(t1)
	var t2 := MenuTheme.label("C O L O N Y", 34, MenuTheme.SUN, 10, 0.3)
	t2.add_theme_color_override("font_shadow_color", Color(1.0, 0.7, 0.3, 0.3))
	t2.add_theme_constant_override("shadow_outline_size", 14)
	box.add_child(t2)
	var line := Control.new()
	line.custom_minimum_size = Vector2(BAR_SIZE.x, 26)
	line.draw.connect(func() -> void:
		MenuTheme.draw_gradient_bar(line, Rect2(0, 12, BAR_SIZE.x, BAR_SIZE.y), MenuTheme.SUN, MenuTheme.CORAL))
	box.add_child(line)
	add_child(box)
	_title = box


func _build_menu() -> void:
	var saves := SaveSystem.has_any()
	_menu = Control.new()
	_menu.position = Vector2(MENU_LEFT, MENU_TOP_SAVES if saves else MENU_TOP)
	add_child(_menu)
	var items := []
	if saves:
		items.append(["continue", "CONTINUE", _on_continue])
	items.append(["single", "SINGLE PLAYER", _on_single])
	if saves:
		items.append(["load", "LOAD GAME", _on_load])
	items.append(["coop", "CO-OP", _on_coop])
	if SteamTransport.installed():
		items.append(["multi", "MULTIPLAYER", _on_multi])
	items.append_array([
		["settings", "SETTINGS", _on_settings],
		["quit", "QUIT", _on_quit],
	])
	var gap := MENU_GAP
	if saves:
		gap = MENU_GAP_FULL if SteamTransport.installed() else MENU_GAP_SAVES
	var rows: Array[NeonButton] = []
	var orbit := OrbitPath.new()
	_menu.add_child(orbit)
	var n := 1
	for it in items:
		var b := NeonButton.new(it[1], "%02d" % n)
		b.subtitle = SUBTITLES[it[0]]
		b.pressed.connect(it[2])
		var t := float(n - 1) / maxf(float(items.size() - 1), 1.0)
		b.position = Vector2(OrbitPath.offset_at(t), float(n - 1) * (NeonButton.HEIGHT + gap))
		b.size = b.custom_minimum_size
		_menu.add_child(b)
		buttons[it[0]] = b
		rows.append(b)
		n += 1
	if saves:
		buttons.continue.subtitle = _continue_subtitle()
	orbit.setup(rows)


## "Back to Day 6, 08:05" for the newest save.
func _continue_subtitle() -> String:
	var info := SaveSystem.summary(SaveSystem.newest_slot())
	if info.has("day"):
		return "Back to Day %d, %02d:%02d" % [info.day, info.minutes / 60, info.minutes % 60]
	return SUBTITLES.continue


func _build_hud_details() -> void:
	var frame := Control.new()
	frame.set_anchors_preset(PRESET_FULL_RECT)
	frame.mouse_filter = MOUSE_FILTER_IGNORE
	frame.draw.connect(func():
		var s := frame.size
		var c := Color(MenuTheme.SUN, 0.4)
		var m := 28.0
		var l := 46.0
		for corner in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
			var p: Vector2 = Vector2(m + corner.x * (s.x - 2 * m), m + corner.y * (s.y - 2 * m))
			var dx: float = l * (1.0 - 2.0 * corner.x)
			var dy: float = l * (1.0 - 2.0 * corner.y)
			frame.draw_line(p, p + Vector2(dx, 0), c, 2.0)
			frame.draw_line(p, p + Vector2(0, dy), c, 2.0))
	add_child(frame)
	var ver := MenuTheme.label(GameVersion.text(), 14, MenuTheme.DIM, 4)
	ver.set_anchors_preset(PRESET_BOTTOM_LEFT)
	ver.position = Vector2(60, -64)
	add_child(ver)
	_hint = MenuTheme.label("", 13, MenuTheme.DIM, 3)
	_hint.set_anchors_preset(PRESET_BOTTOM_LEFT)
	_hint.position = Vector2(60, -94)
	add_child(_hint)
	_pads.assign(Input.get_connected_joypads())
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	_show_hint()
	_telemetry = MenuTheme.label("", 13, Color(MenuTheme.TEAL, 0.7), 3)
	_telemetry.set_anchors_preset(PRESET_TOP_RIGHT)
	_telemetry.grow_horizontal = GROW_DIRECTION_BEGIN
	_telemetry.position = Vector2(-60, 56)
	_telemetry.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_telemetry)
	_corner_text = [ver, _hint, _telemetry]


func _on_joy_connection_changed(id: int, connected: bool) -> void:
	_pads.erase(id)
	if connected:
		_pads.append(id)
	_show_hint()


func _show_hint() -> void:
	_hint.text = KEY_HINT if _pads.is_empty() else PAD_HINT


## Says why the player is back here when it was not their choice, e.g. an online host ended the game.
func _build_notice() -> void:
	if GameSession.menu_notice.is_empty():
		return
	notice = MenuTheme.label(GameSession.menu_notice, 22, MenuTheme.SUN, 3, 0.3)
	GameSession.menu_notice = ""
	notice.set_anchors_preset(PRESET_CENTER_TOP)
	notice.grow_horizontal = GROW_DIRECTION_BOTH
	notice.offset_top = NOTICE_TOP
	add_child(notice)


func _process(delta: float) -> void:
	_telemetry_time -= delta
	if _telemetry_time <= 0.0:
		_telemetry_time = 0.5
		_telemetry.text = "ORBIT  %d KM\nATMOS  %.2f BAR\nSURFACE  %d°C\nSIGNAL  %s" % [
			412 + randi() % 3, 1.18 + randf() * 0.02, 27 + randi() % 2,
			"LOCKED" if Time.get_ticks_msec() % 2000 < 1500 else "······"]


func _intro() -> void:
	_title.modulate.a = 0.0
	var tw := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_title, "modulate:a", 1.0, 0.8)
	tw.tween_property(_title, "position:x", _title.position.x, 0.8).from(_title.position.x - 40)
	var i := 0
	for b in _menu.get_children():
		if not b is NeonButton:
			continue
		b.modulate.a = 0.0
		tw.tween_property(b, "modulate:a", 1.0, 0.45).set_delay(0.35 + i * 0.09)
		i += 1


func _input(event: InputEvent) -> void:
	ControlHints.note(event)  # the tutorial names the controls of the device that chose it


func _unhandled_input(event: InputEvent) -> void:
	if _panel and event.is_action_pressed("ui_cancel"):
		if _multiplayer == null or not _multiplayer.back():
			_close_panel()
		get_viewport().set_input_as_handled()


# --- Actions ----------------------------------------------------------------

func _on_single() -> void:
	_start_new(false, false)


## Goes to the new-game screens, by way of the tutorial offer for someone who has not played yet.
func _start_new(hosting: bool, same_screen: bool) -> void:
	if SaveSystem.has_played():
		_skip_tutorial(hosting, same_screen)
	else:
		_offer_tutorial(hosting, same_screen)


## The session flags wait for a choice: left set after BACK, they would make the next online join host instead.
func _offer_tutorial(hosting: bool, same_screen: bool) -> void:
	_close_panel()  # Co-op or Multiplayer may be open
	var box := _open_panel(OFFER_TITLE, buttons.single)
	var text := MenuTheme.label(OFFER_TEXT, OFFER_FONT, MenuTheme.TEXT, 1)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(text)
	var play := _add_offer_button(box, "PLAY TUTORIAL", "Learn the controls first", _play_tutorial.bind(hosting, same_screen))
	_add_offer_button(box, "SKIP TUTORIAL", "Straight to a new game", _skip_tutorial.bind(hosting, same_screen))
	_add_back(box)
	play.grab_focus.call_deferred()


func _add_offer_button(box: VBoxContainer, text: String, subtitle: String, action: Callable) -> NeonButton:
	var button := NeonButton.new(text)
	button.subtitle = subtitle
	button.pressed.connect(action)
	box.add_child(button)
	return button


func _play_tutorial(hosting: bool, same_screen: bool) -> void:
	GameSession.tutorial = true
	GameSession.host_online = hosting
	GameSession.same_screen = same_screen
	Transition.go(self, GAME)


func _skip_tutorial(hosting: bool, same_screen: bool) -> void:
	GameSession.host_online = hosting
	GameSession.same_screen = same_screen
	Transition.go(self, CHARACTER_SELECT)


## Loads the newest save.
func _on_continue() -> void:
	_start_from(SaveSystem.newest_slot())


func _on_load() -> void:
	var box := _open_panel("LOAD GAME", buttons.load)
	_panel.position.y = LOAD_PANEL_TOP
	var list := SaveSlotList.new()
	var slots: Array = range(SaveSystem.AUTOSAVE, SaveSystem.SLOTS + 1)
	list.setup(slots, false)
	list.slot_chosen.connect(_start_from)
	box.add_child(list)
	_add_back(box)
	list.focus_first()


## Starts the game from the save in `slot`, open to another player online when `hosting` or at this screen when `same_screen`.
func _start_from(slot: int, hosting := false, same_screen := false) -> void:
	var d := SaveSystem.read(slot)
	if d.is_empty():
		return
	GameSession.pending_load = d
	GameSession.host_online = hosting
	GameSession.same_screen = same_screen
	Transition.go(self, GAME)


func _on_quit() -> void:
	get_tree().quit()


func _on_coop() -> void:
	_open_multiplayer(false)


func _on_multi() -> void:
	_open_multiplayer(true)


## Opens Multiplayer when `on_steam`, else Co-op. A colony hosted from the panel is then open to the same players.
func _open_multiplayer(on_steam: bool) -> void:
	GameSession.host_on_steam = on_steam
	var box := _open_panel("MULTIPLAYER" if on_steam else "CO-OP", buttons.multi if on_steam else buttons.coop)
	_panel.position.y = LOAD_PANEL_TOP  # the keypad and the slot cards need the room too
	_multiplayer = MultiplayerPanel.new(on_steam)
	_multiplayer.host_new_requested.connect(_on_host_new)
	_multiplayer.host_slot_chosen.connect(_start_from.bind(true))
	_multiplayer.screen_new_requested.connect(_on_screen_new)
	_multiplayer.screen_slot_chosen.connect(_start_from.bind(false, true))
	_multiplayer.closed.connect(_close_panel)
	_multiplayer.page_changed.connect(func() -> void: _panel.reset_size.call_deferred())
	box.add_child(_multiplayer)


func _on_host_new() -> void:
	_start_new(true, false)


func _on_screen_new() -> void:
	_start_new(false, true)


var _settings_panel: SettingsPanel = null


func settings_tab_index() -> int:
	return _settings_panel.tab_index if _settings_panel != null else 0


func select_settings_tab(idx: int) -> void:
	if _settings_panel != null:
		_settings_panel.select_tab(idx)


func _on_settings() -> void:
	var keep_tab := settings_tab_index()
	var box := _open_panel("SETTINGS", buttons.settings, Vector2.ONE * SettingsPanel.SCREEN_INSET)
	_show_backdrop_text(false)
	SettingsPanel.fill_screen(_panel)
	_settings_panel = SettingsPanel.build_into(box, _close_panel, func(tab_i: int):
		_close_panel()
		_on_settings()
		select_settings_tab(tab_i), keep_tab)
	_settings_panel.tab_buttons[_settings_panel.tab_index].grab_focus.call_deferred()


# --- Sub-panels ---------------------------------------------------------------

var _return_focus: Control


## Swaps the main buttons for a panel in the same spot. Returns its content box.
func _open_panel(title: String, from: Control, at := Vector2(110, 350)) -> VBoxContainer:
	_return_focus = from
	_panel = GlassPanel.new()
	_panel.position = at
	_panel.custom_minimum_size = Vector2(520, 0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", UiSpace.M)
	box.add_child(MenuTheme.title_row(title))
	_panel.add_child(box)
	add_child(_panel)
	_menu.visible = false
	_panel.modulate.a = 0.0
	var tw := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_panel, "modulate:a", 1.0, 0.25)
	tw.tween_property(_panel, "position:x", at.x, 0.25).from(at.x - 30.0)
	return box


func _add_back(box: VBoxContainer) -> void:
	var back := NeonButton.new("BACK")
	back.subtitle = "Back to the orbit"
	back.badge_color = MenuTheme.BADGE_COLORS[2]
	back.pressed.connect(_close_panel)
	box.add_child(back)
	back.grab_focus.call_deferred()


func _show_backdrop_text(shown: bool) -> void:
	_title.visible = shown
	for label: Label in _corner_text:
		label.visible = shown


func _close_panel() -> void:
	_show_backdrop_text(true)
	if _panel == null:
		return
	_panel.queue_free()
	_panel = null
	_multiplayer = null
	_menu.visible = true
	if _return_focus:
		_return_focus.grab_focus()
