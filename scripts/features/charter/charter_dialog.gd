class_name CharterDialog
extends GlassPanel
## The charter choice (#936), built like EventDialog. It opens once a habitat stands and no charter is chosen, waits
## while anything else has the screen or a player is placing, and holds this machine's players still. "Decide later"
## (Esc, a pad's B) puts it off; the pause menu brings it back. A co-op client never sees it.

## This panel's row in the HUD: see PANEL_SHAPE in hud.gd.
const HUD_PANEL := {"name": "CharterDialog", "when": "start", "order": 1800, "anchor": Control.PRESET_CENTER,
	"at": Vector2(-WIDTH * 0.5, 0.0), "gets": {"event_dialog": "EventDialog"}, "first_player": "bind", "closes_on": "p1_cancel"}
const WIDTH := 500.0
const TITLE_SIZE := 22
const BODY_SIZE := 16
const NAME_SIZE := 19
const AFFECTS_SIZE := 15
const PERCENT_SIZE := 26
const GAP := UiSpace.M
const TITLE := "Choose your colony's charter"
const BODY := "Your first habitat stands. What will this colony be? The choice is permanent."
const LATER_TEXT := "Decide later"
const CHECK_SECONDS := 0.25  # between looks for a habitat
const CLICK_GUARD_MS := 600  # a click already on its way as the dialog opens must pick nothing

var event_dialog: EventDialog
var world: World
var buttons := {}  # charter id -> Button
var later_button: Button
var _since := CHECK_SECONDS
var _clicks_from := 0  # Time.get_ticks_msec() when the options start taking the mouse
var _holds_clock := false
var _return_speed := 1


func _init() -> void:
	super()
	theme = MenuTheme.make()
	custom_minimum_size = Vector2(WIDTH, 0)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	grow_vertical = Control.GROW_DIRECTION_BOTH
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", GAP)
	add_child(box)
	box.add_child(MenuTheme.title_row(TITLE, TITLE_SIZE))
	var body := MenuTheme.label(BODY, BODY_SIZE, MenuTheme.DIM, 1)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size.x = WIDTH - UiSpace.L * 2
	box.add_child(body)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", UiSpace.S)
	box.add_child(rows)
	for id: String in Charter.CHOICES:
		var tint: Color = MenuTheme.BADGE_COLORS[buttons.size() % MenuTheme.BADGE_COLORS.size()]
		var button := MenuTheme.row_button(_row_content(Charter.CHOICES[id], tint))
		button.pressed.connect(choose.bind(id))
		rows.add_child(button)
		buttons[id] = button
	later_button = MenuTheme.quiet_button(LATER_TEXT)
	later_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	later_button.pressed.connect(close)
	var foot := MarginContainer.new()
	foot.add_theme_constant_override("margin_top", UiSpace.S)
	foot.add_child(later_button)
	box.add_child(foot)


## A planet badge, the name over what it affects, and the bonus large on the right.
func _row_content(choice: Dictionary, tint: Color) -> HBoxContainer:
	var content := MenuTheme.stack(HBoxContainer.new(), UiSpace.MID) as HBoxContainer
	content.add_child(BadgeIcon.new(tint, MenuTheme.BADGE_RADIUS))
	var words := MenuTheme.stack(VBoxContainer.new(), UiSpace.TIGHT)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.add_child(MenuTheme.label(str(choice.name), NAME_SIZE, MenuTheme.TEXT, 3, 0.4))
	words.add_child(MenuTheme.label(str(choice.affects), AFFECTS_SIZE, MenuTheme.TEXT, 1))
	content.add_child(words)
	var percent := "+%d%%" % roundi((float(choice.rate) - 1.0) * 100.0)
	var bonus := MenuTheme.label(percent, PERCENT_SIZE, tint, 0, 0.6)
	bonus.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	content.add_child(bonus)
	return content


## Keeps the arrows, the D-pad and the stick on the dialog's own buttons.
func _ready() -> void:
	var order: Array = buttons.values() + [later_button]
	for i in order.size():
		var button: Control = order[i]
		var above := button.get_path_to(order[posmod(i - 1, order.size())])
		var below := button.get_path_to(order[(i + 1) % order.size()])
		button.focus_neighbor_top = above
		button.focus_previous = above
		button.focus_neighbor_bottom = below
		button.focus_next = below
		button.focus_neighbor_left = button.get_path_to(button)
		button.focus_neighbor_right = button.get_path_to(button)


static func of(hud: Node) -> CharterDialog:
	return hud.get_node("CharterDialog")


func bind(p_world: World, _player: Player) -> void:
	world = p_world


## Asks again after "Decide later".
func ask() -> void:
	world.charter.deferred = false
	_since = CHECK_SECONDS


func _process(delta: float) -> void:
	super(delta)
	if visible:
		if not world.charter.can_choose():  # a load took the habitat or brought a charter
			_hide()
			return
		_sync_clock_hold()  # a friend may join or leave while the host chooses
		if Time.get_ticks_msec() >= _clicks_from:
			_set_clickable(true)
		return
	_since += delta
	if world == null or _since < CHECK_SECONDS:
		return
	_since = 0.0
	if not world.charter.deferred and world.charter.can_choose() and _screen_is_free():
		_open()


func _screen_is_free() -> bool:
	var main := get_parent().get_parent()
	if main != null and main.get("tutorial") != null:  # the tutorial is never saved
		return false
	if GameSession.menu_open or GameSession.typing or GameSession.map_open or GameClock.is_asleep():
		return false
	if event_dialog != null and (event_dialog.is_open or event_dialog.covered):
		return false
	return get_tree().get_nodes_in_group("players").all(func(p: Player) -> bool:
		return p.remote or (p.screen == null and p.build_state == Player.BuildState.NONE))


## Focus starts on "Decide later": the key that placed the habitat must not pick a permanent charter when pressed again.
func _open() -> void:
	visible = true
	GameSession.menu_open = true
	InputSetup.set_menu_pad(true)
	_sync_clock_hold()
	_clicks_from = Time.get_ticks_msec() + CLICK_GUARD_MS
	_set_clickable(false)
	later_button.grab_focus.call_deferred()


func choose(id: String) -> void:
	if visible and world.charter.choose(id):
		Sfx.trigger("ui_click")
		_hide()


func close() -> void:
	if not visible:
		return
	world.charter.deferred = true
	_hide()


func _hide() -> void:
	visible = false
	GameSession.menu_open = false
	InputSetup.set_menu_pad(false)
	_sync_clock_hold()


## Stops time while the dialog is open offline, and puts the speed back when that no longer holds.
func _sync_clock_hold() -> void:
	var hold := visible and not GameClock.is_shared_online()
	if hold == _holds_clock:
		return
	_holds_clock = hold
	if hold:
		_return_speed = GameClock.speed_index
		GameClock.set_speed_index(0)
	else:
		GameClock.set_speed_index(_return_speed)


func _set_clickable(on: bool) -> void:
	for button: Button in buttons.values():
		button.mouse_filter = Control.MOUSE_FILTER_STOP if on else Control.MOUSE_FILTER_IGNORE


func _exit_tree() -> void:
	if visible:
		GameSession.menu_open = false
		InputSetup.set_menu_pad(false)
