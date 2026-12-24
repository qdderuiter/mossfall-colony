class_name MultiplayerPanel
extends VBoxContainer
## The main menu's Co-op and Multiplayer panels. Co-op (#601): host a new or saved colony, join a game found on the local
## network or by address, or open a colony for two on this screen. Multiplayer (#603): the same for invited Steam friends.
## Everything works with a gamepad, so an address can also be typed on a keypad.

## The player wants to host a new colony.
signal host_new_requested
## The player wants to host the colony saved in `slot`.
signal host_slot_chosen(slot: int)
## The player wants a new colony for two on this screen.
signal screen_new_requested
## The player wants to play the colony saved in `slot` with two on this screen.
signal screen_slot_chosen(slot: int)
## The player pressed Back on the first page.
signal closed
## Another page is up, with another size.
signal page_changed

const PAGE_MAIN := "main"
const PAGE_SAVES := "saves"
const PAGE_ADDRESS := "address"
const PAGE_JOINING := "joining"
const PAGE_SCREEN := "screen"
const COLUMN_GAP := UiSpace.L
const ROW_GAP := UiSpace.M
const BUTTON_WIDTH := 420.0
const LIST_HEIGHT := 228.0  # three games, then the list scrolls
const REFRESH_SECONDS := 0.5
const TEXT_SIZE := 16
const NOTE_WIDTH := 862.0  # the two columns and their gap
const KEYS: Array[String] = ["1", "2", "3", "4", "5", "6", "7", "8", "9", ".", "0", ":"]
const KEY_COLUMNS := 3
const KEY_SIZE := Vector2(88, 44)
const MAX_ADDRESS_LEN := 64
const MAX_PORT := 65535
const MS_PER_SECOND := 1000
const HOW_TO_JOIN := "To join a friend, stay on this screen and accept their invite in Steam."
const START_STEAM := "Steam is not running. Start it, then open Multiplayer again."

var beacon := LanBeacon.new()  # listens for games on this network
var page := ""
var reason := ""  # why the last join failed; "" when there is nothing to say
var host_new_button: NeonButton
var host_saved_button: NeonButton
var address_button: NeonButton
var screen_button: NeonButton
var screen_new_button: NeonButton  # on the Same screen page
var screen_saved_button: NeonButton
var address_input: LineEdit
var join_button: NeonButton
var cancel_button: NeonButton
var progress: Label  # on the joining page
var reason_label: Label
var game_buttons := {}  # "address:port" -> NeonButton of a game on the network
var _on_steam: bool  # Multiplayer, for Steam friends; else Co-op
var _game_list: VBoxContainer
var _empty_label: Label
var _from_page := PAGE_MAIN  # where the join started, to return to when it fails
var _saves_for_screen := false  # the saves page was opened from the Same screen page, not to host
var _joining_target := ""
var _join_started_ms := 0
var _refresh_left := 0.0


func _init(on_steam := false) -> void:
	_on_steam = on_steam


func _ready() -> void:
	add_theme_constant_override("separation", ROW_GAP)
	add_child(beacon)
	if not _on_steam:
		beacon.listen()
	var session := NetSession.of(get_tree())
	session.closed.connect(_on_join_failed)
	session.loading.connect(_on_loading)
	_show_main()


## Closing the panel gives up a join that is still waiting for the host.
func _exit_tree() -> void:
	if page == PAGE_JOINING:
		page = PAGE_MAIN
		NetSession.of(get_tree()).close()


func _process(delta: float) -> void:
	if page == PAGE_JOINING:
		var seconds := (Time.get_ticks_msec() - _join_started_ms) / MS_PER_SECOND
		progress.text = "Connecting to %s…  %d s" % [_joining_target, seconds]
	if _on_steam and SteamTransport.accepted_invite != 0 and page != PAGE_JOINING:
		_join_invite()
	_refresh_left -= delta
	if page == PAGE_MAIN and not _on_steam and _refresh_left <= 0.0:
		_refresh_left = REFRESH_SECONDS
		refresh_games()


## Steps back one page; false on the first page, which the main menu closes itself.
func back() -> bool:
	match page:
		PAGE_MAIN:
			return false
		PAGE_JOINING:
			_cancel_join()
		PAGE_SAVES when _saves_for_screen:
			_show_same_screen()
		_:
			reason = ""
			_show_main()
	return true


## "host", "host:port" or an IPv6 address, as {address, port}; {} when it is not one.
static func parse_address(text: String) -> Dictionary:
	var address := text.strip_edges()
	var port := NetSession.DEFAULT_PORT
	if address.count(":") == 1:  # more colons are an IPv6 address, which keeps the default port
		var port_text := address.get_slice(":", 1)
		address = address.get_slice(":", 0)
		if not port_text.is_valid_int():
			return {}
		port = port_text.to_int()
	if address.is_empty() or address.contains(" ") or port < 1 or port > MAX_PORT:
		return {}
	return {"address": address, "port": port}


## Starts joining and shows the progress; `_on_join_failed` or `_on_loading` ends it.
func join(address: String, port: int) -> void:
	_start_joining("%s:%d" % [address, port])
	if NetSession.of(get_tree()).join(address, port) != OK:
		_on_join_failed("Can't reach %s" % _joining_target)


## Joins the friend whose invite the player accepted in Steam.
func _join_invite() -> void:
	var lobby := SteamTransport.accepted_invite
	SteamTransport.accepted_invite = 0
	_start_joining("your Steam friend")
	NetSession.of(get_tree()).join_steam(lobby)


func _start_joining(target: String) -> void:
	_from_page = page
	_joining_target = target
	_join_started_ms = Time.get_ticks_msec()
	reason = ""
	_show_joining()


## Brings the network list up to date without taking the focus off a game that is still there.
func refresh_games() -> void:
	var seen := {}
	for game: Dictionary in beacon.games():
		var key := "%s:%d" % [game.address, game.port]
		seen[key] = true
		if not game_buttons.has(key):
			var button := _button("", "", join.bind(str(game.address), int(game.port)), _game_list)
			game_buttons[key] = button
		_describe(game_buttons[key], game)
	for key: String in game_buttons.keys():
		if not seen.has(key):
			var gone: NeonButton = game_buttons[key]
			game_buttons.erase(key)
			if gone.has_focus():
				address_button.grab_focus()
			gone.queue_free()
	_empty_label.visible = game_buttons.is_empty()


func _describe(button: NeonButton, game: Dictionary) -> void:
	button.text = "JOIN %s" % str(game.name).to_upper()
	button.subtitle = "%d of %d players  ·  %s  ·  %s" % [game.players, game.limit, game.version, game.address]
	button.tag = "FULL" if game.players >= game.limit else ""
	if not game.joinable:
		button.tag = "VERSION"  # still pressable: the host then says which versions differ
	button.queue_redraw()


func _begin_page(new_page: String) -> void:
	page = new_page
	for child in get_children():
		if child != beacon:
			remove_child(child)
			child.queue_free()
	game_buttons.clear()
	page_changed.emit()


func _show_main() -> void:
	_begin_page(PAGE_MAIN)
	if _on_steam:
		_show_steam()
	else:
		_show_coop()


func _show_steam() -> void:
	_add_reason(BUTTON_WIDTH)
	# Steam starts only here: with the test app id it shows the player in another game.
	var running := SteamTransport.start()
	_add_host_buttons(self)
	if not running:
		host_new_button.disabled = true
		host_saved_button.disabled = true
	var back_button := _button("BACK", "Back to the orbit", closed.emit, self)
	add_child(_note(HOW_TO_JOIN if running else START_STEAM, BUTTON_WIDTH))
	_focus_later(host_new_button if running else back_button)


func _show_coop() -> void:
	_add_reason()
	var columns := _columns()
	var left := _column(columns)
	_add_host_buttons(left)
	address_button = _button("JOIN BY ADDRESS", "Type the host's IP address", _show_address, left)
	screen_button = _button("SAME SCREEN", "Two players on this computer", _show_same_screen, left)
	_button("BACK", "Back to the orbit", closed.emit, left)
	var right := _column(columns)
	right.add_child(MenuTheme.label("GAMES ON YOUR NETWORK", TEXT_SIZE, MenuTheme.TEAL, 4))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(BUTTON_WIDTH, LIST_HEIGHT)
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll)
	_game_list = VBoxContainer.new()
	_game_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_game_list)
	_empty_label = _note("Looking for games…", BUTTON_WIDTH)
	_game_list.add_child(_empty_label)
	refresh_games()
	_focus_later(host_new_button)


func _add_host_buttons(parent: Control) -> void:
	host_new_button = _button("HOST NEW", "Land on a new world together", host_new_requested.emit, parent)
	host_saved_button = _button("HOST SAVED", "Open a saved colony to a friend", _show_saves.bind(false), parent)
	host_saved_button.disabled = not SaveSystem.has_any()


func _show_same_screen() -> void:
	_begin_page(PAGE_SCREEN)
	screen_new_button = _button("NEW COLONY", "Land on a new world together", screen_new_requested.emit, self)
	screen_saved_button = _button("SAVED COLONY", "Play a saved colony together", _show_saves.bind(true), self)
	screen_saved_button.disabled = not SaveSystem.has_any()
	_button("BACK", "Back to co-op", back, self)
	add_child(_note("Player 2 joins once you are in the colony: pick Join player 2 in the pause menu, or press %s on a free gamepad." % InputSetup.PAD_JOIN_TEXT, BUTTON_WIDTH))
	_focus_later(screen_new_button)


## The saved colonies, to play with two on this screen when `for_screen`, else to host online.
func _show_saves(for_screen: bool) -> void:
	_saves_for_screen = for_screen
	_begin_page(PAGE_SAVES)
	var list := SaveSlotList.new()
	list.setup(range(SaveSystem.AUTOSAVE, SaveSystem.SLOTS + 1), false)
	list.slot_chosen.connect(screen_slot_chosen.emit if for_screen else host_slot_chosen.emit)
	add_child(list)
	var before := "multiplayer" if _on_steam else "same screen" if for_screen else "co-op"
	_button("BACK", "Back to " + before, back, self)
	list.focus_first()


func _show_address() -> void:
	_begin_page(PAGE_ADDRESS)
	_add_reason()
	var columns := _columns()
	var left := _column(columns)
	address_input = LineEdit.new()
	address_input.name = "AddressInput"
	address_input.max_length = MAX_ADDRESS_LEN
	address_input.text = GameSettings.last_address
	address_input.placeholder_text = "192.168.1.20"
	address_input.custom_minimum_size = Vector2(KEY_SIZE.x * KEY_COLUMNS, KEY_SIZE.y)
	address_input.add_theme_stylebox_override("normal", Keypad.box(false))
	address_input.add_theme_stylebox_override("focus", Keypad.box(true))
	address_input.text_submitted.connect(func(_text: String) -> void: _join_typed())
	left.add_child(address_input)
	var grid := Keypad.new(KEYS + ([Keypad.ERASE_KEY, Keypad.CLEAR_KEY] as Array[String]), KEY_COLUMNS, KEY_SIZE)
	grid.key_pressed.connect(func(key: String) -> void:
		address_input.text = Keypad.typed(address_input.text, key, MAX_ADDRESS_LEN))
	left.add_child(grid)
	var right := _column(columns)
	join_button = _button("JOIN", "Connect to this address", _join_typed, right)
	_button("BACK", "Back to co-op", back, right)
	right.add_child(_note("Without a port it is %d. Over the internet, the host must forward that UDP port on their router." % NetSession.DEFAULT_PORT, BUTTON_WIDTH))
	_focus_later(join_button if address_input.text != "" else grid.get_child(0) as Control)


func _show_joining() -> void:
	_begin_page(PAGE_JOINING)
	progress = MenuTheme.label("Connecting to %s…" % _joining_target, TEXT_SIZE + 4, MenuTheme.TEXT, 1)
	add_child(progress)
	cancel_button = _button("CANCEL", "Stop trying", _cancel_join, self)
	_focus_later(cancel_button)


func _join_typed() -> void:
	var target := parse_address(address_input.text)
	if target.is_empty():
		reason = "Type the host's address, like 192.168.1.20"
		reason_label.text = reason
		reason_label.visible = true
		return
	GameSettings.last_address = address_input.text.strip_edges()
	GameSettings.save()
	join(target.address, target.port)


func _cancel_join() -> void:
	NetSession.of(get_tree()).close()
	_return_from_join()


func _on_join_failed(why: String) -> void:
	if page != PAGE_JOINING:
		return
	reason = why
	_return_from_join()


func _return_from_join() -> void:
	if _from_page == PAGE_ADDRESS:
		_show_address()
	else:
		_show_main()


## The host's run is coming: the load blocks for seconds and replaces the menu, so the screen that says so hangs on the
## root until the run is there. A connection lost on the way lands on the title screen, which then reopens this panel.
func _on_loading() -> void:
	if page != PAGE_JOINING:
		return
	page = PAGE_MAIN  # leaving the tree must not close the session now
	var session := NetSession.of(get_tree())
	var cover := Transition.cover(true)
	var label := MenuTheme.label("Loading the host's colony…", TEXT_SIZE + 8, MenuTheme.SUN, 3)
	Transition.place(label, Transition.PLANET_HEIGHT, cover.get_child(0) as Control)  # a join has no planet to play with
	get_tree().root.add_child(cover)
	var lost_on_the_way := func(_why: String) -> void:
		GameSession.reopen_multiplayer = true
		cover.queue_free()
	session.closed.connect(lost_on_the_way)
	session.joined.connect(cover.queue_free)
	# Once loaded, a later end of the session is not a failed join.
	cover.tree_exiting.connect(session.closed.disconnect.bind(lost_on_the_way))


func _add_reason(width := NOTE_WIDTH) -> void:
	reason_label = MenuTheme.label(reason, TEXT_SIZE + 2, MenuTheme.SUN, 1)
	reason_label.custom_minimum_size.x = width
	reason_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reason_label.visible = reason != ""
	add_child(reason_label)


func _columns() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", COLUMN_GAP)
	add_child(row)
	return row


func _column(row: HBoxContainer) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", ROW_GAP)
	row.add_child(column)
	return column


func _button(text: String, subtitle: String, action: Callable, parent: Control) -> NeonButton:
	var button := NeonButton.new(text)
	button.subtitle = subtitle
	button.custom_minimum_size.x = BUTTON_WIDTH
	button.badge_color = MenuTheme.BADGE_COLORS[parent.get_child_count() % MenuTheme.BADGE_COLORS.size()]
	button.pressed.connect(func() -> void: action.call())
	parent.add_child(button)
	return button


func _note(text: String, width: float) -> Label:
	var note := MenuTheme.label(text, TEXT_SIZE, MenuTheme.DIM, 1)
	note.custom_minimum_size.x = width
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return note


## Focuses a control next frame, if it is still on the panel by then (pages can change in between).
func _focus_later(control: Control) -> void:
	(func() -> void:
		if is_instance_valid(control) and control.is_inside_tree():
			control.grab_focus()).call_deferred()
