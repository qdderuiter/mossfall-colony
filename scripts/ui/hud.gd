extends CanvasLayer
## Shows each player's inventory along the bottom edge, plus short messages.

const GEAR_BADGE_FONT := 11
const GEAR_EMPTY_ALPHA := 0.45  # tier badge of a slot with nothing upgraded
const SLOT_ICON_LIFT := 3.0  # px an inventory icon sits above centre, clear of the stack count
const TAG_PAD_X := 8.0  # px of pill on each side of a tag's text (see _tag_box)
const HEAD_M := 2.0  # height above the ground (m) where a settler's tag floats
const TAG_M := 1.5  # height (m) of a name tag above a deposit; trees get TREE_TAG_M
const TREE_TAG_M := 3.0
const TAG_FONT := 15
const STORY_FONT := 14
const STORY_WIDTH := 360.0  # px a hover story wraps at: two sentences take about three lines
const STORY_COLOR := Color(0.75, 0.85, 0.92)
const DEPOSIT_ICON_SIZE := Vector2(32.0, 32.0)  # px, square like every shared item icon
const DEPOSIT_ICON_GAP := 5.0
const TAG_COSTS_PER_ROW := 2  # cost items side by side in a ghost tag; more wrap, so the tag stays narrow
const TAG_ROW_GAP := 2.0  # px between the rows of a tag
const DRILL_BADGE_M := 2.4  # metres above a placed drill for its deposit badge
const DRILL_BADGE_RANGE_SQ := (18.0 * float(World.TILE)) * (18.0 * float(World.TILE))
const BIG_FONT := 38  # the centred "Signal sent" message
const BIG_SECONDS := 9.0
const STATUS_TAG_M := 3.0  # height (m) of a machine status tag
const STATUS_TAG_MARGIN := 120.0  # px past the screen edge where a status tag is still partly visible
const ZONE_TAG_MARGIN := 40.0  # zone tags stay this far inside the screen edge
const ZONE_PIN_TOP := 180.0  # a pinned vein name stays clear of the panels above...
const ZONE_PIN_BOTTOM := 30.0  # ...and the hotbar below
const ZONE_PIN_STEPS := 40
const HEAD_CLEAR := Vector2(44.0, 78.0)  # px box over a player's head and shoulders that tags keep clear of
const NAMES_CAP := 24  # most always-on name tags at once
const NAMES_RADIUS := 14.0  # cells round the first player that always-on names reach
const NAMES_REFRESH := 0.25  # s between scans of what is near (tags are re-projected every frame)
const NAMES_MIN_SCALE := 0.75  # the farthest tags are drawn this much smaller...
const NAMES_MIN_ALPHA := 0.45  # ...and this much fainter
const NAMES_ITEM_M := 0.4  # height (m) of the tag over a dropped item
const NAMES_RANK := {"building": 0, "deposit": 1, "tree": 2, "item": 3}  # lower is more important
const COST_PREFIX := "Cost:"  # starts the placing toast's line that lists the building's materials
const NEED_PREFIX := "Need "  # with NEED_JOIN, the shape of a shortage: "Need 2 more Iron plate"
const NEED_JOIN := " more "
const TAG_TEXT := Color(0.94, 0.98, 1.0)
const READ_MIN_SECONDS := 5.0  # a toast near the bottom stays at least this long...
const READ_SECONDS_PER_CHAR := 0.08  # ...and a longer text this long for each of its characters
const CRATE_SECONDS := 8.0  # the list of what a supply crate gave
const CRATE_OPENED := "Supply crate opened!"
const PUSH_AFTER_SECONDS := 3.0  # only when the stack is full may a newer message end one this old
const MESSAGES_MAX := 4  # message toasts stacked at once; further ones wait
const TOAST_FADE := 0.5
const TOAST_FONT := 16
const TOAST_LINE := 22.0
const TOAST_PAD := Vector2(14.0, 6.0)
const TOAST_GAP := float(UiSpace.S)  # px between stacked toasts
const BADGE_FONT := 13
const BADGE_TEXT := "{toggle_help} help   {toggle_log} log"
const BADGE_H := 26.0
const BADGE_MARGIN := float(UiSpace.M)
const BADGE_OUTLINE_ALPHA := 0.3
const HUD_GAP := float(UiSpace.S)  # px between stacked top-right HUD controls
const BADGE_Y := 16.0  # top of the help badge
const PAUSE_BANNER_Y := 136.0  # px from top edge; lower when the chapter title or the goal line reaches there
const PAUSE_BANNER_FONT := 16
const PAUSE_BANNER_HINT_FONT := 13
const PAUSE_TITLE_FONT := 38
const PAUSE_HINT_FONT := 17
const PAUSE_KEY_RADIUS := UiSpace.RADIUS_CONTROL
const PAUSE_CARD_AT := 0.19  # share of the screen height the pause card starts at
const PAUSE_SHADER := preload("res://scripts/ui/menu/pause_shade.gdshader")
const FORECAST_ICON_SCALE := 0.8  # the icons are drawn 22 px wide or more, for a slot of StatusBlock.FORECAST_SLOT_W
const FORECAST_HOVER_RADIUS := UiSpace.RADIUS_CONTROL
const SPEED_CHIP_FONT := 15
const SPEED_PULSE_SECONDS := 0.32
const SPEED_PULSE_SCALE := 0.18
const MIN_BAR_CLEARANCE := 84.0  # px above the screen bottom the bags always keep free
const TOAST_ROOM := 60.0  # px a paste toast needs over the bars, kept free of world tags
## The row a panel declares on its own script as `HUD_PANEL`, with the value of each field it may leave out.
const PANEL_SHAPE := {
	"name": "",  # the node name other code finds the panel by; in snake case also the HUD's typed field, if it has one (`StatusBlock` fills `status_block`); a new panel needs no field, its script can give a typed `static func of(hud)`
	"when": "",  # when the HUD builds it: "start" (with the HUD), "goals", "stats", or "player" (one for each, their number after the name)
	"order": 0,  # its place in the draw order: over the children of a lower `order`
	"anchor": Control.PRESET_TOP_LEFT,  # the screen corner or centre it hangs on...
	"at": Vector2.ZERO,  # ...and its top-left corner from there, in px
	"takes": "",  # its method called with what `when` waited for, before the panel enters the tree: the tracker, the stats or the player
	"gets": {},  # its own field -> the name of the HUD child that field is set to
	"sends": {},  # its own signal -> the HUD method that hears it, or "Child.method" for another child's
	"gives": [],  # where the HUD puts the panel: one of the HUD's fields, or "Child.field"; a list gets it added
	"each_player": "",  # its method called with every player, those already in and those that join
	"first_player": "",  # its method called with the first player's world and that player
	"toggle": "",  # the input action that opens and closes it, with its method `toggle()`
	"closes_on": "",  # the input action that closes it while it is visible, with its method `close()`: "p1_cancel", which is Esc and a pad's B
	"cancel_order": 0,  # with more panels open, that action closes only the one with the highest, or of equal ones the one on top; its `order` when left out
	"closes_in_menus": true,  # whether that action also closes it while someone types or a menu is open
	"yields_to_players": false,  # whether it stays open while that action ends something of a player's own
}
const ORDER_NOTICES := 300  # the pause banner, the Creative tag, the big message and the help screen: over the status block
const ORDER_CHIPS := 600  # the last-event, forecast and speed chips: over the recipe book, under the alert strip
const ORDER_META := &"hud_order"  # on each child `_place` added: its `order`
var players: Array[Player] = []
var _queued_tags: Array[Dictionary] = []  # {text, at, accent, scale, alpha}: world tags of this frame, laid out together
var painted_tags: Array[Dictionary] = []  # the queued tags that were drawn last, without the ones left out
var _near_names: Array[Dictionary] = []  # {text, pos, h, rank, dist, accent, cell, building}: what is near, rescanned every NAMES_REFRESH
var _near_age := 1.0e9
var menus: Array[BuildMenu] = []
var icons := ModelIcons.new()
var machine_tags := MachineTags.new()
var building_panels: Array[BuildingPanel] = []  # one per player, in player order
var _panel: Control  # redrawn on every frame: what follows the world and the pointer
var _bar_canvas: Control  # the inventory bars, under `_panel`; redrawn when `_bar_looks()` changes
var _drawn_bars := []  # `_bar_looks()` at the last redraw
var _badge_canvas: Control  # the help badge, over `_panel`; redrawn when its text changes
var _messages: Array[Dictionary] = []  # {text, items, age, seconds}, oldest first; only the first MESSAGES_MAX show
var _big_label: Label
var _big_time := 0.0
var _signal_shown := false
var status_block: StatusBlock
var pause_banner: PanelContainer
var pause_backdrop: ColorRect  # grays the world, under the rest of the HUD, while the game is paused
var pause_card: GlassPanel  # "GAME PAUSED" and the key that resumes, over the world tags and under dialogs and windows
var _pause_key: Label
var creative_label: Label
var _pause_label: Label
var _pause_hint: Label
var _info_target: Array[Building] = []  # per player: the building whose status toast is up
var _info_time: Array[float] = []
var _info_seconds: Array[float] = []  # how long that status toast lasts in all
var _info_text: Array[String] = []
var _help: HelpPanel
var _badge_text := ""  # as last laid out: a rebind changes the badge's width
var goal_overlay: GoalOverlay
var goal_marker: GoalMarker  # its tag wins over a status tag it meets
var tutorial_panel: TutorialPanel  # in the goal line's place, only during the tutorial
var event_dialog: EventDialog
var _event_chip: Button
var _forecast_chip: Button
var _forecast_days: Array[Dictionary] = []
var _forecast_for := []  # what `_forecast_days` was worked out from
var speed_chip: PanelContainer
var _speed_label: Label
var _speed_pulse_t := 0.0
var colony_log: ColonyLog
var mailbox_dialog: MailboxDialog
var trade_dialog: TradeDialog
var settler_card: SettlerCard
var name_dialog: NameDialog
var work_panel: WorkPanel
var deposit_list: DepositList
var pin_vein_name := false  # the zone lesson: a vein is named even with none in view
var pinned_panel: PinnedRecipesPanel
var alert_strip: AlertStrip
var stats_panel: StatsPanel
var minimap: Minimap
var world_map: WorldMap
var recipe_book: RecipeBook
var hotbar: QuickHotbar
var bars: Array[InventoryBar] = []  # one per player, in player order
var _bar_clearance := MIN_BAR_CLEARANCE  # px above the screen bottom that clears the bars and the hotbar
var juice: Juice
var sfx: Sfx
var fishing_hud: FishingHud
var status_lamps: StatusLamps  # set by main; world tags keep clear of its lamps
var panel_roots: PackedStringArray = ["res://scripts/ui", "res://scripts/features"]  # where the HUD finds its panels; a test adds a folder of its own before the HUD enters the tree
var _rows := {}  # panel script -> its row with every field of PANEL_SHAPE, in draw order once the HUD is ready
var _panels: Array[Control] = []  # the panels built so far
var _toggles := {}  # each panel with a `toggle` -> that input action
var _closers: Array[Control] = []  # the panels with a `closes_on`, the highest `cancel_order` first


## Lists `script`, a panel with a `HUD_PANEL` row, for this HUD to build. Call it before the HUD enters the tree.
func add_panel(script: Script) -> void:
	var row: Dictionary = script.get_script_constant_map().HUD_PANEL
	assert(PANEL_SHAPE.has_all(row.keys()), "%s: HUD_PANEL has a field PANEL_SHAPE does not know" % script.resource_path)
	_rows[script] = PANEL_SHAPE.merged({"cancel_order": row.get("order", PANEL_SHAPE.order)}, true).merged(row, true)


## Lists every panel below `panel_roots` and puts the list in draw order. Panels of one `order` keep the order of their
## paths, after those `add_panel` got.
func _find_panels() -> void:
	for script in DeclaredScripts.with_constant(&"HUD_PANEL", panel_roots):
		add_panel(script)
	var places: Array[Array] = []
	for script: Script in _rows:
		places.append([_rows[script].order, places.size(), script])
	places.sort()
	var sorted := {}
	for place in places:
		sorted[place[2]] = _rows[place[2]]
	_rows = sorted


## The help screen as plain text, with player 1's keys.
func help_text() -> String:
	return HelpPanel.text()


func badge_text() -> String:
	return InputSetup.with_keys(BADGE_TEXT)


## Keeps the help panel and the badge naming the keys bound now.
func _update_key_texts() -> void:
	if _help.visible:
		_help.refresh()
	var text := badge_text()
	if text == _badge_text:
		return
	_badge_text = text
	_badge_canvas.queue_redraw()
	_place_event_chip()


func _ready() -> void:
	GameSettings.apply_ui_scale(get_viewport())
	icons.name = "ModelIcons"
	add_child(icons)
	icons.request_all()  # rendered a few per frame in the background, ready before the first B
	for goal: Dictionary in Goals.GOALS:  # the goal line also draws home tiers and the spire, which are no menu cards
		for id in Goals.buildings_of(goal):
			icons.request(id)
	_build_pause_backdrop()  # first, so the HUD draws over it
	_bar_canvas = _add_canvas(_draw_bars)
	_panel = _add_canvas(_draw_panel)
	add_child(machine_tags)
	_badge_canvas = _add_canvas(_draw_help_badge)
	_build_pause_card()
	_build_pause_banner()
	_build_creative_label()
	_big_label = Label.new()
	_big_label.set_anchors_preset(Control.PRESET_CENTER)
	_big_label.position = Vector2(-500, -120)
	_big_label.size = Vector2(1000, 60)
	_big_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_big_label.add_theme_font_size_override("font_size", BIG_FONT)
	_big_label.add_theme_color_override("font_color", Color(1.0, 0.93, 0.7))
	_big_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_big_label.add_theme_constant_override("outline_size", 8)
	_big_label.modulate.a = 0.0
	_place(_big_label, ORDER_NOTICES)
	# Instructions stay hidden; a small hint tells how to open them.
	_help = HelpPanel.new()
	_help.visible = false
	_place(_help, ORDER_NOTICES)
	_build_weather_chips()
	_find_panels()
	_build_panels("start")
	_update_key_texts()


## Adds `node` at `order` in the draw order: over the children placed at that `order` or a lower one, under the rest.
## A child added without an order keeps the place it was added at.
func _place(node: Node, order: int) -> void:
	node.set_meta(ORDER_META, order)
	add_child(node)
	for child in get_children():
		if int(child.get_meta(ORDER_META, order)) > order:
			move_child(node, child.get_index())
			return


## Builds the listed panels whose row says `when`, which waited for `what`, then links them as their rows say.
func _build_panels(when: String, what: Object = null) -> void:
	var built: Array[Control] = []
	for script: Script in _rows:
		var row: Dictionary = _rows[script]
		if row.when != when:
			continue
		var panel: Control = script.new()
		var anchor: Control.LayoutPreset = row.anchor
		var order: int = row.order
		panel.name = "%s%d" % [row.name, (what as Player).player_index] if when == "player" else str(row.name)
		panel.set_anchors_preset(anchor)
		panel.position = row.at
		if row.takes != "":
			panel.call(str(row.takes), what)
		_place(panel, order)
		set(str(row.name).to_snake_case(), panel)
		built.append(panel)
	for panel in built:  # once all are in the tree, so a row can name a panel listed after its own
		var row: Dictionary = _rows[panel.get_script()]
		for field: String in row.gets:
			panel.set(field, get_node(str(row.gets[field])))
		for sent: String in row.sends:
			var to: String = row.sends[sent]
			panel.connect(sent, Callable(_owner_of(to), to.get_slice(".", 1)))
		for to: String in row.gives:
			var holder := _owner_of(to)
			var field := to.get_slice(".", 1)
			var held: Variant = holder.get(field)
			if held is Array:
				(held as Array).append(panel)
			else:
				holder.set(field, panel)
	for p in players:  # who joined before these panels were built
		_call_panels(built, "each_player", [p])
	if not players.is_empty() and players[0].world != null:
		_call_panels(built, "first_player", [players[0].world, players[0]])
	_panels.append_array(built)
	for panel in built:
		var row: Dictionary = _rows[panel.get_script()]
		if row.toggle != "":
			_toggles[panel] = row.toggle
		if row.closes_on != "":
			_closers.append(panel)
	_closers.sort_custom(_closes_before)


## Whether a cancel closes `a` before `b`: by `cancel_order`, and at the same one the panel drawn on top.
func _closes_before(a: Control, b: Control) -> bool:
	var at_a: int = _rows[a.get_script()].cancel_order
	var at_b: int = _rows[b.get_script()].cancel_order
	return at_a > at_b if at_a != at_b else a.get_index() > b.get_index()


## Who has the member a row names: the HUD for "member", its child for "Child.member".
func _owner_of(member: String) -> Node:
	return get_node(member.get_slice(".", 0)) if "." in member else self


## Calls, on each of `panels` whose row names a method under `field`, that method with `args`.
func _call_panels(panels: Array[Control], field: String, args: Array) -> void:
	for panel in panels:
		var method: String = _rows[panel.get_script()][field]
		if method != "":
			panel.callv(method, args)


## A full-screen control that `draw` paints and the mouse passes through.
func _add_canvas(draw: Callable) -> Control:
	var canvas := Control.new()
	canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.draw.connect(draw)
	get_viewport().size_changed.connect(canvas.queue_redraw)  # text is rasterised for the new UI scale
	add_child(canvas)
	return canvas


## Toggles the settler card for `s` (used or clicked); requesting the shown settler closes it, another swaps it (#443).
func show_settler(s: Settler) -> void:
	if settler_card.visible and settler_card.settler == s:
		settler_card.close()
	else:
		settler_card.open(s)


func _on_card_accepted() -> void:
	var world := players[0].world if not players.is_empty() else null
	if world != null and world.requests != null:
		world.requests.ask(Requests.Act.ACCEPT_VISITOR)
		settler_card.close()
	elif world != null and world.colony.accept_visitor():
		show_message(settler_card.settler.settler_name + " moves in")
		settler_card.close()
	else:
		show_message(Colony.NO_BED)


func _on_card_waited() -> void:
	var world := players[0].world if not players.is_empty() else null
	if world != null and world.requests != null:
		world.requests.ask(Requests.Act.WAIT_VISITOR)
		settler_card.close()
		return
	if world != null:
		world.colony.wait_visitor()
	show_message(settler_card.settler.settler_name + " will wait in the yard")
	settler_card.close()


## Toasts for arrivals: "Mira arrives" and, after a day of waiting, "Mira is still waiting".
func _on_visitor_arrived(s: Settler) -> void:
	show_message("%s arrives. Use them to answer" % s.settler_name)
	GameClock.request_auto_pause(GameSettings.AUTO_PAUSE_ARRIVAL, "arrival:%s" % s.settler_name, "%s arrived" % s.settler_name)


func _on_visitor_asked(s: Settler) -> void:
	show_message("%s is still waiting for a bed" % s.settler_name)


## Text shown on the event-pause banner ("" when hidden).
func pause_banner_text() -> String:
	if pause_banner == null or not pause_banner.visible or _pause_label == null:
		return ""
	return _pause_label.text


func _build_pause_backdrop() -> void:
	pause_backdrop = ColorRect.new()
	pause_backdrop.name = "PauseBackdrop"
	pause_backdrop.visible = false
	pause_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shade := ShaderMaterial.new()
	shade.shader = PAUSE_SHADER
	shade.set_shader_parameter("centre_shade", MenuTheme.PAUSE_SHADE_CENTRE)
	shade.set_shader_parameter("edge_shade", MenuTheme.PAUSE_SHADE_EDGE)
	pause_backdrop.material = shade
	add_child(pause_backdrop)


func _build_pause_card() -> void:
	pause_card = GlassPanel.new()
	pause_card.name = "PauseCard"
	pause_card.visible = false
	pause_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var margins := StyleBoxEmpty.new()  # GlassPanel paints the panel itself
	margins.set_content_margin_all(UiSpace.L)
	margins.content_margin_left = UiSpace.L * 2
	margins.content_margin_right = UiSpace.L * 2
	pause_card.add_theme_stylebox_override("panel", margins)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", UiSpace.S)
	pause_card.add_child(rows)
	var title := MenuTheme.title_row("GAME PAUSED", PAUSE_TITLE_FONT, MenuTheme.SUN, MenuTheme.BADGE_RADIUS)
	title.alignment = BoxContainer.ALIGNMENT_CENTER
	rows.add_child(title)
	var hint := HBoxContainer.new()
	hint.alignment = BoxContainer.ALIGNMENT_CENTER
	hint.add_theme_constant_override("separation", UiSpace.S)
	rows.add_child(hint)
	hint.add_child(MenuTheme.label("Press", PAUSE_HINT_FONT, MenuTheme.DIM))
	_pause_key = MenuTheme.label("", PAUSE_HINT_FONT, MenuTheme.SUN, 2, 0.6)
	var cap := StyleBoxFlat.new()
	cap.draw_center = false
	cap.border_color = Color(MenuTheme.SUN, 0.65)
	cap.set_border_width_all(1)
	cap.border_width_bottom = 3
	cap.set_corner_radius_all(PAUSE_KEY_RADIUS)
	cap.content_margin_left = UiSpace.S
	cap.content_margin_right = UiSpace.S
	_pause_key.add_theme_stylebox_override("normal", cap)
	hint.add_child(_pause_key)
	hint.add_child(MenuTheme.label("to resume", PAUSE_HINT_FONT, MenuTheme.DIM))
	for row: Control in [rows, title, hint]:
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(pause_card, ORDER_NOTICES)


## Centres the pause card, below the goal line and the event banner when they reach that far down.
func _place_pause_card() -> void:
	_pause_key.text = InputSetup.key_name("game_pause")
	var sz: Vector2 = pause_card.get_combined_minimum_size()
	pause_card.size = sz
	var view: Vector2 = _panel.get_viewport_rect().size
	var top := maxf(view.y * PAUSE_CARD_AT, _below_goal((view.x - sz.x) * 0.5, sz.x))
	if pause_banner.visible:
		top = maxf(top, pause_banner.position.y + pause_banner.size.y + UiSpace.M)
	pause_card.position = Vector2((view.x - sz.x) * 0.5, top)


func _build_pause_banner() -> void:
	pause_banner = PanelContainer.new()
	pause_banner.name = "PauseBanner"
	pause_banner.visible = false
	pause_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: StyleBoxFlat = _glass(UiSpace.RADIUS_HUD, 0.9, Color(MenuTheme.SUN, 0.65))
	style.content_margin_left = UiSpace.M
	style.content_margin_right = UiSpace.M
	style.content_margin_top = UiSpace.S
	style.content_margin_bottom = UiSpace.S
	pause_banner.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", UiSpace.M)
	pause_banner.add_child(row)
	_pause_label = Label.new()
	_pause_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_label.add_theme_font_size_override("font_size", PAUSE_BANNER_FONT)
	_pause_label.add_theme_color_override("font_color", MenuTheme.SUN)
	row.add_child(_pause_label)
	_pause_hint = Label.new()
	_pause_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_hint.text = "Space to resume"
	_pause_hint.add_theme_font_size_override("font_size", PAUSE_BANNER_HINT_FONT)
	_pause_hint.add_theme_color_override("font_color", Color(MenuTheme.TEXT, 0.78))
	row.add_child(_pause_hint)
	_place(pause_banner, ORDER_NOTICES)


func _update_pause_banner() -> void:
	if pause_banner == null:
		return
	pause_backdrop.visible = GameClock.is_paused() and not GameSession.menu_open
	pause_card.visible = pause_backdrop.visible
	var by_player := GameClock.is_paused() and not GameClock.paused_by.is_empty()
	var show_banner: bool = (GameClock.is_event_paused() or by_player) and not GameSession.menu_open
	pause_banner.visible = show_banner
	if show_banner:
		_place_pause_banner()
	if pause_card.visible:
		_place_pause_card()


func _place_pause_banner() -> void:
	_pause_label.text = "Paused: %s" % GameClock.pause_reason if GameClock.is_event_paused() else "Paused by %s" % GameClock.paused_by
	var sz: Vector2 = pause_banner.get_combined_minimum_size()
	pause_banner.size = sz
	var view: Vector2 = _panel.get_viewport_rect().size
	pause_banner.position = Vector2((view.x - sz.x) * 0.5, maxf(PAUSE_BANNER_Y, _below_goal((view.x - sz.x) * 0.5, sz.x)))


## The first free y for something centred at `x`, `width` wide: clear of the goal line, or of the tutorial's lesson
## panel that takes its place, and of the chapter title.
func _below_goal(x: float, width: float) -> float:
	var end := goal_overlay.clear_y(x, x + width) if goal_overlay != null else 0.0
	if tutorial_panel != null and x < tutorial_panel.position.x + tutorial_panel.size.x:
		end = maxf(end, tutorial_panel.position.y + tutorial_panel.size.y)
	return end + HUD_GAP


## The "Creative" tag, left of the help badge.
func _build_creative_label() -> void:
	creative_label = _outlined_label()
	creative_label.text = "Creative"
	creative_label.add_theme_stylebox_override("normal", _glass(UiSpace.RADIUS_HUD, 0.75, MenuTheme.SUN))
	creative_label.visible = false
	_place(creative_label, ORDER_NOTICES)


## Compact weather event icon button under the help badge; clicking reopens the last EventDialog (#442).
func _build_weather_chips() -> void:
	_event_chip = Button.new()
	_event_chip.name = "LastEventChip"
	_event_chip.text = "●"
	_event_chip.visible = false
	_event_chip.focus_mode = Control.FOCUS_NONE
	_style_event_chip()
	_event_chip.pressed.connect(func() -> void: event_dialog.reopen_last())
	_place(_event_chip, ORDER_CHIPS)
	_forecast_chip = Button.new()
	_forecast_chip.name = "WeatherForecastChip"
	_forecast_chip.focus_mode = Control.FOCUS_NONE
	_forecast_chip.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	_forecast_chip.add_theme_stylebox_override("hover", _glass(FORECAST_HOVER_RADIUS, 0.4))
	_forecast_chip.add_theme_stylebox_override("pressed", _glass(FORECAST_HOVER_RADIUS, 0.7))
	_forecast_chip.pressed.connect(func() -> void:
		if not players.is_empty():
			players[0].log_open = true
	)
	_forecast_chip.draw.connect(_draw_forecast_chip)
	_place(_forecast_chip, ORDER_CHIPS)
	_build_speed_chip()
	if not GameClock.speed_changed.is_connected(_on_speed_changed):
		GameClock.speed_changed.connect(_on_speed_changed)


func _exit_tree() -> void:
	if GameClock != null and GameClock.speed_changed.is_connected(_on_speed_changed):
		GameClock.speed_changed.disconnect(_on_speed_changed)


## Makes the last-event chip a twin of the "H help  L log" badge, directly under it.
func _style_event_chip() -> void:
	_event_chip.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		_event_chip.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	_event_chip.add_theme_font_override("font", MenuTheme.font(1, 0.2))
	_event_chip.add_theme_font_size_override("font_size", BADGE_FONT)
	for color: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		_event_chip.add_theme_color_override(color, MenuTheme.TEXT)
	var frame := Control.new()
	frame.show_behind_parent = true  # under the chip's icon
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.draw.connect(func() -> void:
		_draw_badge_frame(frame, Rect2(Vector2.ZERO, frame.size), 0.6 if _event_chip.is_hovered() else BADGE_OUTLINE_ALPHA)
	)
	_event_chip.mouse_entered.connect(frame.queue_redraw)
	_event_chip.mouse_exited.connect(frame.queue_redraw)
	_event_chip.add_child(frame)


func _place_event_chip() -> void:
	# A zero-width view gives offsets relative to the top-right anchor.
	var badge := log_badge_rect(0.0)
	_event_chip.offset_left = badge.position.x
	_event_chip.offset_right = badge.end.x
	_event_chip.offset_top = badge.end.y + HUD_GAP
	_event_chip.offset_bottom = badge.end.y + HUD_GAP + badge.size.y


## Current label text shown on the speed chip (e.g. "1x", "2x", "3x", "0x").
func speed_chip_text() -> String:
	return _speed_label.text if _speed_label != null else ""


func _build_speed_chip() -> void:
	speed_chip = PanelContainer.new()
	speed_chip.name = "SpeedChip"
	speed_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	speed_chip.add_theme_stylebox_override("panel", StyleBoxEmpty.new())  # it sits on the status block
	_speed_label = Label.new()
	_speed_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_speed_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_speed_label.add_theme_font_size_override("font_size", SPEED_CHIP_FONT)
	speed_chip.add_child(_speed_label)
	_place(speed_chip, ORDER_CHIPS)
	_apply_speed_chip_visual()


func _on_speed_changed(_new_index: int) -> void:
	_apply_speed_chip_visual()
	_speed_pulse_t = SPEED_PULSE_SECONDS


func _apply_speed_chip_visual() -> void:
	if speed_chip == null or _speed_label == null:
		return
	var sp := roundi(GameClock.speed())
	_speed_label.text = "%dx" % sp
	var col: Color = MenuTheme.TEXT
	if sp == 0:
		col = MenuTheme.CORAL
	elif sp == 2:
		col = MenuTheme.TEAL
	elif sp >= 3:
		col = MenuTheme.SUN
	_speed_label.add_theme_color_override("font_color", col)


func _update_speed_chip(delta: float) -> void:
	if speed_chip == null:
		return
	var expected := "%dx" % roundi(GameClock.speed())
	if _speed_label.text != expected:
		_apply_speed_chip_visual()
	if _speed_pulse_t > 0.0:
		_speed_pulse_t = maxf(0.0, _speed_pulse_t - delta)
		var k := 1.0 - _speed_pulse_t / SPEED_PULSE_SECONDS
		var s := 1.0 + sin(k * PI) * SPEED_PULSE_SCALE
		speed_chip.pivot_offset = speed_chip.size * 0.5
		speed_chip.scale = Vector2(s, s)
	else:
		speed_chip.scale = Vector2.ONE


func _update_weather() -> void:
	if not GameSession.menu_open and not GameClock.is_asleep() and event_dialog != null and not event_dialog.covered:  # its popups pause
		if not players.is_empty() and players[0].world != null:
			event_dialog.shown_keys = players[0].world.weather_dialog_seen
		for ev: Dictionary in Weather.dialog_events(Weather.world_seed, GameClock.absolute_hours()):
			if str(ev.get("id", "")) == "dust_storm" and str(ev.get("phase", "")) == "warn":
				GameClock.request_auto_pause(GameSettings.AUTO_PAUSE_STORM, str(ev.get("key", "")), str(ev.get("title", "Storm warning")))
			event_dialog.enqueue(ev)
	if _event_chip != null:
		_event_chip.visible = event_dialog != null and not event_dialog.last_event.is_empty()
		if _event_chip.visible:
			_event_chip.text = str(event_dialog.last_event.get("icon", "●"))
			_event_chip.tooltip_text = str(event_dialog.last_event.get("title", "Last event"))
	_update_forecast()
	_place_on(_forecast_chip, status_block.forecast_rect())
	_place_on(speed_chip, status_block.speed_rect())


## The forecast chip's days and hover text, worked out again only when something they depend on changed.
func _update_forecast() -> void:
	var inputs := [GameClock.day_number(), Weather.world_seed, GameSettings.seasons, Weather.storm_slows(), Weather.called]
	if inputs == _forecast_for:
		return
	_forecast_for = inputs
	_forecast_days = Weather.forecast(GameClock.day_number(), StatusBlock.FORECAST_DAYS)
	var tips: Array[String] = []
	for entry in _forecast_days:
		tips.append(Weather.forecast_tooltip(entry))
	_forecast_chip.tooltip_text = "\n".join(tips)
	_forecast_chip.queue_redraw()


func _place_on(control: Control, slot: Rect2) -> void:
	control.position = slot.position
	control.size = slot.size


func _draw_forecast_chip() -> void:
	var slots: int = maxi(1, _forecast_days.size())
	for i in range(slots):
		var entry: Dictionary = _forecast_days[i] if i < _forecast_days.size() else {}
		var id := str(entry.get("primary_id", ""))
		var c := Vector2.ZERO  # the icon is drawn round the origin, which the transform puts in its slot
		var at := Vector2((i + 0.5) * StatusBlock.FORECAST_SLOT_W, _forecast_chip.size.y * 0.5)
		_forecast_chip.draw_set_transform(at, 0.0, Vector2.ONE * FORECAST_ICON_SCALE)
		match id:
			"dust_storm":
				_forecast_chip.draw_circle(c, 8.0, Color(0.86, 0.52, 0.24))
				_forecast_chip.draw_line(c + Vector2(-9, 3), c + Vector2(9, 3), Color(0.98, 0.78, 0.52), 2.0)
			"rain":
				_forecast_chip.draw_circle(c + Vector2(0, -3), 7.0, Color(0.62, 0.74, 0.88))
				_forecast_chip.draw_line(c + Vector2(-4, 5), c + Vector2(-6, 9), Color(0.55, 0.82, 1.0), 2.0)
				_forecast_chip.draw_line(c + Vector2(2, 5), c + Vector2(0, 9), Color(0.55, 0.82, 1.0), 2.0)
			"aurora":
				_forecast_chip.draw_arc(c + Vector2(0, 4), 9.0, PI, TAU, 12, Color(0.42, 0.96, 0.76), 2.5)
			"meteor_shower":
				_forecast_chip.draw_line(c + Vector2(-7, -7), c + Vector2(6, 6), Color(1.0, 0.85, 0.55), 2.5)
				_forecast_chip.draw_circle(c + Vector2(6, 6), 3.0, Color(1.0, 0.96, 0.8))
			"supply_drop":
				_forecast_chip.draw_arc(c + Vector2(0, 1), 8.0, PI, TAU, 12, Color(1.0, 0.62, 0.28), 3.0)
				_forecast_chip.draw_rect(Rect2(c + Vector2(-3.5, 4), Vector2(7, 6)), Color(0.94, 0.95, 0.92))
			"comet":
				_forecast_chip.draw_line(c + Vector2(-9, -7), c + Vector2(3, 3), Color(0.55, 0.85, 1.0, 0.8), 3.0)
				_forecast_chip.draw_circle(c + Vector2(4, 4), 4.5, Color(0.86, 0.97, 1.0))
			"eclipse":
				_forecast_chip.draw_circle(c, 8.0, Color(1.0, 0.82, 0.38))
				_forecast_chip.draw_circle(c + Vector2(3, -2), 6.5, Color(0.12, 0.14, 0.24))
			"star_rain":
				for offset: Vector2 in [Vector2(-5, -5), Vector2(4, -2), Vector2(-2, 5)]:
					_forecast_chip.draw_line(c + offset + Vector2(-4, -3), c + offset, Color(0.8, 0.86, 1.0, 0.7), 1.5)
					_forecast_chip.draw_circle(c + offset, 2.0, Color(1.0, 0.98, 0.86))
			"jungle_bloom":
				_forecast_chip.draw_circle(c, 8.0, Color(0.48, 0.88, 0.45))
			"fog":
				_forecast_chip.draw_line(c + Vector2(-8, -3), c + Vector2(8, -3), Color(0.88, 0.92, 0.96), 2.0)
				_forecast_chip.draw_line(c + Vector2(-6, 2), c + Vector2(6, 2), Color(0.76, 0.82, 0.88), 2.0)
			_:
				# Sun icon for clear sky / no event within 3 days.
				_forecast_chip.draw_circle(c, 6.0, Color(1.0, 0.86, 0.36))
				for r in range(8):
					var ang := r * TAU / 8.0
					_forecast_chip.draw_line(c + Vector2.from_angle(ang) * 8.0, c + Vector2.from_angle(ang) * 11.0, Color(1.0, 0.9, 0.45), 1.5)


## Connects the colony log: the goal line, the toasts and the L panel (player 1 must exist).
func set_goals(tracker: GoalTracker) -> void:
	_build_panels("goals", tracker)
	goal_overlay.help_panel = _help
	tracker.goal_done.connect(_on_goal_done)
	tracker.medal_earned.connect(_on_medal_earned)
	tracker.storm_failed.connect(show_message)
	tracker.world.colony.milestones.reached.connect(_on_milestone_reached)


## Connects the statistics panel (the G panel).
func set_stats(stats: Stats) -> void:
	_build_panels("stats", stats)


func _on_goal_done(g: Dictionary, _reward: Dictionary) -> void:
	Sfx.trigger("goal_chime")
	var gid := str(g.get("id", ""))
	var gtitle := str(g.get("title", g.get("name", gid)))
	GameClock.request_auto_pause(GameSettings.AUTO_PAUSE_GOAL, "goal:%s" % gid, "Goal complete: %s" % InputSetup.with_keys(gtitle))
	if g.id == "send_signal":  # the last goal: the signal's big message
		show_big(SignalSpire.MESSAGE)


func _on_medal_earned(_m: Dictionary) -> void:
	Sfx.trigger("goal_chime")


func _on_milestone_reached(stage: Dictionary) -> void:
	Sfx.trigger("goal_chime")
	goal_overlay.show_toast(Milestones.announcement(stage))


func _connect_colony(colony: Colony) -> void:
	colony.visitor_arrived.connect(_on_visitor_arrived)
	colony.visitor_asked.connect(_on_visitor_asked)
	colony.deposit_marked.connect(func(s: Settler, cell: Vector2i) -> void:
		show_message("%s marked %s" % [s.settler_name, DepositList.mark_text(colony.world, cell)]))
	colony.world.meteor_landed.connect(func(cell: Vector2i) -> void:
		show_message("Meteor impact %s of the crash pod" % DepositList.bearing_text(colony.world, cell)))
	colony.world.sky_drops.announced.connect(show_message)
	colony.world.sky_drops.crate_opened.connect(show_crate)


func _unhandled_input(event: InputEvent) -> void:
	var closing := _closed_by(event)
	if closing != null:
		closing.call("close")
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and not players.is_empty() and players[0].world != null:
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			var world: World = players[0].world
			var s := world.colony.settler_at(CameraRig.mouse_cell(cam, world, event.position, players[0].global_position))
			if s != null:
				show_settler(s)
	if GameSession.typing:
		return
	if not GameSession.menu_open:
		for panel: Control in _toggles:
			if event.is_action_pressed(_toggles[panel]):
				panel.call("toggle")
				get_viewport().set_input_as_handled()
	if event.is_action_pressed("toggle_help"):
		_help.visible = not _help.visible
		_update_key_texts()
	if event.is_action_pressed("toggle_names"):
		GameSettings.always_names = not GameSettings.always_names
		GameSettings.save()
		_near_age = 1.0e9
		show_message("Names always shown" if GameSettings.always_names else "Names shown on hover")
	if event.is_action_pressed("toggle_bottlenecks") and status_lamps != null:
		status_lamps.bottlenecks = not status_lamps.bottlenecks
		show_message("Bottleneck view on" if status_lamps.bottlenecks else "Bottleneck view off")


## The open panels that a cancel closes, the one it closes first in front.
func cancellable_panels() -> Array[Control]:
	return _closers.filter(func(panel: Control) -> bool: return panel.visible)


## The panel `event` closes, or null.
func _closed_by(event: InputEvent) -> Control:
	var in_menu := GameSession.typing or GameSession.menu_open
	for panel in _closers:
		if panel.visible:
			var row: Dictionary = _rows[panel.get_script()]
			if (row.closes_in_menus or not in_menu) and event.is_action_pressed(row.closes_on) \
					and not (row.yields_to_players and _player_cancels()):
				return panel
	return null


func _player_cancels() -> bool:
	return get_tree().get_nodes_in_group("players").any(func(p: Player) -> bool: return p.has_own_cancel())


func _outlined_label() -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", 17)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	label.add_theme_constant_override("outline_size", 5)
	return label


func add_player(p: Player) -> void:
	_build_panels("player", p)  # before `p` is in `players`, or their own panels would hear of them twice
	players.append(p)
	p.message.connect(show_message)
	p.settler_card_requested.connect(show_settler)
	_call_panels(_panels, "each_player", [p])
	if players.size() == 1 and p.world != null:
		_connect_colony(p.world.colony)
		_call_panels(_panels, "first_player", [p.world, p])
		sfx = Sfx.new()
		sfx.name = "Sfx"
		sfx.world = p.world
		sfx.listener = p
		add_child(sfx)
		p.world.building_placed.connect(func(_b: Building) -> void: sfx.play_sound("build_place"))
		p.world.building_removed.connect(func(b: Building) -> void:
			if not (b is Rover and (b as Rover).boarding):
				sfx.play_sound("build_remove"))
	_info_target.append(null)
	_info_time.append(0.0)
	_info_seconds.append(0.0)
	_info_text.append("")


## Seconds a toast with `text` stays up.
static func read_seconds(text: String) -> float:
	return maxf(READ_MIN_SECONDS, text.length() * READ_SECONDS_PER_CHAR)


## A toast near the bottom of the screen, stacked over the ones still up. It lasts `seconds`, or longer when the text
## takes longer to read. The same text again only keeps its toast up. `items` (id -> count) are listed under it.
func show_message(text: String, seconds := 0.0, items := {}) -> void:
	var message := {"text": text, "items": items, "age": 0.0, "seconds": 0.0}
	for i in _messages.size():
		if _messages[i].text == text and _messages[i].items == items:
			message = _messages.pop_at(i)
			break
	message.seconds = float(message.age) + maxf(seconds, read_seconds(text))
	_messages.append(message)
	_trim_messages()


## What a supply crate gave, one row per item.
func show_crate(gift: Array[String]) -> void:
	var counts := {}
	for item in gift:
		counts[item] = int(counts.get(item, 0)) + 1
	show_message(CRATE_OPENED, CRATE_SECONDS, counts)


func drop_message(text: String) -> void:
	_messages.assign(_messages.filter(func(m: Dictionary) -> bool: return m.text != text))


## The text of the newest message toast ("" when none).
func message_toast() -> String:
	return "" if _messages.is_empty() else str(_messages.back().text)


func _age_messages(delta: float) -> void:
	for i in mini(_messages.size(), MESSAGES_MAX):
		_messages[i].age = float(_messages[i].age) + delta
	_messages.assign(_messages.filter(func(m: Dictionary) -> bool: return m.age < m.seconds))
	_trim_messages()


## A full stack makes room by ending its oldest message that has had PUSH_AFTER_SECONDS. A crate's list stays.
func _trim_messages() -> void:
	while _messages.size() > MESSAGES_MAX:
		var old := -1
		for i in MESSAGES_MAX:
			if old < 0 and _messages[i].items.is_empty() and float(_messages[i].age) >= PUSH_AFTER_SECONDS:
				old = i
		if old < 0:
			return
		_messages.remove_at(old)


## The status toast of player `i` ("Burner: no fuel ..."), "" when none is showing.
func status_toast(i: int) -> String:
	return _info_text[i] if i < _info_time.size() and _info_time[i] > 0.0 else ""


## A big centred message that fades after BIG_SECONDS.
func show_big(text: String) -> void:
	_big_label.text = text
	_big_time = BIG_SECONDS


func _process(delta: float) -> void:
	# Not set in _ready: main picks a loaded run's rules after the HUD is ready.
	creative_label.visible = GameRules.is_creative(GameSession.rules)
	if creative_label.visible:
		var badge := log_badge_rect(_panel.get_viewport_rect().size.x)
		creative_label.position = Vector2(badge.position.x - creative_label.size.x - HUD_GAP, badge.position.y)
	_near_age += delta
	_big_time -= delta
	_big_label.modulate.a = clampf(_big_time, 0.0, 1.0)
	if not _signal_shown and not players.is_empty() and players[0].world and players[0].world.colony.signal_sent:
		_signal_shown = true
		show_big(SignalSpire.MESSAGE)
	_age_messages(delta)
	if not players.is_empty() and players[0].world:
		status_block.grid = players[0].world.power
		status_block.focus = players[0].world.building_at(players[0].target_cell)
	_update_weather()
	_update_speed_chip(delta)
	_update_pause_banner()
	_update_status_toasts(delta)
	machine_tags.update(get_viewport().get_camera_3d(), players, icons, status_lamps != null and status_lamps.bottlenecks)
	if status_lamps != null:
		status_lamps.leave_to_tags(machine_tags.buildings())
	_update_key_texts()
	_fit_bars(_panel.get_viewport_rect().size)
	_fit_building_panels(_panel.get_viewport_rect().size)
	var looks := _bar_looks()
	if looks != _drawn_bars:
		_drawn_bars = looks
		_bar_canvas.queue_redraw()
	_panel.queue_redraw()


## Sizes the inventory bar to a `view` of the screen, clear of the minimap. The hotbar sits right of the bar, or above
## it when the bar cannot fit beside it even wrapped.
func _fit_bars(view: Vector2) -> void:
	if players.is_empty():  # nobody to fit; a test empties the list while the bars still exist
		return
	var span := _bar_span(view)
	var bar := bars[0]
	var hotbar_size := QuickHotbar.frame_size(Player.HOTBAR_SIZE)
	var room := span.y - span.x
	var beside := hotbar_size.x + InventoryBar.GAP
	var hotbar_above := bar.narrowest_width() > room - beside
	bar.fit(view.y, span.x, room if hotbar_above else room - beside)
	hotbar.player = players[0]
	hotbar.left = bar.position.x if hotbar_above else bar.position.x + bar.size.x + InventoryBar.GAP
	hotbar.bottom = bar.position.y - InventoryBar.GAP if hotbar_above else view.y - (InventoryBar.EDGE - InventoryBar.PAD)
	var top := minf(hotbar.bottom - hotbar_size.y if hotbar_above else view.y, bar.position.y)
	_bar_clearance = maxf(MIN_BAR_CLEARANCE, view.y - top + InventoryBar.GAP)
	_fit_build_bars(span)


## Stands an open building panel between the goal line and the bottom bars, and the settler card beside it.
func _fit_building_panels(view: Vector2) -> void:
	var card_x := SettlerCard.MARGIN
	for panel in building_panels:
		var bar := bars[building_panels.find(panel)]
		panel.fit(bar, _below_goal(bar.position.x, BuildingPanel.WIDTH), view.y - _bar_clearance, view.x)
		if panel.visible:
			card_x = panel.get_rect().end.x + SettlerCard.MARGIN
	settler_card.position.x = card_x


## An open build bar stands in for the bag bar and the hotbar, and gets the whole `span`.
func _fit_build_bars(span: Vector2) -> void:
	var any_open := false
	for i in menus.size():
		bars[i].visible = not menus[i].is_showing()
		any_open = any_open or not bars[i].visible
		menus[i].room = span
	hotbar.is_covered = any_open


## The left (x) and right (y) limits of the bottom bars on a `view`: the screen margins, cut short by the minimap
## when it is shown in the bottom half, or by the status block when there is no minimap.
func _bar_span(view: Vector2) -> Vector2:
	var margin := InventoryBar.EDGE - InventoryBar.PAD
	var span := Vector2(margin, view.x - margin)
	if minimap == null or not minimap.visible:
		# The status block then has the bottom-right corner by itself.
		if status_block != null and status_block.visible:
			span.y = minf(span.y, view.x - Minimap.MARGIN_PX - StatusBlock.WIDTH - InventoryBar.GAP)
		return span
	var map := minimap_rect(view)
	if map.get_center().y < view.y * 0.5:
		return span
	if map.get_center().x < view.x * 0.5:
		span.x = maxf(span.x, map.end.x + InventoryBar.GAP)
	else:
		span.y = minf(span.y, map.position.x - InventoryBar.GAP)
	return span


## Where the minimap stands on a `view` of the screen, from its own anchors and offsets.
func minimap_rect(view: Vector2) -> Rect2:
	var anchor := view * Vector2(minimap.anchor_left, minimap.anchor_top)
	return Rect2(anchor + Vector2(minimap.offset_left, minimap.offset_top), minimap.size)


## A machine's status line (no fuel, output full...) shows for a moment when a player faces
## it, then fades; it is no longer a permanent line over the inventory bar.
func _update_status_toasts(delta: float) -> void:
	for i in players.size():
		var p := players[i]
		var b: Building = null
		if p.world != null and p.build_state == Player.BuildState.NONE:
			b = p.world.building_at(p.target_cell)
		if b == null or b is Machine or b is Drill or b is GardenPlot or p.panel_building != null:  # these have a MachineTag
			_info_target[i] = null
			_info_time[i] = 0.0
			continue
		if _info_target[i] != b:
			_info_target[i] = b
			_info_seconds[i] = read_seconds(b.info_text())
			_info_time[i] = _info_seconds[i]
		_info_time[i] -= delta
		var text := b.info_text()
		_info_text[i] = "" if text == b.display_name() else text  # the name tag already says the name


## What a player sees while placing or painting: the keys and the cost/swatch.
func _placing_text(p: Player) -> String:
	if p.world == null:
		return ""
	if p.build_state == Player.BuildState.PAINTING:
		return InputSetup.with_keys("Painting %s   {use} or click paint   Shift+click paint all of type   {undo} undo   {cancel} cancel") % [
			ModelLoader.paint_name(p.paint_color)]
	if p.build_state == Player.BuildState.PASTING:
		return InputSetup.with_keys("Pasting %d buildings   {rotate} turn   {use} or click place   {cancel} cancel\nCost: %s") % [
			p.paste_pieces.size(), Buildings.list_text(Blueprint.layout_cost(p.paste_pieces))]
	if p.build_state != Player.BuildState.PLACING:
		return ""
	return InputSetup.with_keys("Placing %s   {rotate} rotate   {use} or click place   {demolish} remove   {cancel} cancel\nCost: %s") % [
		Buildings.def(p.placing_id).name, Buildings.cost_text(p.placing_id, p.inventory, p.count_sources())]


## Dark frosted-glass box with rounded corners, used for every HUD panel.
func _glass(radius: int, alpha: float, border := Color(0.55, 0.85, 0.95, 0.25)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.07, 0.10, alpha)
	sb.set_corner_radius_all(radius)
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.content_margin_left = UiSpace.S
	sb.content_margin_right = UiSpace.S
	sb.content_margin_top = UiSpace.TIGHT
	sb.content_margin_bottom = UiSpace.TIGHT
	sb.shadow_color = Color(0, 0, 0, 0.25)
	sb.shadow_size = 6
	sb.anti_aliasing = true
	return sb


func _draw_panel() -> void:
	var view := _panel.get_viewport_rect().size
	var mouse := _panel.get_local_mouse_position()
	_draw_world_overlays(mouse)
	_draw_toasts(view)
	for bar in bars:
		_draw_hover(bar, mouse, view)  # last, so a tall story is not hidden by a toast


## Everything `_draw_inventory` shows of each bar: its owner's colour, items, gear and scanner, and its layout.
func _bar_looks() -> Array:
	var mouse := _panel.get_local_mouse_position()
	var out := []
	for bar in bars:
		var p := bar.player
		out.append([bar.visible, p.accent_color, p.inventory.slots.duplicate(true), p.gear.duplicate(), p.scanner.upgraded, p.scanner.cooldown_left, p.scanner.choice,
			bar.position, bar.slot_size, bar.rows, bar.columns, _sort_hovered(bar, mouse), _focused_slot(p)])
	return out


## The bag slot that has the focus of the open building panel, BuildingPanel.NO_SLOT when none has.
func _focused_slot(p: Player) -> int:
	return p.building_panel.focused_slot if p.building_panel != null else BuildingPanel.NO_SLOT


func _sort_hovered(bar: InventoryBar, mouse: Vector2) -> bool:
	return bar.sort_rect().has_point(mouse - bar.position)


func _draw_bars() -> void:
	var mouse := _bar_canvas.get_local_mouse_position()
	for bar in bars:
		if bar.visible:
			_draw_inventory(bar, ThemeDB.fallback_font, mouse)


## One player's inventory slots and gear slots, where `bar` says they are.
func _draw_inventory(bar: InventoryBar, font: Font, mouse: Vector2) -> void:
	var p := bar.player
	var frame_style := _glass(UiSpace.RADIUS_HUD, 0.55, p.accent_color * Color(1, 1, 1, 0.35))
	_bar_canvas.draw_style_box(frame_style, _on_screen(bar, bar.inventory_frame()))
	_bar_canvas.draw_style_box(frame_style, _on_screen(bar, bar.gear_frame()))
	for i in p.inventory.slots.size():
		var r := _on_screen(bar, bar.slot_rect(i))
		var s = p.inventory.slots[i]
		_draw_slot(r, p.accent_color, s != null)
		if i == _focused_slot(p):
			MenuTheme.draw_rounded_outline(_bar_canvas, r, UiSpace.RADIUS_CONTROL, MenuTheme.SUN, PanelButton.FOCUS_WIDTH)
		if s == null:
			continue
		var icon_at := ModelIcons.icon_rect(r)
		icon_at.position.y -= SLOT_ICON_LIFT
		_bar_canvas.draw_texture_rect(icons.icon_for(s.id), icon_at, false)
		if s.id == Scanner.ITEM:
			ScannerHud.draw_slot_overlay(_bar_canvas, icon_at.get_center(), p.scanner.upgraded, p.scanner.cooldown_left / Scanner.COOLDOWN)
			if p.scanner.choice != "":
				_bar_canvas.draw_texture_rect(icons.icon_for(Items.DEPOSITS[p.scanner.choice].item), ScannerHud.slot_choice_rect(r), false)
		_bar_canvas.draw_string_outline(font, r.position + Vector2(4, r.size.y - 5), str(s.count),
			HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 8, 14, 4, Color(0, 0, 0, 0.8))
		_bar_canvas.draw_string(font, r.position + Vector2(4, r.size.y - 5), str(s.count),
			HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 8, 14)
	_draw_sort_button(_on_screen(bar, bar.sort_rect()), p.accent_color, _sort_hovered(bar, mouse))
	var index := 0
	for slot: String in Gear.GEAR:
		var r := _on_screen(bar, bar.gear_rect(index))
		var tier: int = p.gear[slot]
		_draw_slot(r, p.accent_color, tier > 0)
		var icon_at := ModelIcons.icon_rect(r)
		icon_at.position.y -= SLOT_ICON_LIFT
		_bar_canvas.draw_texture_rect(icons.icon_for(Gear.icon(slot, tier)), icon_at, false)
		var badge: String = Gear.row(slot, tier).badge
		var badge_at := r.position + Vector2(2, r.size.y - 4)
		_bar_canvas.draw_string_outline(font, badge_at, badge, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 4, GEAR_BADGE_FONT, 4, Color(0, 0, 0, 0.8))
		_bar_canvas.draw_string(font, badge_at, badge, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 4, GEAR_BADGE_FONT, MenuTheme.TEXT if tier > 0 else Color(MenuTheme.TEXT, GEAR_EMPTY_ALPHA))
		index += 1


## The tag over the hovered slot of `bar`: its name, and under it the story of a gear piece or item.
func _draw_hover(bar: InventoryBar, mouse: Vector2, view: Vector2) -> void:
	if not bar.visible or not bar.get_rect().has_point(mouse):
		return
	var title := bar.hover_text(mouse - bar.position)
	if title == "":
		return
	var story := bar.hover_story(mouse - bar.position)
	var font := ThemeDB.fallback_font
	var size := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, TAG_FONT)
	var story_size := Vector2.ZERO
	if story != "":
		story_size = font.get_multiline_string_size(story, HORIZONTAL_ALIGNMENT_LEFT, STORY_WIDTH, STORY_FONT)
	# kept on screen at the edges
	var half := maxf(size.x, story_size.x) / 2.0 + TAG_PAD_X
	var x := clampf(mouse.x, half, view.x - half)
	if story == "":
		_draw_tag(title, Vector2(x, bar.position.y - 4.0), bar.player.accent_color)
		return
	# clear of the hotbar and an open build dock, which are drawn over this panel
	var box := _tag_box(Vector2(half * 2.0 - 2.0 * TAG_PAD_X, size.y + story_size.y), Vector2(x, _overlay_base(view)))
	_paint_tag("", box, bar.player.accent_color)
	var at := box.position + Vector2(TAG_PAD_X, 3.0 + font.get_ascent(TAG_FONT))
	_panel.draw_string(font, at, title, HORIZONTAL_ALIGNMENT_LEFT, -1, TAG_FONT, TAG_TEXT)
	at.y += font.get_descent(TAG_FONT) + font.get_ascent(STORY_FONT)
	_panel.draw_multiline_string(font, at, story, HORIZONTAL_ALIGNMENT_LEFT, STORY_WIDTH, STORY_FONT, -1, STORY_COLOR)


## The screen y that toasts and hover stories stand on: above the bars, the hotbar and any open build dock.
func _overlay_base(view: Vector2) -> float:
	var base := view.y - _bar_clearance
	for m in menus:
		if m.visible:
			base = minf(base, view.y - BuildMenu.MARGIN - m.dock_height() - TOAST_GAP)
	return base


## `rect` of `bar`, in screen coordinates.
func _on_screen(bar: InventoryBar, rect: Rect2) -> Rect2:
	return Rect2(rect.position + bar.position, rect.size)


## An inventory or gear slot; a filled one gets the player's accent border.
func _draw_slot(r: Rect2, accent: Color, filled: bool) -> void:
	var slot := StyleBoxFlat.new()
	slot.bg_color = Color(0.11, 0.15, 0.19, 0.92) if filled else Color(0.07, 0.10, 0.13, 0.85)
	slot.set_corner_radius_all(UiSpace.RADIUS_CONTROL)
	slot.border_color = accent * Color(1, 1, 1, 0.55) if filled else Color(1, 1, 1, 0.10)
	slot.set_border_width_all(1)
	slot.anti_aliasing = true
	_bar_canvas.draw_style_box(slot, r)
	# soft inner light at the top of each slot
	_bar_canvas.draw_rect(Rect2(r.position + Vector2(6, 2), Vector2(r.size.x - 12, 1)), Color(1, 1, 1, 0.08))


## Compact bag sort button drawn with three decreasing horizontal bars.
func _draw_sort_button(r: Rect2, accent: Color, hovered: bool) -> void:
	var btn := StyleBoxFlat.new()
	btn.bg_color = Color(0.14, 0.19, 0.24, 0.94) if hovered else Color(0.08, 0.11, 0.15, 0.88)
	btn.set_corner_radius_all(UiSpace.RADIUS_CONTROL)
	btn.border_color = accent * Color(1, 1, 1, 0.85 if hovered else 0.4)
	btn.set_border_width_all(1)
	btn.anti_aliasing = true
	_bar_canvas.draw_style_box(btn, r)
	var cx := r.get_center().x
	var cy := r.get_center().y
	var half_w := maxf(4.0, r.size.x * 0.28)
	var col := MenuTheme.TEXT if hovered else Color(MenuTheme.TEXT, 0.78)
	_bar_canvas.draw_line(Vector2(cx - half_w, cy - 6.0), Vector2(cx + half_w, cy - 6.0), col, 2.0)
	_bar_canvas.draw_line(Vector2(cx - half_w, cy), Vector2(cx + half_w * 0.45, cy), col, 2.0)
	_bar_canvas.draw_line(Vector2(cx - half_w, cy + 6.0), Vector2(cx - half_w * 0.1, cy + 6.0), col, 2.0)


## Where the "H help  L log" badge sits in a view `view_width` wide.
func log_badge_rect(view_width: float) -> Rect2:
	var w := MenuTheme.font(1, 0.2).get_string_size(badge_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, BADGE_FONT).x + 24.0
	return Rect2(view_width - w - BADGE_MARGIN, BADGE_Y, w, BADGE_H)


## The pill behind the top-right badge and the last-event chip under it.
func _draw_badge_frame(ci: CanvasItem, r: Rect2, outline_alpha := BADGE_OUTLINE_ALPHA) -> void:
	MenuTheme.draw_gradient_box(ci, r, BADGE_H * 0.5, Color(MenuTheme.HUD_GLASS, 0.82), Color(MenuTheme.DEEP, 0.85))
	MenuTheme.draw_rounded_outline(ci, r, BADGE_H * 0.5, Color(MenuTheme.SUN, outline_alpha), 1.0)


## The one small "H help  L log" badge in the top-right corner.
func _draw_help_badge() -> void:
	var font := MenuTheme.font(1, 0.2)
	var r := log_badge_rect(_badge_canvas.get_viewport_rect().size.x)
	_draw_badge_frame(_badge_canvas, r)
	_badge_canvas.draw_string(font, Vector2(r.position.x + 12.0, r.get_center().y + BADGE_FONT * 0.35), badge_text(),
		HORIZONTAL_ALIGNMENT_LEFT, -1, BADGE_FONT, MenuTheme.TEXT)


## Short toasts near the bottom: messages in the middle, the player's status or placing line at the left.
## They sit above the build dock while it is open, so they never overlap it.
func _draw_toasts(view: Vector2) -> void:
	var base := _overlay_base(view)
	var row := 0.0  # px stacked so far
	for i in players.size():
		var text := "" if menus[i].is_showing() else _placing_text(players[i])  # the build card says it
		var fade := 1.0
		if text == "":
			text = status_toast(i)
			fade = clampf(minf(_info_time[i], _info_seconds[i] - _info_time[i]) / TOAST_FADE, 0.0, 1.0) if text != "" else 0.0
		if text == "":
			continue
		var cost: Array[Dictionary] = []
		var p := players[i]
		if p.build_state == Player.BuildState.PLACING and p.world != null:
			cost = Buildings.cost_lines(p.placing_id, p.inventory, p.count_sources())
		elif p.build_state == Player.BuildState.PASTING and p.world != null:
			cost = Blueprint.cost_lines(p.paste_pieces, p.count_sources())
		var rows := toast_rows(text, cost)
		var h := _toast_height(rows)
		_paint_toast(rows, Vector2(BADGE_MARGIN, base - h), players[i].accent_color, fade)
		row = maxf(row, h + TOAST_GAP)
	# the newest at the bottom, older ones above it
	for i in range(mini(_messages.size(), MESSAGES_MAX) - 1, -1, -1):
		var m: Dictionary = _messages[i]
		var fade := clampf(minf(m.age, m.seconds - m.age) / TOAST_FADE, 0.0, 1.0)
		var rows := message_rows(m.text, m.items)
		var h := _toast_height(rows)
		var x := (view.x - _toast_width(rows)) * 0.5
		for panel in building_panels:
			if panel.visible:
				x = maxf(x, panel.get_rect().end.x + UiSpace.M)
		_paint_toast(rows, Vector2(x, base - row - h), MenuTheme.SUN, fade)
		row += h + TOAST_GAP


## A message's text rows, then one row per item with its icon, count and name.
static func message_rows(text: String, items: Dictionary) -> Array[Array]:
	var rows := toast_rows(text)
	for item: String in items:
		var row: Array[Dictionary] = [{"icon": item, "text": "%d %s" % [items[item], Items.item_name(item)], "color": MenuTheme.TEXT}]
		rows.append(row)
	return rows


## A toast's lines as rows of tag parts. A shortage gets its material's icon, and `cost` (Buildings.cost_lines)
## turns the "Cost:" line into icons; every other sentence stays text only.
static func toast_rows(text: String, cost: Array[Dictionary] = []) -> Array[Array]:
	var rows: Array[Array] = []
	for line in text.split("\n"):
		if line.begins_with(COST_PREFIX) and not cost.is_empty():
			rows.append(cost_row(cost))
			continue
		var need := need_part(line)
		var row: Array[Dictionary] = [need if not need.is_empty() else {"text": line, "color": MenuTheme.TEXT}]
		rows.append(row)
	return rows


## "Cost:" then each material's icon, name and have/need.
static func cost_row(cost: Array[Dictionary]) -> Array[Dictionary]:
	var row: Array[Dictionary] = []
	for line in cost:
		row.append({"icon": line.item, "text": "%s %d/%d" % [line.name, line.have, line.need], "color": MenuTheme.TEXT})
	row[0]["lead"] = COST_PREFIX
	return row


## "Need 2 more Iron plate" as lead text, icon and name; {} for any other line.
static func need_part(line: String) -> Dictionary:
	var at := line.find(NEED_JOIN)
	if not line.begins_with(NEED_PREFIX) or not line.substr(NEED_PREFIX.length(), at - NEED_PREFIX.length()).is_valid_int():
		return {}
	var material := line.substr(at + NEED_JOIN.length())
	for item: String in Items.ITEMS:
		if Items.item_name(item) == material:
			# The lead keeps "more" and drops the space after it, which the icon gap replaces.
			return {"lead": line.left(at + NEED_JOIN.length() - 1), "icon": item, "text": material, "color": MenuTheme.TEXT}
	return {}


func _toast_width(rows: Array[Array]) -> float:
	var font := MenuTheme.font(1, 0.2)
	var w := 0.0
	for row: Array[Dictionary] in rows:
		w = maxf(w, _parts_row_width(font, TOAST_FONT, row))
	return w + TOAST_PAD.x * 2.0


func _toast_row_height(font: Font, row: Array[Dictionary]) -> float:
	return maxf(TOAST_LINE, _parts_row_height(font, TOAST_FONT, row))


func _toast_height(rows: Array[Array]) -> float:
	var font := MenuTheme.font(1, 0.2)
	var h := TOAST_PAD.y * 2.0
	for row: Array[Dictionary] in rows:
		h += _toast_row_height(font, row)
	return h


## A rounded glass toast with its top-left corner at `at`, faded by `fade` (0..1).
func _paint_toast(rows: Array[Array], at: Vector2, accent: Color, fade: float) -> void:
	var font := MenuTheme.font(1, 0.2)
	var r := Rect2(at, Vector2(_toast_width(rows), _toast_height(rows)))
	var radius := minf(UiSpace.RADIUS_PANEL, r.size.y * 0.5)  # one row stays a capsule
	MenuTheme.draw_gradient_box(_panel, r, radius, Color(MenuTheme.HUD_GLASS, 0.9 * fade), Color(MenuTheme.DEEP, 0.92 * fade))
	MenuTheme.draw_rounded_outline(_panel, r, radius, Color(accent, 0.5 * fade), 1.0)
	var y := r.position.y + TOAST_PAD.y
	for row: Array[Dictionary] in rows:
		_paint_part_row(font, TOAST_FONT, row, Vector2(r.position.x + TOAST_PAD.x, y), fade)
		y += _toast_row_height(font, row)


const KEYCAP_CHIP_OFFSET := Vector2(44.0, 48.0)  # dock compact prompt chip bottom-right of footprint (#495)

## Compacts a verbose building use_hint into a short keycap prompt chip for world space (#495).
static func compact_use_hint(raw_hint: String) -> String:
	if raw_hint.is_empty():
		return ""
	var parts: Array[String] = []
	for seg: String in raw_hint.split(" · "):
		var s := seg.strip_edges()
		if s.is_empty():
			continue
		var colon := s.find(":")
		var key := s.substr(0, maxi(colon, 0)).strip_edges()
		# Only a key name before the colon makes a chip: "PageDown: take", not "Lodge blocked: ...".
		if key == "Esc" or OS.find_keycode_from_string(key) != KEY_NONE:
			var rest := s.substr(colon + 1).strip_edges()
			var low := rest.to_lower()
			if low.begins_with("take "):
				var tokens := rest.split(" ")
				if tokens.size() >= 2 and tokens[1].is_valid_int():
					parts.append("[%s] ×%s" % [key, tokens[1]])
				else:
					parts.append("[%s] Take" % key)
			elif low.begins_with("load"):
				parts.append("[%s] Load" % key)
			elif low.begins_with("store"):
				parts.append("[%s] Store" % key)
			elif low.begins_with("quick-stack"):
				parts.append("[%s] Quick-stack" % key)
			elif low.begins_with("pick a recipe"):
				parts.append("[%s] Recipe" % key)
			elif low.begins_with("use"):
				parts.append("[%s] Use" % key)
			else:
				var comma := rest.find(",")
				var short_rest := rest.substr(0, comma).strip_edges() if comma > 0 else rest
				if short_rest.length() > 14:
					short_rest = short_rest.substr(0, 12).strip_edges() + "…"
				parts.append("[%s] %s" % [key, short_rest])
		else:
			if s.length() > 18:
				s = s.substr(0, 16).strip_edges() + "…"
			parts.append(s)
	return "  ".join(parts)


## Returns true if the world-space status text pill should be hidden to avoid duplicating a lamp or inspector (#495).
func should_suppress_status_tag(b: Building) -> bool:
	if (b is Machine or b is Drill) and status_lamps != null and GameSettings.machine_lamps and status_lamps.lamp_state_for(b) != -1:
		return true
	for p in players:
		if MachineTags.building_of(p) == b or (p.target_cell == b.cell and p.build_state == Player.BuildState.NONE):
			return true
	return false


## Name tags over what the players target or the mouse points at.
func _draw_world_overlays(mouse: Vector2) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or players.is_empty() or players[0].world == null:
		return
	var world: World = players[0].world
	_queued_tags.clear()
	_draw_status_tags(cam, world)
	_draw_zone_tags(cam, world)
	_draw_ghost_tags(cam)
	_draw_paste_tags(cam)
	_draw_drill_deposit_badges(cam, world)
	var cells := {}
	for p in players:
		if p.build_state != Player.BuildState.PLACING:  # the ghost tag replaces the name tag
			cells[p.target_cell] = p.accent_color
	var hover := CameraRig.mouse_cell(cam, world, mouse, players[0].global_position)
	if hover != CameraRig.NO_CELL and not cells.has(hover):
		cells[hover] = Color(0.55, 0.85, 0.95)
	for c: Vector2i in cells:
		var info := _name_at(world, c)
		if info.is_empty():
			continue
		var h := world.terrain_view.height_at_px(world.center_of(c)) + (TREE_TAG_M if info.tree else TAG_M)
		var at := cam.unproject_position(Space.to_3d(world.center_of(c), h))
		var b := world.building_at(c)
		if b != null:
			var chip := prompt_chip(world, c)
			if chip != "":
				var foot_at := cam.unproject_position(Space.to_3d(world.center_of(c), world.terrain_view.height_at_px(world.center_of(c))))
				_queue_tag(chip, foot_at + KEYCAP_CHIP_OFFSET, cells[c], 0.92, 0.96)
			# A name the player wrote shows whenever the building is pointed at or faced. A MachineTag has no name.
			var has_tag := players.any(func(p: Player) -> bool: return MachineTags.building_of(p) == b)
			if b.given_name() != "" or (chip == "" and hover == c and not has_tag):
				_queue_tag(info.name, at, cells[c])
		else:
			_queue_tag(info.name, at, cells[c])
	for c: Vector2i in cells:  # a settler standing on a pointed-at cell shows its name and state
		var s := world.colony.settler_at(c)
		if s != null:
			var at := cam.unproject_position(Space.to_3d(s.global_position, world.terrain_view.height_at_px(s.global_position) + HEAD_M))
			_queue_tag(s.status_text(), at, cells[c])
	_queue_cast_hints(cam, world)
	if GameSettings.always_names:
		_queue_near_names(cam, world, cells)
	ScannerHud.draw_overlays(_panel, cam, players)
	_flush_tags(cam, world)
	if juice != null:
		juice.draw_floating(_panel, cam, icons)


## Zone names floating at their centres while the overlay is on.
func _draw_zone_tags(cam: Camera3D, world: World) -> void:
	for tag in zone_tags(cam, world):
		_queue_tag(tag.text, tag.at, WorldGen.ZONES[tag.type].color)


## The {text, type, at} of each zone name to draw, one per zone at most. With `pin_vein_name` on and no vein name in
## the clear part of the screen, the name of the vein nearest the player moves into that part, or, with that vein off
## screen, is added at its edge on the way to it.
func zone_tags(cam: Camera3D, world: World) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if world.terrain_view.zone_overlay_target < 0.5:
		return out
	var view := get_viewport().get_visible_rect().grow(-ZONE_TAG_MARGIN)
	var clear := view.grow_individual(0.0, -ZONE_PIN_TOP, 0.0, -ZONE_PIN_BOTTOM)
	var from: Vector2 = players[0].global_position
	var has_clear_vein := false
	var nearest := {}
	for z in world.gen.zones:
		var c: Vector2i = z.centre
		var text: String = "%s (%s)" % [z.name, world.gen.vein_purity_at(c)] if z.type == "vein" else z.name
		if z.type == "vein":
			var distance := from.distance_to(world.center_of(c))
			if nearest.is_empty() or distance < nearest.distance:
				nearest = {"text": text, "to": world.center_of(c), "distance": distance, "tag": {}}
		var pos := _zone_tag_position(world, world.center_of(c))
		if cam.is_position_behind(pos):
			continue
		var at := cam.unproject_position(pos)
		if view.has_point(at):
			out.append({"text": text, "type": z.type, "at": at})
			if not nearest.is_empty() and nearest.to == world.center_of(c):
				nearest.tag = out.back()
			has_clear_vein = has_clear_vein or (z.type == "vein" and clear.has_point(at))
	if not pin_vein_name or has_clear_vein or nearest.is_empty():
		return out
	if not nearest.tag.is_empty():  # in view but under a panel
		nearest.tag.at = nearest.tag.at.clamp(clear.position, clear.end - Vector2.ONE)
	else:
		for step in range(ZONE_PIN_STEPS, -1, -1):  # step 0 is the player, who is always on screen
			var pos := _zone_tag_position(world, from.lerp(nearest.to, float(step) / ZONE_PIN_STEPS))
			if not cam.is_position_behind(pos) and clear.has_point(cam.unproject_position(pos)):
				out.append({"text": "%s, off screen" % nearest.text, "type": "vein", "at": cam.unproject_position(pos)})
				break
	return out


func _zone_tag_position(world: World, px: Vector2) -> Vector3:
	return Space.to_3d(px, world.terrain_view.height_at_px(px) + TAG_M)


## The tag over each placement ghost: the building's name when it fits, the reason when it doesn't.
func _draw_ghost_tags(cam: Camera3D) -> void:
	for g: BuildGhost in get_tree().get_nodes_in_group("build_ghosts"):
		if not g.visible or g.player == null:
			continue
		var err := g.player.ghost_error()
		var parts := g.cost_parts()
		var text: String = Buildings.def(g.player.placing_id).name if err == "" else err
		if err == "":
			var bonus := Buildings.zone_bonus_text(g.player.placing_id, g.player.world.gen,
				Buildings.footprint(g.player.placing_id, g.player.ghost_anchor(), g.player.placing_rot))
			text += "  " + bonus if bonus != "" else ""
			var link_hint: String = g.link_hint()
			if link_hint != "":
				parts.insert(0, {"text": link_hint, "color": BuildGhost.COST_OK, "own_row": true})
		var col := BuildGhost.VALID if err == "" else BuildGhost.INVALID
		var need := need_part(err)
		if not need.is_empty():  # the shortage moves from the title to its own row, so it can carry the icon
			need.merge({"color": TAG_TEXT, "own_row": true}, true)
			parts.insert(0, need)
			text = ""
		_queue_tag(text, cam.unproject_position(g.tag_position()), col, 1.0, 1.0, false, parts, g.placement_hint())


## The tag over a pasted layout: how many pieces would be placed, what all of it costs against what there is, and
## what is in the way.
func _draw_paste_tags(cam: Camera3D) -> void:
	for g: PasteGhost in get_tree().get_nodes_in_group("paste_ghosts"):
		if not g.is_visible_in_tree() or g.plan.is_empty():
			continue
		var placeable := 0
		var blocked := 0
		var reason := ""
		for piece in g.plan:
			if piece.error == "":
				placeable += 1
			elif piece.error != Blueprint.SHORT:
				blocked += 1
				reason = piece.error
		var sources := g.player.count_sources()
		var parts := BuildGhost.format_cost_parts(Blueprint.layout_cost(g.player.paste_pieces),
			func(item: String) -> int: return Recipes.in_stock(item, sources))
		var col := BuildGhost.VALID if placeable == g.plan.size() else BuildGhost.INVALID
		_queue_tag("Paste %d of %d" % [placeable, g.plan.size()], cam.unproject_position(g.tag_position()), col, 1.0, 1.0,
			false, parts, "%d blocked: %s" % [blocked, reason] if blocked > 0 else "")


## Compact deposit name/icon badge above nearby placed drills, obeying GameSettings toggles.
func _draw_drill_deposit_badges(cam: Camera3D, world: World) -> void:
	if not GameSettings.drill_deposit_name and not GameSettings.drill_deposit_icon:
		return
	var focus := players[0].global_position
	var view := get_viewport().get_visible_rect()
	for b: Building in world.buildings.values():
		if not is_instance_valid(b) or not (b is Drill):
			continue
		if b.global_position.distance_squared_to(focus) > DRILL_BADGE_RANGE_SQ:
			continue
		if players.any(func(p: Player) -> bool: return MachineTags.building_of(p) == b):  # its MachineTag or panel says it
			continue
		var drill := b as Drill
		var h := world.terrain_view.height_at_px(drill.global_position) + DRILL_BADGE_M
		var pos := Space.to_3d(drill.global_position, h)
		if cam.is_position_behind(pos):
			continue
		var at := cam.unproject_position(pos)
		if not view.has_point(at):  # TagLayout would clamp it to the screen edge, away from its drill
			continue
		var item_id := drill.item_id()
		var label_text := "%s (%s)" % [Items.item_name(item_id), drill.purity()] if GameSettings.drill_deposit_name else ""
		if GameSettings.drill_deposit_icon:
			var parts: Array[Dictionary] = [{
				"item": item_id,
				"text": label_text,
				"color": BuildGhost.COST_OK,
				"icon": item_id,
			}]
			_queue_tag("", at, Items.item_color(item_id), 0.9, 0.92, true, parts)
		elif label_text != "":
			_queue_tag(label_text, at, Items.item_color(item_id), 0.9, 0.92, true)


## The prompt under the structure at `c`: what its use hint and remove key offer, ""
## for a building with a panel, whose tag and panel say it.
func prompt_chip(world: World, c: Vector2i) -> String:
	var faced := world.building_at(c)
	if MachineTags.has_panel(faced):
		return ""
	var chip := compact_use_hint(_raw_use_hint_at(world, c))
	var remove := remove_hint(world, c)
	if remove != "":
		chip = remove if chip == "" else chip + "  " + remove
	return chip


## Raw use_hint string for the building a player faces ("" for anything else or while a panel is open).
func _raw_use_hint_at(world: World, c: Vector2i) -> String:
	var b := world.building_at(c)
	if b == null:
		return ""
	for p in players:
		if p.target_cell == c and p.build_state == Player.BuildState.NONE and p.panel_building == null:
			return b.use_hint(p)
	return ""


## "[X] Remove" while a player faces the building at `c` with free hands, else "". The crash site can't be removed.
func remove_hint(world: World, c: Vector2i) -> String:
	var b := world.building_at(c)
	if b == null or Buildings.def(b.id).get("fixed", false):
		return ""
	for p in players:
		if p.target_cell == c and p.build_state == Player.BuildState.NONE and p.panel_building == null and not p.rover.is_driving():
			return InputSetup.with_keys("[{demolish}] Remove")
	return ""


## "Tap Space to cast" while this player has a rod, faces water at the shore and is not fishing already, else "".
func cast_hint(world: World, p: Player) -> String:
	if p.build_state != Player.BuildState.NONE or p.panel_building != null or p.rover.is_driving() or p.fishing.state != Fishing.State.IDLE \
			or p.inventory.count(Fishing.ROD) == 0 or not world.is_water_edge(p.target_cell):
		return ""
	return InputSetup.with_keys("Tap {use} to cast")


func _queue_cast_hints(cam: Camera3D, world: World) -> void:
	for p in players:
		var hint := cast_hint(world, p)
		if hint != "":
			var h := world.terrain_view.height_at_px(world.center_of(p.target_cell))
			_queue_tag(hint, cam.unproject_position(Space.to_3d(world.center_of(p.target_cell), h)), p.accent_color)


## What a cell holds, as a name: {name, tree}; empty when there is nothing to name.
func _name_at(world: World, c: Vector2i) -> Dictionary:
	var dep := world.deposit_at(c)
	if not dep.is_empty():
		var type: String = dep.type
		return {"name": world.deposit_label(c), "tree": Items.is_tree(type)}
	var b := world.building_at(c)
	if b:
		return {"name": b.tag_name(), "tree": false}
	if world.is_water(c):
		return {"name": "Water", "tree": false}
	return {}


## Remembers a world tag; `_flush_tags` draws them all so they can be kept apart.
## `optional` tags (always-on names) are dropped when no free spot is found, instead of overlapping.
func _queue_tag(text: String, at: Vector2, accent: Color, scale := 1.0, alpha := 1.0, optional := false, cost_parts: Array[Dictionary] = [], hint := "", status := false) -> void:
	_queued_tags.append({"text": text, "at": at, "accent": accent, "scale": scale, "alpha": alpha, "optional": optional, "cost_parts": cost_parts, "hint": hint, "status": status})


## Always-on names: the nearest NAMES_CAP things on screen (buildings first, then deposits, trees, items),
## smaller and fainter the farther they are. Queued after the hover tags, so those keep their place.
func _queue_near_names(cam: Camera3D, world: World, hovered: Dictionary) -> void:
	if _near_age >= NAMES_REFRESH:
		_near_age = 0.0
		_near_names = _scan_near_names(world)
	var view := get_viewport().get_visible_rect()
	var shown: Array[Dictionary] = []
	var hovered_buildings := {}
	for hc: Vector2i in hovered:
		var hb := world.building_at(hc)
		if hb != null:
			hovered_buildings[hb] = true
	for n in _near_names:
		if hovered.has(n.cell) or (n.building != null and (not is_instance_valid(n.building) or hovered_buildings.has(n.building))):
			continue
		var pos3 := Space.to_3d(n.pos, world.terrain_view.height_at_px(n.pos) + n.h)
		if cam.is_position_behind(pos3):
			continue
		var at := cam.unproject_position(pos3)
		if view.has_point(at):
			var c: Dictionary = n.duplicate()
			c.at = at
			shown.append(c)
	for c in TagLayout.pick(shown, NAMES_CAP):
		var t: float = clampf(c.dist / (NAMES_RADIUS * World.TILE), 0.0, 1.0)
		_queue_tag(c.text, c.at, c.accent, lerpf(1.0, NAMES_MIN_SCALE, t), lerpf(1.0, NAMES_MIN_ALPHA, t), true)


## Everything with a name within NAMES_RADIUS cells of the first player.
func _scan_near_names(world: World) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var from: Vector2 = players[0].global_position
	var reach := NAMES_RADIUS * World.TILE
	var centre := world.cell_of(from)
	var r := int(NAMES_RADIUS)
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var c := centre + Vector2i(dx, dy)
			var dep := world.deposit_at(c)
			if dep.is_empty() or world.building_at(c) != null:
				continue
			var pos := world.center_of(c)
			var d := pos.distance_to(from)
			if d > reach:
				continue
			var tree := Items.is_tree(dep.type)
			out.append({"text": world.deposit_label(c), "pos": pos, "h": TREE_TAG_M if tree else TAG_M, "dist": d,
				"rank": NAMES_RANK.tree if tree else NAMES_RANK.deposit, "accent": Color(0.55, 0.85, 0.95), "cell": c, "building": null})
	for b: Building in world.buildings.values():
		var d := b.global_position.distance_to(from)
		if d <= reach:
			out.append({"text": b.tag_name(), "pos": b.global_position, "h": TAG_M, "dist": d,
				"rank": NAMES_RANK.building, "accent": Color(0.55, 0.85, 0.95), "cell": b.cell, "building": b})
	for pk in get_tree().get_nodes_in_group("pickups"):
		var d: float = pk.global_position.distance_to(from)
		if d <= reach:
			out.append({"text": Items.item_name(pk.item_id), "pos": pk.global_position, "h": NAMES_ITEM_M, "dist": d,
				"rank": NAMES_RANK.item, "accent": Color(0.55, 0.85, 0.95), "cell": Vector2i(-1000000, -1000000), "building": null})
	return out


## Lays the queued tags out (no overlaps, clear of the players' heads and status lamps) and draws them.
func _flush_tags(cam: Camera3D, world: World) -> void:
	var font := ThemeDB.fallback_font
	var wanted: Array[Rect2] = []
	for t in _queued_tags:
		var fs := roundi(TAG_FONT * t.scale)
		var size := _tag_content_size(font, t.text, fs, t.cost_parts, t.hint)
		wanted.append(_tag_box(size, t.at))
	var view := get_viewport().get_visible_rect()
	var heads: Array[Rect2] = []
	for p in players:
		var head := cam.unproject_position(Space.to_3d(p.global_position, world.terrain_view.height_at_px(p.global_position) + HEAD_M))
		heads.append(Rect2(head - Vector2(HEAD_CLEAR.x / 2.0, HEAD_CLEAR.y - 8.0), HEAD_CLEAR))
	var obstacles: Array[Rect2] = heads.duplicate()
	obstacles.append_array(machine_tags.rects())
	if status_lamps != null:
		obstacles.append_array(status_lamps.screen_rects(cam))
		obstacles.append_array(status_lamps.output_icon_rects(cam))
	if players.any(func(p: Player) -> bool: return p.build_state != Player.BuildState.NONE):
		obstacles.append(TagLayout.dock_rect(view.size, TOAST_ROOM, _bar_clearance))
		for m in menus:
			if m.visible:
				obstacles.append(m.dock_rect())
	var laid := TagLayout.resolve(wanted, obstacles, view)
	var drawn: Array[Rect2] = []
	painted_tags.clear()
	for i in _queued_tags.size():
		var t: Dictionary = _queued_tags[i]
		if t.optional and TagLayout.blocked(laid[i], drawn, obstacles):
			continue
		if t.status and goal_marker != null and (goal_marker.covers(wanted[i]) or goal_marker.covers(laid[i])):
			continue
		drawn.append(laid[i])
		painted_tags.append(t)
		_paint_tag(t.text, laid[i], t.accent, t.scale, t.alpha, t.cost_parts, t.hint)
	_queued_tags.clear()


func _tag_content_size(font: Font, text: String, fs: int, cost_parts: Array[Dictionary], hint: String) -> Vector2:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x if text != "" else 0.0
	var h := font.get_height(fs) if text != "" else 0.0
	if not cost_parts.is_empty():
		var cfs := fs - 1
		for row: Array[Dictionary] in _part_rows(cost_parts):
			w = maxf(w, _parts_row_width(font, cfs, row))
			var row_h := _parts_row_height(font, cfs, row)
			h += (row_h + TAG_ROW_GAP) if h > 0.0 else row_h
	if hint != "":
		w = maxf(w, font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 2).x)
		h += font.get_height(fs - 2) + 2.0
	return Vector2(w, h)


## Width of one row of tag parts, with the gaps between them.
func _parts_row_width(font: Font, font_size: int, row: Array[Dictionary]) -> float:
	var w := font.get_string_size("  ", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x * (row.size() - 1)
	for c: Dictionary in row:
		w += _part_lead_width(font, font_size, c) + _part_icon_width(c)
		if str(c.text) != "":
			w += font.get_string_size(str(c.text), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	return w


## Splits tag parts into rows: an `own_row` part (the deposit) stands alone, costs go TAG_COSTS_PER_ROW to a row.
func _part_rows(parts: Array[Dictionary]) -> Array[Array]:
	var rows: Array[Array] = []
	var row_open := false  # can the last row take another part?
	for part in parts:
		var alone: bool = part.get("own_row", false)
		if alone or not row_open:
			var row: Array[Dictionary] = []
			rows.append(row)
		rows.back().append(part)
		row_open = not alone and rows.back().size() < TAG_COSTS_PER_ROW
	return rows


## Width of the short text a tag part shows before its icon, with the gap after it; 0 for a part without one.
func _part_lead_width(font: Font, font_size: int, part: Dictionary) -> float:
	if not part.has("lead"):
		return 0.0
	return font.get_string_size(str(part.lead), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + DEPOSIT_ICON_GAP


## Width the resource icon of a tag part takes, with the gap before its text; 0 for a part without an icon.
func _part_icon_width(part: Dictionary) -> float:
	if not part.has("icon"):
		return 0.0
	return DEPOSIT_ICON_SIZE.x + (DEPOSIT_ICON_GAP if str(part.text) != "" else 0.0)


## Height of a tag's parts row: the text, or the resource icon when a part has one.
func _parts_row_height(font: Font, font_size: int, parts: Array[Dictionary]) -> float:
	var has_icon := parts.any(func(part: Dictionary) -> bool: return part.has("icon"))
	return maxf(font.get_height(font_size), DEPOSIT_ICON_SIZE.y if has_icon else 0.0)


## The pill rectangle for a text of `size` whose bottom middle is `at`.
func _tag_box(size: Vector2, at: Vector2) -> Rect2:
	return Rect2(at - Vector2(size.x / 2.0 + 8.0, size.y + 8.0), size + Vector2(16.0, 6.0))


## Small glass pill with centred text, its bottom middle at `at`.
func _draw_tag(text: String, at: Vector2, accent: Color) -> void:
	var font := ThemeDB.fallback_font
	var size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, TAG_FONT)
	_paint_tag(text, _tag_box(size, at), accent)


## Draws the pill into `box`, with optional colored `have/need` cost items and controls hint below the title.
func _paint_tag(text: String, box: Rect2, accent: Color, scale := 1.0, alpha := 1.0, cost_parts: Array[Dictionary] = [], hint := "") -> void:
	var font := ThemeDB.fallback_font
	var sb := _glass(UiSpace.RADIUS_CONTROL, 0.7 * alpha, accent * Color(1, 1, 1, 0.5 * alpha))
	sb.shadow_size = 0
	_panel.draw_style_box(sb, box)
	var fs := roundi(TAG_FONT * scale)
	if cost_parts.is_empty() and hint == "":
		_panel.draw_string(font, box.position + Vector2(8.0, box.size.y - 7.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(TAG_TEXT, alpha))
		return
	var y := box.position.y + 3.0
	if text != "":
		y += font.get_ascent(fs)
		_panel.draw_string(font, Vector2(box.position.x + 8.0, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(TAG_TEXT, alpha))
		y += font.get_descent(fs) + 2.0
	if not cost_parts.is_empty():
		var cfs := fs - 1
		for row: Array[Dictionary] in _part_rows(cost_parts):
			_paint_part_row(font, cfs, row, Vector2(box.position.x + 8.0, y), alpha)
			y += _parts_row_height(font, cfs, row) + TAG_ROW_GAP
	if hint != "":
		var hfs := fs - 2
		_panel.draw_string(font, Vector2(box.position.x + 8.0, y + font.get_ascent(hfs)), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, hfs, Color(0.75, 0.85, 0.92, 0.85 * alpha))


## Draws one row of tag parts (lead text, resource icon, text) with its top left at `at`.
func _paint_part_row(font: Font, font_size: int, row: Array[Dictionary], at: Vector2, alpha: float) -> void:
	var row_h := _parts_row_height(font, font_size, row)
	var baseline := at.y + (row_h - font.get_height(font_size)) * 0.5 + font.get_ascent(font_size)
	var sep_w := font.get_string_size("  ", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var x := at.x
	for c in row:
		if c.has("lead"):
			_panel.draw_string(font, Vector2(x, baseline), str(c.lead), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(c.color, alpha))
			x += _part_lead_width(font, font_size, c)
		if c.has("icon"):
			var icon_at := Vector2(x, at.y + (row_h - DEPOSIT_ICON_SIZE.y) * 0.5)
			_panel.draw_texture_rect(icons.icon_for(str(c.icon)), Rect2(icon_at, DEPOSIT_ICON_SIZE), false, Color(1.0, 1.0, 1.0, alpha))
			x += _part_icon_width(c)
		if str(c.text) != "":
			_panel.draw_string(font, Vector2(x, baseline), str(c.text), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(c.color, alpha))
			x += font.get_string_size(str(c.text), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		x += sep_w


## "No input", "Output full" or "Low power" over each idle machine, suppressed when covered by a lamp or inspector (#495).
func _draw_status_tags(cam: Camera3D, world: World) -> void:
	# only what can be seen: laying out a tag for every machine on the map cost most of the frame
	var screen := get_viewport().get_visible_rect().grow(STATUS_TAG_MARGIN)
	for b: Building in world.buildings.values():
		var h := world.terrain_view.height_at_px(b.global_position) + STATUS_TAG_M
		var at := cam.unproject_position(Space.to_3d(b.global_position, h))
		if not screen.has_point(at) or should_suppress_status_tag(b):
			continue
		var why := b.link_text()
		if why == "":
			why = b.status_text()
		if why == "":
			continue
		_queue_tag(why, at, Color(1.0, 0.75, 0.35), 1.0, 1.0, false, [], "", true)
