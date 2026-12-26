class_name ColonyLog
extends GlassPanel
## The Colony log, opened with L: the open chapter's goals with ticks and one-line hints, finished
## chapters folded into a line, the next chapter as a locked line. Sits on the right edge, never
## pauses the game. The player holds it as a `LogScreen`; this panel only shows that.
## Opened from the bulletin board (`LogScreen.is_board`) it lists the daily tasks with claim buttons.

const HUD_PANEL := {
	"name": "ColonyLog", "when": "goals", "order": 2000, "takes": "set_tracker", "first_player": "bind",
	"gives": ["DepositList.colony_log", "PinnedPanel.colony_log"],
}
const WIDTH := 400.0
const MARGIN := float(UiSpace.M)  # distance from the screen edge
const TOP := 88.0  # below the help badge and the last-event chip
const BOTTOM_GAP := float(UiSpace.S)  # clearance above the bottom-right minimap
const BOTTOM := Minimap.FRAME_PX + Minimap.MARGIN_PX + StatusBlock.MAX_H + BOTTOM_GAP  # keeps the status and minimap clear
const PAD := UiSpace.M
const TITLE_SIZE := 21
const CHAPTER_SIZE := 13
const GOAL_SIZE := 15
const HINT_SIZE := 12
const ROW_GAP := UiSpace.S
const TICK_W := 22.0
const MEDAL_COLS := 11  # three rows of pins
const MEDAL_PIN_SIZE := 24.0
const MEDAL_GAP := UiSpace.S
const TABS: Array[String] = ["goals", "letters", "vents", "fish"]
const COL_DONE := Color(0.55, 0.95, 0.70)
const COL_MEDAL_LOCKED := Color(0.32, 0.36, 0.48, 0.55)
const COL_MEDAL_HIDDEN := Color(0.18, 0.21, 0.30, 0.65)
const COL_MEDAL_RIBBON := Color(0.28, 0.68, 0.76, 0.85)

var tracker: GoalTracker
var player: Player
var _box := VBoxContainer.new()
var _scroll := ScrollContainer.new()
var _scroll_box := VBoxContainer.new()
var _footer_box := VBoxContainer.new()
var claim_buttons := {}  # task index -> its Claim button, while the board is shown
var letter_buttons := {}  # letter index -> its Read button, while the letters tab is shown
var journal_tab := "goals"  # one of TABS
var medal_pins: Array[Control] = []  # one pin control per medal on the shelf
var _dirty := true
var _shown_board := ""  # "open:picked task:tab" the rows were built for


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size.x = WIDTH
	var margins := StyleBoxEmpty.new()
	margins.set_content_margin_all(PAD)
	add_theme_stylebox_override("panel", margins)
	_box.add_theme_constant_override("separation", ROW_GAP)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll_box.add_theme_constant_override("separation", ROW_GAP)
	_scroll_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_scroll_box)
	_footer_box.add_theme_constant_override("separation", ROW_GAP)
	_box.add_child(_scroll)
	_box.add_child(_footer_box)
	add_child(_box)


func bind(_world: World, p_player: Player) -> void:
	player = p_player


func set_tracker(t: GoalTracker) -> void:
	tracker = t
	t.changed.connect(func() -> void: _dirty = true)
	t.world.daily.changed.connect(func() -> void: _dirty = true)
	t.world.letters.changed.connect(func() -> void: _dirty = true)
	t.world.vents.changed.connect(func() -> void: _dirty = true)
	t.world.trade.changed.connect(func() -> void: _dirty = true)
	t.world.fish_discovered.connect(func(_item: String) -> void: _dirty = true)


func set_journal_tab(tab: String) -> void:
	if not tab in TABS:
		return
	if journal_tab != tab:
		journal_tab = tab
		_dirty = true


func _process(delta: float) -> void:
	var screen := player.screen as LogScreen if player != null else null
	var want := screen != null
	if want != visible:
		visible = want
		_dirty = true
	if not visible or tracker == null:
		return
	var board := "%s:%d:%s:%s" % [screen.is_board, screen.index, journal_tab, tracker.world.trade.is_visiting()]
	if board != _shown_board:
		_shown_board = board
		_dirty = true
	if _dirty:
		_dirty = false
		_rebuild(screen)
	var view := get_viewport_rect().size
	var max_h := maxf(160.0, view.y - TOP - BOTTOM)
	var fixed_h := float(PAD * 2) + _footer_box.get_combined_minimum_size().y
	for c in _box.get_children():
		if c != _scroll and c != _footer_box:
			fixed_h += c.get_combined_minimum_size().y + ROW_GAP
	if _footer_box.get_child_count() > 0:
		fixed_h += ROW_GAP
	var scroll_avail := maxf(60.0, max_h - fixed_h)
	var scroll_need := _scroll_box.get_combined_minimum_size().y
	_scroll.custom_minimum_size.y = minf(scroll_need, scroll_avail)
	size = Vector2(WIDTH, 0.0)  # shrink to the content (capped to max_h)
	position = Vector2(view.x - WIDTH - MARGIN, TOP)
	super._process(delta)


func _rebuild(screen: LogScreen) -> void:
	for c in _box.get_children():
		if c != _scroll and c != _footer_box:
			_box.remove_child(c)
			c.queue_free()
	for c in _scroll_box.get_children():
		_scroll_box.remove_child(c)
		c.queue_free()
	for c in _footer_box.get_children():
		_footer_box.remove_child(c)
		c.queue_free()
	claim_buttons.clear()
	letter_buttons.clear()
	medal_pins.clear()
	if screen.is_board:
		_rebuild_board(screen.index)
		return
	var title := MenuTheme.title_row("Colony log", TITLE_SIZE)
	_box.add_child(title)
	_box.move_child(title, 0)
	var tabs := _tab_row()
	_box.add_child(tabs)
	_box.move_child(tabs, 1)
	if journal_tab == "letters":
		_rebuild_letters()
		return
	if journal_tab == "vents":
		_rebuild_vents()
		return
	if journal_tab == "fish":
		_rebuild_fish()
		return
	_add_trade_offers()
	var open := tracker.current_chapter()
	for chapter in range(1, Goals.chapter_count() + 1):
		var chapter_name: String = Goals.CHAPTERS[chapter - 1]
		if chapter < open:
			_scroll_box.add_child(_chapter_line(chapter, chapter_name, "done on day %d" % tracker.chapter_day(chapter), COL_DONE))
		elif chapter == open:
			_scroll_box.add_child(_chapter_line(chapter, chapter_name, "", MenuTheme.SUN))
			for g in tracker.goals_shown(chapter):
				_scroll_box.add_child(_goal_row(g))
		elif chapter == open + 1:
			_scroll_box.add_child(_chapter_line(chapter, chapter_name, "locked", MenuTheme.DIM))
	var left_over := tracker.left_over_goals()
	if not left_over.is_empty():
		_scroll_box.add_child(MenuTheme.label("STILL OPEN", CHAPTER_SIZE, MenuTheme.TEAL, 2, 0.3))
		for g in left_over:
			_scroll_box.add_child(_goal_row(g))
	if open > Goals.chapter_count():
		_scroll_box.add_child(_wrapped("Every chapter is done. The colony is yours.", HINT_SIZE, MenuTheme.TEAL))
	_add_medal_shelf()
	_footer_box.add_child(_wrapped(InputSetup.with_keys("{toggle_log} or {cancel} to close"), HINT_SIZE - 1, MenuTheme.DIM))


## While the trade ship is down, its offers head the log.
func _add_trade_offers() -> void:
	var trade := tracker.world.trade
	if not trade.is_visiting():
		return
	_scroll_box.add_child(MenuTheme.label("TRADE SHIP AT THE PAD", CHAPTER_SIZE, MenuTheme.SUN, 2, 0.3))
	for offer: Dictionary in trade.offers():
		var done := "  (traded)" if trade.is_taken(offer.id) else ""
		var line := "%s → %s%s" % [Trade.amounts_text(offer.give), Trade.reward_text(offer), done]
		_scroll_box.add_child(_wrapped(line, HINT_SIZE, MenuTheme.TEAL))


func _tab_row() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UiSpace.S)
	var goals_btn := Button.new()
	goals_btn.text = "Goals"
	goals_btn.focus_mode = Control.FOCUS_NONE
	goals_btn.disabled = journal_tab == "goals"
	goals_btn.pressed.connect(func() -> void: set_journal_tab("goals"))
	row.add_child(goals_btn)
	var unread := tracker.world.letters.unread_count()
	var letters_btn := Button.new()
	letters_btn.text = "Letters (%d)" % unread if unread > 0 else "Letters"
	letters_btn.focus_mode = Control.FOCUS_NONE
	letters_btn.disabled = journal_tab == "letters"
	letters_btn.pressed.connect(func() -> void: set_journal_tab("letters"))
	row.add_child(letters_btn)
	var vents_btn := Button.new()
	vents_btn.text = "Vents"
	vents_btn.focus_mode = Control.FOCUS_NONE
	vents_btn.disabled = journal_tab == "vents"
	vents_btn.pressed.connect(func() -> void: set_journal_tab("vents"))
	row.add_child(vents_btn)
	var fish_btn := Button.new()
	fish_btn.text = "Fish"
	fish_btn.focus_mode = Control.FOCUS_NONE
	fish_btn.disabled = journal_tab == "fish"
	fish_btn.pressed.connect(func() -> void: set_journal_tab("fish"))
	row.add_child(fish_btn)
	return row


func _rebuild_vents() -> void:
	var lines := VentJournal.lines(tracker.world)
	if lines.is_empty():
		_scroll_box.add_child(_wrapped(VentJournal.EMPTY_TEXT, HINT_SIZE, MenuTheme.DIM))
	for line in lines:
		_scroll_box.add_child(_wrapped(line, GOAL_SIZE - 1, MenuTheme.TEXT))
	_footer_box.add_child(_wrapped(InputSetup.with_keys("{toggle_log} or {cancel} to close"), HINT_SIZE - 1, MenuTheme.DIM))


## Every species: where and when it bites once you have caught one, else only that it is out there.
func _rebuild_fish() -> void:
	for id: String in Items.FISH:
		var caught := tracker.world.caught_fish.has(id)
		_scroll_box.add_child(_wrapped(Items.item_name(id) if caught else "???", GOAL_SIZE, MenuTheme.TEXT if caught else MenuTheme.DIM))
		_scroll_box.add_child(_wrapped(fish_note(id) if caught else "Not caught yet", HINT_SIZE, MenuTheme.TEAL if caught else MenuTheme.DIM))
	_footer_box.add_child(_wrapped(InputSetup.with_keys("{toggle_log} or {cancel} to close"), HINT_SIZE - 1, MenuTheme.DIM))


static func fish_note(id: String) -> String:
	var water := "Lakes" if Items.FISH[id].region == WorldGen.Region.LAKE else "Ocean"
	return "%s  ·  bites %s" % [water, Fishing.window_text(id)]


func _rebuild_letters() -> void:
	var letters := tracker.world.letters
	if letters.delivered.is_empty():
		_scroll_box.add_child(_wrapped("No postcards from orbit yet. Check the mailbox after sunrise.", HINT_SIZE, MenuTheme.DIM))
		_footer_box.add_child(_wrapped(InputSetup.with_keys("{toggle_log} or {cancel} to close"), HINT_SIZE - 1, MenuTheme.DIM))
		return
	for i in letters.delivered.size():
		var id: String = letters.delivered[i]
		var data := Letters.entry(id)
		var is_new := not letters.is_read(id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", UiSpace.S)
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", UiSpace.TIGHT)
		var prefix := "[NEW] " if is_new else ""
		var title := "%sDay %d · %s" % [prefix, int(data.get("day", 1)), str(data.get("subject", "Postcard"))]
		col.add_child(_wrapped(title, GOAL_SIZE - 1, MenuTheme.SUN if is_new else MenuTheme.TEXT))
		var meta := str(data.get("sender", "Orbit"))
		var gift: Dictionary = data.get("gift", {})
		if not gift.is_empty():
			meta += "  ·  %s" % ("gift claimed" if letters.is_gift_claimed(id) else "gift inside")
		col.add_child(_wrapped(meta, HINT_SIZE, MenuTheme.DIM))
		row.add_child(col)
		var read_btn := Button.new()
		read_btn.text = "Read"
		read_btn.focus_mode = Control.FOCUS_NONE
		read_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		read_btn.pressed.connect(func() -> void: MailboxScreen.open(player, i))
		letter_buttons[i] = read_btn
		row.add_child(read_btn)
		_scroll_box.add_child(row)
	_footer_box.add_child(_wrapped(InputSetup.with_keys("{toggle_log} or {cancel} to close"), HINT_SIZE - 1, MenuTheme.DIM))


func _rebuild_board(picked: int) -> void:
	var daily := tracker.world.daily
	var title := MenuTheme.title_row("Bulletin board", TITLE_SIZE)
	_box.add_child(title)
	_box.move_child(title, 0)
	_scroll_box.add_child(MenuTheme.label("Streak: %d  (bonus every %d days)" % [daily.current_streak(), DailyTasks.STREAK_DAYS],
		CHAPTER_SIZE, MenuTheme.TEAL, 2, 0.3))
	for i in daily.tasks.size():
		_scroll_box.add_child(_task_row(daily, i, i == picked))
	_footer_box.add_child(_wrapped(InputSetup.with_keys("{up}/{down} pick, {use} claims, {cancel} closes"), HINT_SIZE - 1, MenuTheme.DIM))


func _task_row(daily: DailyTasks, index: int, picked: bool) -> Control:
	var task := daily.tasks[index]
	var done := DailyTasks.is_done(task)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UiSpace.S)
	var tick := Control.new()
	tick.custom_minimum_size = Vector2(TICK_W, TICK_W)
	tick.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	tick.draw.connect(_draw_tick.bind(tick, done))
	row.add_child(tick)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", UiSpace.TIGHT)
	var title := DailyTasks.text_of(task)
	if not done:
		title += "   %d / %d" % [task.progress, task.count]
	if picked:
		title = "> " + title
	col.add_child(_wrapped(title, GOAL_SIZE, MenuTheme.SUN if picked else MenuTheme.TEXT))
	var note := "Reward: " + Goals.reward_text(DailyTasks.row(task.id).reward)
	if task.claimed:
		note = "Claimed"
	elif daily.is_last_day(task):
		note += "  ·  last day"
	col.add_child(_wrapped(note, HINT_SIZE, MenuTheme.DIM))
	if DailyTasks.is_claimable(task):
		var button := Button.new()
		button.text = "Claim"
		button.focus_mode = Control.FOCUS_NONE  # Space is handled by the player, once
		button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		button.pressed.connect(LogScreen.claim_task.bind(player, index))
		claim_buttons[index] = button
		col.add_child(button)
	row.add_child(col)
	return row


func _chapter_line(chapter: int, chapter_name: String, note: String, color: Color) -> Control:
	var text := "Chapter %d  ·  %s" % [chapter, chapter_name]
	if note != "":
		text += ":  " + note
	var l := MenuTheme.label(text.to_upper() if note == "" else text, CHAPTER_SIZE, color, 2, 0.3)
	l.custom_minimum_size.x = WIDTH - PAD * 2.0 - UiSpace.M
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _goal_row(g: Dictionary) -> Control:
	var done := tracker.is_done(g.id)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UiSpace.S)
	var tick := Control.new()
	tick.custom_minimum_size = Vector2(TICK_W, TICK_W)
	tick.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	tick.draw.connect(_draw_tick.bind(tick, done))
	row.add_child(tick)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", UiSpace.TIGHT)
	var count := Goals.count_of(g)
	var title := InputSetup.with_keys(g.title)
	if count > 1 and not done:
		title += "   %d / %d" % [tracker.progress_of(g), count]
	col.add_child(_wrapped(title, GOAL_SIZE, MenuTheme.DIM if done else MenuTheme.TEXT))
	if not done:
		col.add_child(_wrapped(InputSetup.with_keys(tracker.hint_of(g)), HINT_SIZE, MenuTheme.DIM))
		var reward := Goals.reward_of(g)
		if not reward.is_empty():
			col.add_child(_wrapped("Reward: " + Goals.reward_text(reward), HINT_SIZE, MenuTheme.SUN))
	row.add_child(col)
	return row


func _wrapped(text: String, font_size: int, color: Color) -> Label:
	var l := MenuTheme.label(text, font_size, color, 1)
	l.custom_minimum_size.x = WIDTH - PAD * 2.0 - TICK_W - UiSpace.S - UiSpace.M
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _draw_tick(ci: Control, done: bool) -> void:
	var c := Vector2(TICK_W, TICK_W) * 0.5 + Vector2(0, 1)
	ci.draw_arc(c, 8.0, 0.0, TAU, 20, COL_DONE if done else Color(MenuTheme.SUN, 0.6), 1.5, true)
	if done:
		ci.draw_circle(c, 8.0, Color(COL_DONE, 0.25))
		ci.draw_polyline(PackedVector2Array([c + Vector2(-4, 0), c + Vector2(-1, 3), c + Vector2(4, -3)]), COL_DONE, 2.0, true)


func _add_medal_shelf() -> void:
	var header := MenuTheme.label("MEDALS  ·  %d / %d" % [tracker.medal_count(), Medals.MEDALS.size()],
		CHAPTER_SIZE, MenuTheme.SUN, 2, 0.3)
	header.custom_minimum_size.x = WIDTH - PAD * 2.0
	_footer_box.add_child(header)
	var grid := GridContainer.new()
	grid.columns = MEDAL_COLS
	grid.add_theme_constant_override("h_separation", MEDAL_GAP)
	grid.add_theme_constant_override("v_separation", MEDAL_GAP)
	for m: Dictionary in Medals.MEDALS:
		var earned := tracker.is_medal_done(str(m.id))
		var hidden := Medals.is_hidden(m)
		var pin := Control.new()
		pin.name = "Medal_" + str(m.id)
		pin.custom_minimum_size = Vector2(MEDAL_PIN_SIZE, MEDAL_PIN_SIZE)
		pin.mouse_filter = Control.MOUSE_FILTER_PASS
		pin.tooltip_text = Medals.tooltip_for(m, earned)
		pin.draw.connect(_draw_medal_pin.bind(pin, earned, hidden))
		grid.add_child(pin)
		medal_pins.append(pin)
	_footer_box.add_child(grid)


func _draw_medal_pin(ci: Control, earned: bool, hidden: bool) -> void:
	var c := Vector2(MEDAL_PIN_SIZE, MEDAL_PIN_SIZE) * 0.5
	var r := MEDAL_PIN_SIZE * 0.36
	if earned:
		var ribbon_l := PackedVector2Array([c + Vector2(-4, r - 2), c + Vector2(-6, r + 4), c + Vector2(-1, r + 2)])
		var ribbon_r := PackedVector2Array([c + Vector2(4, r - 2), c + Vector2(6, r + 4), c + Vector2(1, r + 2)])
		ci.draw_colored_polygon(ribbon_l, COL_MEDAL_RIBBON)
		ci.draw_colored_polygon(ribbon_r, COL_MEDAL_RIBBON)
		ci.draw_circle(c, r, Color(MenuTheme.SUN, 0.95))
		ci.draw_arc(c, r, 0.0, TAU, 24, Color(1.0, 0.94, 0.72), 1.5, true)
		ci.draw_arc(c, r * 0.65, 0.0, TAU, 20, Color(0.55, 0.34, 0.10, 0.65), 1.0, true)
		var star := PackedVector2Array([
			c + Vector2(0, -4.5), c + Vector2(1.4, -1.4), c + Vector2(4.5, 0),
			c + Vector2(1.4, 1.4), c + Vector2(0, 4.5), c + Vector2(-1.4, 1.4),
			c + Vector2(-4.5, 0), c + Vector2(-1.4, -1.4),
		])
		ci.draw_colored_polygon(star, Color(0.32, 0.18, 0.04, 0.9))
	elif hidden:
		ci.draw_circle(c, r, COL_MEDAL_HIDDEN)
		ci.draw_arc(c, r, 0.0, TAU, 20, Color(0.32, 0.36, 0.46, 0.45), 1.2, true)
	else:
		ci.draw_circle(c, r, Color(0.14, 0.17, 0.26, 0.7))
		ci.draw_arc(c, r, 0.0, TAU, 20, COL_MEDAL_LOCKED, 1.4, true)
		ci.draw_circle(c, r * 0.28, Color(0.38, 0.42, 0.54, 0.45))
