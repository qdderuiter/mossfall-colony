class_name ColonyLog
extends GlassPanel
## The Colony log, opened with L: the open chapter's goals with ticks and one-line hints, finished
## chapters folded into a line, the next chapter as a locked line. Sits on the right edge, never
## pauses the game. The player owns the open flag (`Player.log_open`); this panel only shows it.
## Opened from the bulletin board (`Player.board_open`) it lists the daily tasks with claim buttons.

const WIDTH := 400.0
const MARGIN := 16.0  # distance from the screen edge
const TOP := 100.0  # below the clock and power readout
const BOTTOM := 100.0  # leaves the inventory bar free
const PAD := 22
const TITLE_SIZE := 22
const CHAPTER_SIZE := 14
const GOAL_SIZE := 17
const HINT_SIZE := 14
const ROW_GAP := 6
const TICK_W := 22.0
const COL_DONE := Color(0.55, 0.95, 0.70)

var tracker: GoalTracker
var player: Player
var _box := VBoxContainer.new()
var claim_buttons := {}  # task index -> its Claim button, while the board is shown
var letter_buttons := {}  # letter index -> its Read button, while the letters tab is shown
var journal_tab := "goals"  # "goals" or "letters"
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
	add_child(_box)


func set_tracker(t: GoalTracker) -> void:
	tracker = t
	t.changed.connect(func() -> void: _dirty = true)
	t.world.daily.changed.connect(func() -> void: _dirty = true)
	t.world.letters.changed.connect(func() -> void: _dirty = true)


func set_journal_tab(tab: String) -> void:
	if tab != "goals" and tab != "letters":
		return
	if journal_tab != tab:
		journal_tab = tab
		_dirty = true


func _process(delta: float) -> void:
	var want := player != null and player.log_open
	if want != visible:
		visible = want
		_dirty = true
	if not visible or tracker == null:
		return
	var board := "%s:%d:%s" % [player.board_open, player.board_index, journal_tab]
	if board != _shown_board:
		_shown_board = board
		_dirty = true
	if _dirty:
		_dirty = false
		_rebuild()
	var view := get_viewport_rect().size
	size = Vector2(WIDTH, 0.0)  # shrink to the content
	position = Vector2(view.x - WIDTH - MARGIN, TOP)
	super._process(delta)


func _rebuild() -> void:
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	claim_buttons.clear()
	letter_buttons.clear()
	if player.board_open:
		_rebuild_board()
		return
	_box.add_child(MenuTheme.title_row("Colony log", TITLE_SIZE))
	_box.add_child(_tab_row())
	if journal_tab == "letters":
		_rebuild_letters()
		return
	var open := tracker.current_chapter()
	for chapter in range(1, Goals.chapter_count() + 1):
		var chapter_name: String = Goals.CHAPTERS[chapter - 1]
		if chapter < open:
			_box.add_child(_chapter_line(chapter, chapter_name, "done on day %d" % tracker.chapter_day(chapter), COL_DONE))
		elif chapter == open:
			_box.add_child(_chapter_line(chapter, chapter_name, "", MenuTheme.SUN))
			for g in Goals.in_chapter(chapter):
				_box.add_child(_goal_row(g))
		elif chapter == open + 1:
			_box.add_child(_chapter_line(chapter, chapter_name, "locked", MenuTheme.DIM))
	var left_over := tracker.left_over_goals()
	if not left_over.is_empty():
		_box.add_child(MenuTheme.label("STILL OPEN", CHAPTER_SIZE, MenuTheme.TEAL, 2, 0.3))
		for g in left_over:
			_box.add_child(_goal_row(g))
	if open > Goals.chapter_count():
		_box.add_child(_wrapped("Every chapter is done. The colony is yours.", HINT_SIZE, MenuTheme.TEAL))
	_box.add_child(_wrapped("L or Esc to close", HINT_SIZE - 1, MenuTheme.DIM))


func _tab_row() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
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
	return row


func _rebuild_letters() -> void:
	var letters := tracker.world.letters
	if letters.delivered.is_empty():
		_box.add_child(_wrapped("No postcards from orbit yet. Check the mailbox after sunrise.", HINT_SIZE, MenuTheme.DIM))
		_box.add_child(_wrapped("L or Esc to close", HINT_SIZE - 1, MenuTheme.DIM))
		return
	for i in letters.delivered.size():
		var id: String = letters.delivered[i]
		var data := Letters.entry(id)
		var is_new := not letters.is_read(id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 1)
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
		read_btn.pressed.connect(func() -> void: player.open_mailbox(i))
		letter_buttons[i] = read_btn
		row.add_child(read_btn)
		_box.add_child(row)
	_box.add_child(_wrapped("L or Esc to close", HINT_SIZE - 1, MenuTheme.DIM))


func _rebuild_board() -> void:
	var daily := tracker.world.daily
	_box.add_child(MenuTheme.title_row("Bulletin board", TITLE_SIZE))
	_box.add_child(MenuTheme.label("Streak: %d  (bonus every %d days)" % [daily.current_streak(), DailyTasks.STREAK_DAYS],
		CHAPTER_SIZE, MenuTheme.TEAL, 2, 0.3))
	for i in daily.tasks.size():
		_box.add_child(_task_row(daily, i))
	_box.add_child(_wrapped("W/S pick, Space claims, Esc closes", HINT_SIZE - 1, MenuTheme.DIM))


func _task_row(daily: DailyTasks, index: int) -> Control:
	var task := daily.tasks[index]
	var done := DailyTasks.is_done(task)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var tick := Control.new()
	tick.custom_minimum_size = Vector2(TICK_W, TICK_W)
	tick.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	tick.draw.connect(_draw_tick.bind(tick, done))
	row.add_child(tick)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	var title := DailyTasks.text_of(task)
	if not done:
		title += "   %d / %d" % [task.progress, task.count]
	if index == player.board_index:
		title = "> " + title
	col.add_child(_wrapped(title, GOAL_SIZE, MenuTheme.SUN if index == player.board_index else MenuTheme.TEXT))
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
		button.pressed.connect(player.claim_task.bind(index))
		claim_buttons[index] = button
		col.add_child(button)
	row.add_child(col)
	return row


func _chapter_line(chapter: int, chapter_name: String, note: String, color: Color) -> Control:
	var text := "Chapter %d  ·  %s" % [chapter, chapter_name]
	if note != "":
		text += ":  " + note
	var l := MenuTheme.label(text.to_upper() if note == "" else text, CHAPTER_SIZE, color, 2, 0.3)
	l.custom_minimum_size.x = WIDTH - PAD * 2.0
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _goal_row(g: Dictionary) -> Control:
	var done := tracker.is_done(g.id)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var tick := Control.new()
	tick.custom_minimum_size = Vector2(TICK_W, TICK_W)
	tick.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	tick.draw.connect(_draw_tick.bind(tick, done))
	row.add_child(tick)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	var count := Goals.count_of(g)
	var title: String = g.title
	if count > 1 and not done:
		title += "   %d / %d" % [tracker.progress_of(g), count]
	col.add_child(_wrapped(title, GOAL_SIZE, MenuTheme.DIM if done else MenuTheme.TEXT))
	if not done:
		col.add_child(_wrapped(g.hint, HINT_SIZE, MenuTheme.DIM))
		if g.has("reward"):
			col.add_child(_wrapped("Reward: " + Goals.reward_text(g.reward), HINT_SIZE, MenuTheme.SUN))
	row.add_child(col)
	return row


func _wrapped(text: String, font_size: int, color: Color) -> Label:
	var l := MenuTheme.label(text, font_size, color, 1)
	l.custom_minimum_size.x = WIDTH - PAD * 2.0 - TICK_W - 8.0
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _draw_tick(ci: Control, done: bool) -> void:
	var c := Vector2(TICK_W, TICK_W) * 0.5 + Vector2(0, 1)
	ci.draw_arc(c, 8.0, 0.0, TAU, 20, COL_DONE if done else Color(MenuTheme.SUN, 0.6), 1.5, true)
	if done:
		ci.draw_circle(c, 8.0, Color(COL_DONE, 0.25))
		ci.draw_polyline(PackedVector2Array([c + Vector2(-4, 0), c + Vector2(-1, 3), c + Vector2(4, -3)]), COL_DONE, 2.0, true)
