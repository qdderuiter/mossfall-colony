class_name PauseMenu
extends CanvasLayer
## The Esc menu in a run: Resume, Save game, Load game, local co-op Join or Leave, Quit to menu, Quit to desktop. Built in code
## like the main menu, with the same glass panels and NeonButtons, over a blurred, warm-tinted view of
## the game, and a colony card beside the buttons. While it is open `GameSession.menu_open` keeps this
## machine's players still, and game time is paused (speed 0) unless the run is shared online. Any pad can use it.

signal opened
signal closed

const MAIN_MENU := "res://scenes/menu/main_menu.tscn"
const LAYER := 60  # above the HUD and the build panel
const BLUR_SHADER := preload("res://scripts/ui/menu/pause_blur.gdshader")
const TITLE_FONT := 28
const HOLD_TITLE := "COLONY ON HOLD"
const ONLINE_TITLE := "GAME MENU"  # online the clock keeps running under the menu
const PANEL_GAP := UiSpace.S
const TITLE_GAP := UiSpace.S  # extra room under the page title
const COLUMN_GAP := UiSpace.L
const CARD_WIDTH := 330.0
const SKY_HEIGHT := 104.0
const CARD_GAP := UiSpace.M
const RULES_FONT := 12  # small enough for the whole rules line to fit the card
const VERSION_FONT := 14  # same small size as the main menu version
const VERSION_MARGIN := 40.0
const REPLAY_SECONDS := 6.0  # long enough to read a full tip
const JOIN_TEXT := "JOIN PLAYER 2"  # local co-op seats two players (Coop.LOCAL_PLAYERS)
const LEAVE_TEXT := "PLAYER 2 LEAVES"
const LEAVE_TUTORIAL_TEXT := "LEAVE TUTORIAL"
const INVITE_TEXT := "INVITE FRIENDS"
const INVITED_TAG := "INVITED"
const NOT_SENT_TAG := "NOT SENT"
const FRIENDS_HEIGHT := 380.0  # about five friends, then the list scrolls
const SUBTITLES := {
	"RESUME": "Back to work", "SAVE GAME": "Keep this moment", "LOAD GAME": "Return to another day",
	"PHOTO MODE": "Frame and save a picture", "SETTINGS": "Video, audio and controls", "WORK": "Give your settlers jobs",
	"QUIT TO MENU": "Autosaves first", "QUIT TO DESKTOP": "Autosaves first",
	JOIN_TEXT: "A free gamepad or the arrow keys", LEAVE_TEXT: "Their things go into storage",
	LEAVE_TUTORIAL_TEXT: "On to a new game", INVITE_TEXT: "Friends online on Steam"}

var _settings_panel: SettingsPanel = null
var _version: Label
var _release_screen := Callable()  # undoes the full-screen size the settings page gives `panel`
var _colony_edit_name: LineEdit = null
var _colony_edit_flag: ColonyFlagView = null
var _colony_edit_emblem := 0
var _colony_edit_palette := 0
var _colony_suggest_idx := 0
var _tip_card := GlassPanel.new()  # a random tip under the columns, exactly as wide as the two together
var _tip: Dictionary = {}  # the tip picked when the menu opened

var main: Node  # the run (main.gd): save_to, load_slot, autosave
var is_open := false
var panel: GlassPanel  # the panel with the buttons
var _root: Control
var _shade: ColorRect  # the blur backdrop
var _box: VBoxContainer
var _card: GlassPanel  # the colony card on the right
var _badges := 0  # buttons added on this page, to colour their badges
var _return_speed := 1
var _holds_clock := false  # true while this menu is what keeps time stopped
var _page := "main"
var _title_label: Label  # the current page's title


func _ready() -> void:
	layer = LAYER
	_root = Control.new()
	_root.theme = MenuTheme.make()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP  # clicks must not reach the game underneath
	_root.visible = false
	add_child(_root)
	_shade = ColorRect.new()
	_shade.material = ShaderMaterial.new()
	(_shade.material as ShaderMaterial).shader = BLUR_SHADER
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_shade)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(centre)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", COLUMN_GAP)
	centre.add_child(rows)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", COLUMN_GAP)
	columns.alignment = BoxContainer.ALIGNMENT_CENTER
	rows.add_child(columns)
	rows.add_child(_tip_card)
	panel = GlassPanel.new()
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", PANEL_GAP)
	panel.add_child(_box)
	columns.add_child(panel)
	_card = GlassPanel.new()
	_card.custom_minimum_size.x = CARD_WIDTH
	_card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	columns.add_child(_card)
	_version = MenuTheme.label(GameVersion.text(), VERSION_FONT, MenuTheme.DIM, 4)
	_version.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_version.position = Vector2(VERSION_MARGIN, -VERSION_MARGIN - VERSION_FONT)
	_root.add_child(_version)


func _exit_tree() -> void:
	if is_open:
		InputSetup.set_menu_pad(false)
		GameSession.menu_open = false
		GameSession.typing = false


## Esc: closes the menu (or steps back from a slot list), or opens it when nothing else in the run is open.
## While it is open, B on any pad goes back too (`ui_cancel`), not only player 1's.
func _unhandled_input(event: InputEvent) -> void:
	if not (event.is_action_pressed("p1_cancel") or (is_open and event.is_action_pressed("ui_cancel"))):
		return
	if is_open:
		Sfx.trigger("ui_back")
		if _page != "main":
			_show_main()
		else:
			close()
		get_viewport().set_input_as_handled()
	elif not _something_open():
		open()
		get_viewport().set_input_as_handled()


## True while a player has the build panel, a placement, a recipe panel, the trade screen or the colony log, a HUD panel or the catch card up:
## Esc closes those first.
func _something_open() -> bool:
	if GameSession.typing:
		return true
	for p in get_tree().get_nodes_in_group("players"):
		if p.build_state != Player.BuildState.NONE or p.panel_machine != null or p.trade_open or p.log_open or p.removal_cell != Player.NO_CELL \
				or (p.player_index == 1 and (p.is_sitting() or p.is_sleeping()) and not GameClock.is_paused()):  # Esc gets player 1 up (paused, they cannot get up, so they get the menu); another player's seat or bed is not theirs
			return true
	var hud: Node = main.hud
	return hud != null and (hud.work_panel.visible or hud.fishing_hud.card.visible
		or (hud.event_dialog != null and hud.event_dialog.is_open)
		or (hud.recipe_book != null and hud.recipe_book.is_open)
		or (hud.world_map != null and hud.world_map.is_open)
		or hud.stats_panel != null and hud.stats_panel.is_open())


func open() -> void:
	if is_open:
		return
	var photo: PhotoMode = main.get("photo_mode") if main != null else null
	if photo != null:
		photo.close()  # first, so the speed this menu puts back is the one from before the photo
	is_open = true
	_sync_clock_hold()
	GameSession.menu_open = true
	InputSetup.set_menu_pad(true)
	_root.visible = true
	_tip = Tips.random(_seen_items(), _can_save())
	_show_main()
	opened.emit()


func close() -> void:
	if not is_open:
		return
	is_open = false
	GameSession.menu_open = false
	InputSetup.set_menu_pad(false)
	_sync_clock_hold()
	_root.visible = false
	closed.emit()


func _process(_delta: float) -> void:
	_sync_clock_hold()  # a player on another machine may join or leave while the menu is open


## Stops time while the menu is open offline, and puts the speed back when that no longer holds.
func _sync_clock_hold() -> void:
	var hold := is_open and not GameClock.is_shared_online()
	if hold == _holds_clock:
		return
	_holds_clock = hold
	if _page == "main" and is_instance_valid(_title_label):
		_title_label.text = _main_title()
	if hold:
		_return_speed = GameClock.speed_index
		GameClock.set_speed_index(0)
	else:
		GameClock.set_speed_index(_return_speed)


## Empties the panel and starts a new page with a title.
func _begin_page(page: String, title: String) -> void:
	if _release_screen.is_valid():
		_release_screen.call()
		_release_screen = Callable()
	_page = page
	_badges = 0
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	var title_row := MenuTheme.title_row(title, TITLE_FONT)
	_title_label = title_row.get_child(1) as Label
	_box.add_child(title_row)
	var gap := Control.new()
	gap.custom_minimum_size.y = TITLE_GAP
	_box.add_child(gap)
	_card.visible = false
	_tip_card.visible = false
	_version.visible = true


func _add_button(text: String, action: Callable, parent: Control = null) -> NeonButton:
	var b := NeonButton.new(text)
	b.subtitle = SUBTITLES.get(text, "")
	b.badge_color = MenuTheme.BADGE_COLORS[_badges % MenuTheme.BADGE_COLORS.size()]
	_badges += 1
	b.pressed.connect(func() -> void: Sfx.trigger("ui_back" if text in ["BACK", "CANCEL"] else "ui_click"))
	b.pressed.connect(action)
	(parent if parent != null else _box).add_child(b)
	return b


## Focuses a control next frame, if it is still in the menu by then (pages can change in between).
func _focus_later(c: Control) -> void:
	(func() -> void:
		if is_instance_valid(c) and c.is_inside_tree():
			c.grab_focus()).call_deferred()


func _show_main() -> void:
	_begin_page("main", _main_title())
	var first := _add_button("RESUME", close)
	var tutorial: Tutorial = main.get("tutorial") if main != null else null
	if tutorial != null:
		_add_button(LEAVE_TUTORIAL_TEXT, _leave_tutorial.bind(tutorial))
	else:
		_add_button("SAVE GAME", _show_slots.bind(true))
		var load_button := _add_button("LOAD GAME", _show_slots.bind(false))
		load_button.disabled = not SaveSystem.has_any()
	_add_button("PHOTO MODE", _open_photo_mode)
	_add_button("SETTINGS", _show_settings.bind(0))
	_add_coop_button()
	if _steam_host() != null:
		_add_button(INVITE_TEXT, _show_friends)
	var quit_buttons: Array[NeonButton] = [_add_button("QUIT TO MENU", _quit_to_menu), _add_button("QUIT TO DESKTOP", _quit_to_desktop)]
	if tutorial != null:
		for button in quit_buttons:
			button.subtitle = Tutorial.NOT_SAVED
	_build_card()
	_build_tip_card()
	_focus_later(first)


func _main_title() -> String:
	return ONLINE_TITLE if GameClock.is_shared_online() else HOLD_TITLE


func _seen_items() -> Dictionary:
	var world: World = main.get("world") if main != null else null
	return world.seen_items if world != null else {}


func _can_save() -> bool:
	return main == null or main.get("tutorial") == null


func _build_tip_card() -> void:
	for c in _tip_card.get_children():
		_tip_card.remove_child(c)
		c.queue_free()
	_tip_card.visible = true
	var row := TipViews.row(_tip)
	var text := row.get_child(1) as Label
	text.custom_minimum_size.x = 0.0  # its usual width would push the card past the columns; it wraps instead
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add_button(Tips.OPEN_BUTTON, _show_tips, row)
	_tip_card.add_child(row)


func _show_tips() -> void:
	_begin_page("tips", Tips.PAGE_TITLE)
	var tips := Tips.unlocked(_seen_items(), _can_save())
	var locked := Tips.TIPS.size() - Tips.unlocked(_seen_items()).size()
	var list := TipViews.list(tips, _replay_tip)
	_box.add_child(list)
	if locked > 0:
		_box.add_child(MenuTheme.label(Tips.LOCKED_NOTE % locked, VERSION_FONT, MenuTheme.DIM, 2))
	var back := _add_button(Tips.BACK_BUTTON, _show_main)
	back.subtitle = Tips.BACK_SUBTITLE
	_focus_later(list.find_child(TipViews.REPLAY_NAME, true, false) as Control)


## Closes the menu and shows the tip again as a toast over the game. Changes nothing else.
func _replay_tip(tip: Dictionary) -> void:
	close()
	if main != null and main.get("hud") != null:
		main.hud.show_message(Tips.text_of(tip), REPLAY_SECONDS)


## Join for a free seat with a free device, Leave once a local player 2 is in; nothing outside a run.
## Online the other seats are other machines', which leave by quitting.
func _add_coop_button() -> void:
	var coop: Coop = main.get("coop") if main != null else null
	if coop == null:
		return
	var second := coop.player(Coop.LOCAL_PLAYERS)
	if second != null and not second.remote:
		if not GameClock.is_shared_online():
			_add_button(LEAVE_TEXT, _coop_leave.bind(coop))
	elif coop.can_join():
		_add_button(JOIN_TEXT, _coop_join.bind(coop))


## The Steam connection of a run this player hosts there, else null. Does not make a session node just by looking.
func _steam_host() -> SteamTransport:
	var session := get_tree().root.get_node_or_null(NetSession.NODE_NAME) as NetSession
	return session.steam_host() if session != null else null


## The Steam friends who are online; pressing one sends an invite.
func _show_friends() -> void:
	_begin_page("friends", INVITE_TEXT)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = FRIENDS_HEIGHT
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	_box.add_child(scroll)
	var friends := SteamTransport.friends_online()
	for friend: Dictionary in friends:
		_add_button(str(friend.name), _invite.bind(int(friend.id), list, list.get_child_count()), list)
	if friends.is_empty():
		list.add_child(MenuTheme.label("No friends online", VERSION_FONT, MenuTheme.DIM, 2))
	var back := _add_button("BACK", _show_main)
	back.subtitle = "Back to the pause menu"
	_focus_later(back if friends.is_empty() else list.get_child(0) as Control)


## Invites `friend`, whose button is number `index` in `list`, and says so on that button.
func _invite(friend: int, list: Control, index: int) -> void:
	var steam := _steam_host()
	var button := list.get_child(index) as NeonButton
	button.tag = INVITED_TAG if steam != null and steam.invite(friend) else NOT_SENT_TAG
	button.queue_redraw()


func _coop_join(coop: Coop) -> void:
	close()
	coop.join_from_menu()


func _leave_tutorial(tutorial: Tutorial) -> void:
	close()
	tutorial.leave()


func _coop_leave(coop: Coop) -> void:
	close()
	coop.leave(Coop.LOCAL_PLAYERS)


func _show_settings(start_tab := 0) -> void:
	_begin_page("settings", "SETTINGS")
	_release_screen = SettingsPanel.fill_screen(panel)
	_version.visible = false  # it would sit on RESET DEFAULTS
	_settings_panel = SettingsPanel.build_into(_box, _show_main, _show_settings, start_tab)
	_focus_later(_settings_panel.tab_buttons[_settings_panel.tab_index])


## The colony card: the day and clock, a sky strip, four numbers and the world's rules. Hidden without a run.
func _build_card() -> void:
	for c in _card.get_children():
		_card.remove_child(c)
		c.queue_free()
	_card.visible = main != null and main.get("world") != null
	if not _card.visible:
		return
	var world: World = main.world
	var minutes := GameClock.minutes_of_day()
	var buildings := world.buildings.size()
	var settlers := world.colony.settlers.size()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", CARD_GAP)
	var id_row := HBoxContainer.new()
	id_row.add_theme_constant_override("separation", UiSpace.S)
	var flag_view := ColonyFlagView.new(world.colony_emblem, world.colony_palette, Vector2(46, 32))
	flag_view.name = "CardColonyFlag"
	flag_view.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	id_row.add_child(flag_view)
	var id_col := VBoxContainer.new()
	id_col.add_theme_constant_override("separation", 0)
	id_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var name_lbl := MenuTheme.label(world.colony_name, 22, MenuTheme.TEXT, 2, 0.3)
	name_lbl.name = "CardColonyName"
	id_col.add_child(name_lbl)
	id_col.add_child(MenuTheme.label("DAY %d  ·  %02d:%02d" % [GameClock.day_number(), minutes / 60, minutes % 60], 16, MenuTheme.SUN, 3, 0.3))
	id_row.add_child(id_col)
	var edit_btn := Button.new()
	edit_btn.name = "CardColonyEditButton"
	edit_btn.text = "BANNER"
	edit_btn.tooltip_text = "Colony name, emblem & colours"
	edit_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	edit_btn.custom_minimum_size = Vector2(72, 32)
	edit_btn.add_theme_font_size_override("font_size", 12)
	edit_btn.pressed.connect(func() -> void:
		Sfx.trigger("ui_click")
		_show_colony_editor())
	id_row.add_child(edit_btn)
	box.add_child(id_row)
	var sky := Control.new()
	sky.custom_minimum_size = Vector2(0, SKY_HEIGHT)
	sky.draw.connect(func() -> void:
		ColonyArt.draw(sky, Rect2(Vector2.ZERO, sky.size), minutes, buildings, settlers))
	box.add_child(sky)
	box.add_child(_stat_row("Buildings", str(buildings), MenuTheme.BADGE_COLORS[0]))
	box.add_child(_stat_row("Settlers", str(settlers), MenuTheme.BADGE_COLORS[2]))
	var mood := "%.1f / %d" % [Mood.average(world.colony), Mood.MAX] if settlers > 0 else "-"
	box.add_child(_stat_row("Average mood", mood, MenuTheme.BADGE_COLORS[0]))
	var supply := 0.0  # summed here, so the card is right even before the grid's first update
	var demand := 0.0
	for b: Building in world.buildings.values():
		supply += b.power_output()
		demand += b.power_use()
	box.add_child(_stat_row("Power", "%d / %d" % [roundi(supply), roundi(demand)], MenuTheme.BADGE_COLORS[1]))
	var rules := MenuTheme.label(_rules_line(GameSession.rules), RULES_FONT, MenuTheme.TEAL, 1)
	rules.name = "CardRules"
	rules.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(rules)
	_add_button("WORK", _open_work, box)
	_card.add_child(box)


## The preset's name with the values picked, since the sliders can move off the preset (#380).
func _rules_line(rules: Dictionary) -> String:
	return "%s  ·  RES %.1fx  ·  STORMS %.1fx  ·  MAP %s" % [
		str(rules["label"]).to_upper(), float(rules["resource_richness"]), float(rules["storm_frequency"]), GameRules.map_size_name(int(rules["map_size"])).to_upper()]


func _show_colony_editor() -> void:
	if main == null or main.get("world") == null:
		return
	var world: World = main.world
	_colony_edit_emblem = world.colony_emblem
	_colony_edit_palette = world.colony_palette
	_begin_page("colony", "COLONY BANNER")
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", UiSpace.M)
	_colony_edit_flag = ColonyFlagView.new(_colony_edit_emblem, _colony_edit_palette, Vector2(68, 46))
	_colony_edit_flag.name = "EditorFlagPreview"
	top.add_child(_colony_edit_flag)
	_colony_edit_name = LineEdit.new()
	_colony_edit_name.name = "EditorColonyName"
	_colony_edit_name.max_length = ColonyIdentity.MAX_NAME_LEN
	_colony_edit_name.text = world.colony_name
	_colony_edit_name.placeholder_text = ColonyIdentity.DEFAULT_NAME
	_colony_edit_name.custom_minimum_size = Vector2(240, 42)
	_colony_edit_name.add_theme_font_size_override("font_size", 18)
	_colony_edit_name.focus_entered.connect(func() -> void: GameSession.typing = true)
	_colony_edit_name.focus_exited.connect(func() -> void: GameSession.typing = false)
	top.add_child(_colony_edit_name)
	var dice := Button.new()
	dice.name = "EditorDiceButton"
	dice.text = "DICE"
	dice.tooltip_text = "Suggest next colony name"
	dice.custom_minimum_size = Vector2(64, 42)
	dice.pressed.connect(func() -> void:
		_colony_suggest_idx = posmod(_colony_suggest_idx + 1, ColonyIdentity.NAMES.size())
		_colony_edit_name.text = ColonyIdentity.suggest_name(_colony_suggest_idx))
	top.add_child(dice)
	_box.add_child(top)

	_box.add_child(MenuTheme.label("EMBLEM", 13, MenuTheme.TEAL, 4))
	var emblem_grid := GridContainer.new()
	emblem_grid.columns = 6
	emblem_grid.add_theme_constant_override("h_separation", UiSpace.S)
	emblem_grid.add_theme_constant_override("v_separation", UiSpace.S)
	for i in ColonyIdentity.EMBLEMS.size():
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(56, 38)
		btn.tooltip_text = ColonyIdentity.emblem_label(i)
		var icon := ColonyFlagView.new(i, _colony_edit_palette, Vector2(44, 28))
		icon.position = Vector2(6, 5)
		icon.size = Vector2(44, 28)
		btn.add_child(icon)
		btn.pressed.connect(func() -> void:
			_colony_edit_emblem = i
			_colony_edit_flag.emblem = i)
		emblem_grid.add_child(btn)
	_box.add_child(emblem_grid)

	_box.add_child(MenuTheme.label("COLOURS", 13, MenuTheme.TEAL, 4))
	var pal_row := HBoxContainer.new()
	pal_row.add_theme_constant_override("separation", UiSpace.S)
	for i in ColonyIdentity.PALETTES.size():
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(56, 36)
		btn.tooltip_text = str(ColonyIdentity.palette_at(i)["name"])
		var sw := ColonyFlagView.new(_colony_edit_emblem, i, Vector2(44, 24))
		sw.position = Vector2(6, 6)
		sw.size = Vector2(44, 24)
		btn.add_child(sw)
		btn.pressed.connect(func() -> void:
			_colony_edit_palette = i
			_colony_edit_flag.palette = i)
		pal_row.add_child(btn)
	_box.add_child(pal_row)

	var save_btn := _add_button("APPLY", func() -> void:
		GameSession.typing = false
		var chosen := ColonyIdentity.sanitize_name(_colony_edit_name.text, world.colony_name)
		if world.requests != null:
			world.requests.ask(Requests.Act.IDENTITY, [chosen, _colony_edit_emblem, _colony_edit_palette])
		else:
			world.set_colony_identity(chosen, _colony_edit_emblem, _colony_edit_palette)
			GameSession.set_colony_identity(world.colony_name, world.colony_emblem, world.colony_palette)
		_show_main())
	save_btn.subtitle = "Update flag and banner"
	_add_button("BACK", func() -> void:
		GameSession.typing = false
		_show_main()).subtitle = "Keep current banner"
	_focus_later(_colony_edit_name)


func _stat_row(name: String, value: String, tint: Color) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UiSpace.S)
	row.add_child(BadgeIcon.new(tint))
	var n := MenuTheme.label(name, 18, MenuTheme.DIM, 2)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(n)
	var v := MenuTheme.label(value, 22, MenuTheme.TEXT, 2, 0.4)
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(v)
	return row


func _open_photo_mode() -> void:
	close()
	main.photo_mode.open()


## Leaves the menu (game time runs again) and opens the Work panel over the game.
func _open_work() -> void:
	close()
	main.hud.work_panel.open(main.world)


func _show_slots(for_saving: bool) -> void:
	_begin_page("save" if for_saving else "load", "SAVE GAME" if for_saving else "LOAD GAME")
	var slots: Array = range(1, SaveSystem.SLOTS + 1)
	if not for_saving:
		slots.push_front(SaveSystem.AUTOSAVE)
	var list := SaveSlotList.new()
	list.setup(slots, for_saving)
	list.slot_chosen.connect(_on_slot_chosen.bind(for_saving, list))
	_box.add_child(list)
	var back := _add_button("BACK", _show_main)
	back.subtitle = "Back to the pause menu"
	if list.buttons.values().all(func(b: NeonButton) -> bool: return b.disabled):
		_focus_later(back)
	else:
		list.focus_first()


func _on_slot_chosen(slot: int, for_saving: bool, list: SaveSlotList) -> void:
	if not for_saving:
		close()
		if main != null:
			main.load_slot(slot)
	elif list.infos[slot].empty:
		_save_and_close(slot)
	else:
		_confirm_overwrite(slot)


func _confirm_overwrite(slot: int) -> void:
	_begin_page("confirm", "OVERWRITE SLOT %d?" % slot)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", COLUMN_GAP)
	_box.add_child(row)
	var card := SlotCard.new(slot, SaveSystem.summary(slot), true)
	card.focus_mode = Control.FOCUS_NONE
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(card)
	var buttons := VBoxContainer.new()
	buttons.add_theme_constant_override("separation", PANEL_GAP)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(buttons)
	var no := _add_button("CANCEL", _show_slots.bind(true), buttons)
	no.subtitle = "Keep the old save"
	var yes := _add_button("OVERWRITE", _save_and_close.bind(slot), buttons)
	yes.subtitle = "Replace it with this moment"
	_focus_later(no)


func _save_and_close(slot: int) -> void:
	close()
	if main != null:
		main.save_to(slot)


func _quit_to_menu() -> void:
	_leave_run()
	close()
	Transition.go(self, MAIN_MENU)


func _quit_to_desktop() -> void:
	_leave_run()
	get_tree().quit()


## Saves, then ends an online game while the run still stands, so the other player hears why.
func _leave_run() -> void:
	if main != null:
		main.autosave()
	NetSession.of(get_tree()).close()
