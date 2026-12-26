class_name GoalOverlay
extends Control
## The goal line in the HUD's top-left corner (#988): the next goal and `2 / 5` when it counts, opened by a click or
## `toggle_goal` into its hint and the chapter's goals. A goal that asks for a building shows its icon and cost under
## the title. A finished goal ticks the line in teal with its reward under
## it, and the goal that closes a chapter also names it across the view. Medals and milestones queue on the same line.
## Under all of those stands how far the Signal spire is (#854), until the signal is out.
## Real-time, so it keeps running while the game is paused.

const HUD_PANEL := {
	"name": "GoalOverlay", "when": "goals", "order": 1900, "takes": "set_tracker",
	"gets": {"settler_card": "SettlerCard", "recipe_book": "RecipeBook", "world_map": "WorldMap", "icons": "ModelIcons"},
	"gives": ["AlertStrip.goal_overlay"], "toggle": "toggle_goal",
}
const POS := Vector2(16.0, 14.0)
const WIDTH := 360.0
const PAD := Vector2(12.0, 8.0)
const BELOW_GAP := 10.0  # what the HUD keeps free under the line, see `bottom`
const SHADE_ALPHA := 0.62  # at the left edge of the folded line; it fades out to the right
const OPEN_ALPHA := 0.8
const OPEN_END_ALPHA := 0.55
const TITLE_FONT := 17
const COUNT_FONT := 14
const CHAPTER_FONT := 13
const ROW_FONT := 14
const REWARD_FONT := 14
const SPIRE_FONT := 14
const HINT_GAP := 6.0
const ROW_GAP := 4.0
const TICK_W := 24.0  # the tick or ring before a goal, with its gap
const CHEVRON_W := 14.0
const BUILD_ICON := 28.0  # the asked building's icon
const COST_ICON := 20.0  # a material's icon beside its have/need
const SLIDE_SECONDS := 0.45  # the line slides in when the goal changes
const SLIDE_DIST := 14.0  # px it drops
const REFRESH_SECONDS := 0.1  # real seconds between looks at the goal: nothing signals when a counter moves
const TOAST_SECONDS := 3.5
const TOAST_FADE := 0.3
const BAND_Y := 150.0  # top of the chapter title
const BAND_H := 108.0
const BAND_FONT := 34
const BAND_SUB_FONT := 15
const CHAPTER_DONE := "Chapter complete"
const NEXT_CHAPTER := "Next chapter: %s"
const AT_POD := "at the crash pod"

var tracker: GoalTracker
var icons: ModelIcons  # set by the HUD; the cost rows draw without pictures until then
var settler_card: SettlerCard  # set by the HUD; the line folds while the card is open
var recipe_book: RecipeBook  # set by the HUD, as are the next three; the line hides under them
var world_map: WorldMap
var stats_panel: StatsPanel
var help_panel: HelpPanel
var stand_in: Control  # what stands in the line's place, the tutorial's lesson card
var open_choice: Variant = null  # true or false once the player opened or folded the line
var toasts: Array[Dictionary] = []  # {text, reward, detail, chapter, age}; the first one is showing
var _shown_id := ""
var _slide := 1.0
var _since_draw := 0.0
var _rect := Rect2()  # the line as last laid out; no area when there is nothing to show
var _costs: Array[Dictionary] = []  # `build_costs` of the goal as last laid out
var _drawn_layout := []  # `_layout_state()` at the last redraw
var _hit := Control.new()


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hit.name = "LineButton"
	_hit.mouse_filter = Control.MOUSE_FILTER_STOP  # a click on the line must not mine behind it
	_hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_hit.gui_input.connect(_on_line_input)
	add_child(_hit)


func set_tracker(t: GoalTracker) -> void:
	tracker = t
	t.goal_done.connect(_on_goal_done)
	t.medal_earned.connect(_on_medal_earned)


## The headline of the notice on the line ("" when none).
func toast_text() -> String:
	return toasts[0].text if not toasts.is_empty() else ""


## Queues a notice on the line: `text` with a teal tick, `reward` and `detail` under it, and `chapter` (1-based)
## when it closes that chapter.
func show_toast(text: String, reward := "", detail := "", chapter := 0) -> void:
	toasts.append({"text": text, "reward": reward, "detail": detail, "chapter": chapter, "age": 0.0})


## Opens or folds the line.
func toggle() -> void:
	open_choice = not _wants_open()
	queue_redraw()


## Whether the line shows its hint and the chapter's goals now. It folds for the build menu, a building's panel and
## the settler card.
func is_open() -> bool:
	return _wants_open() and not _menu_open() and not _card_open()


## y under the line, or under what stands in its place, for what the HUD puts below it.
func bottom() -> float:
	if is_instance_valid(stand_in) and stand_in.is_visible_in_tree():
		return stand_in.position.y + stand_in.size.y
	return _rect.end.y if _rect.has_area() else POS.y - BELOW_GAP


## Where the line (or the notice on it) is drawn; no area when nothing is.
func line_rect() -> Rect2:
	return _rect if visible else Rect2()


## Whether a chapter's title is across the view.
func chapter_title_up() -> bool:
	return _band_chapter() > 0


## The first y free for something centred that spans `left` to `right`: under the chapter title while it shows, and
## under the line only when they share a column.
func clear_y(left: float, right: float) -> float:
	var y := BAND_Y + BAND_H if _band_chapter() > 0 else 0.0
	if left < POS.x + WIDTH and right > POS.x:
		y = maxf(y, bottom())
	return y


static func chapter_name(chapter: int) -> String:
	return Goals.CHAPTERS[chapter - 1]


## The chapter `g` closes by being done, or 0.
func closes_chapter(g: Dictionary) -> int:
	var chapter: int = g.get("chapter", 0)
	if chapter == 0 or Goals.is_optional(g) or tracker.chapters_closed.has(str(chapter)):
		return 0
	return chapter if tracker.current_chapter() > chapter else 0


func _on_goal_done(g: Dictionary, reward: Dictionary) -> void:
	var gain := "" if reward.is_empty() else "+" + Goals.reward_text(reward)
	show_toast(InputSetup.with_keys(g.title), gain, "" if gain == "" else AT_POD, closes_chapter(g))


func _on_medal_earned(m: Dictionary) -> void:
	show_toast("Medal earned: " + str(m.name))


func _on_line_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		Sfx.trigger("ui_click")
		toggle()


func _wants_open() -> bool:
	if open_choice != null:
		return open_choice
	return tracker != null and tracker.current_chapter() == 1


func _process(delta: float) -> void:
	_since_draw += delta
	var covered := is_covered()
	self_modulate.a = 0.0 if covered else 1.0
	var layout := _layout_state()
	if _slide < 1.0 or not toasts.is_empty() or _since_draw >= REFRESH_SECONDS or layout != _drawn_layout:
		_since_draw = 0.0
		_drawn_layout = layout
		relayout()
	_slide = minf(_slide + delta / SLIDE_SECONDS, 1.0)
	if not toasts.is_empty() and not covered:  # a notice waits until it can be read
		toasts[0].age += delta
		if toasts[0].age >= TOAST_SECONDS:
			toasts.remove_at(0)


## What the line's size follows. A change shows on the same frame.
func _layout_state() -> Array:
	return [get_viewport_rect().size, is_open(), toasts.size(), _menu_open(), _card_open(), is_covered(), GameSettings.hint_font_px()]


## Measures the line again, places its click target and redraws.
func relayout() -> void:
	queue_redraw()
	_rect = Rect2()
	_hit.visible = false
	if tracker == null:
		return
	var goal := tracker.next_goal()
	_costs = build_costs(goal)
	var id: String = goal.get("id", "")
	if id != _shown_id:
		_shown_id = id
		_slide = 0.0
	if not toasts.is_empty():
		_rect = Rect2(POS, Vector2(WIDTH, _notice(toasts[0], false)))
	elif not goal.is_empty():
		var head := _head_height(goal)
		_rect = Rect2(POS, Vector2(WIDTH, _open_body(goal, false, head) if is_open() else head + PAD.y * 2.0))
		_hit.visible = not is_covered()
		_hit.position = POS
		_hit.size = Vector2(WIDTH, head + PAD.y * 2.0)
	if _shows_spire():
		if not _rect.has_area():
			_rect = Rect2(POS, Vector2(WIDTH, PAD.y))  # no goal left: the spire line stands alone
		_rect.size.y += _spire_line_height() + PAD.y
	if _card_open() and settler_card.get_rect().intersects(_rect):
		_rect = Rect2()  # a short view: the card has the corner
		_hit.visible = false


func _draw() -> void:
	if _rect.has_area():
		if not toasts.is_empty():
			_notice(toasts[0], true)
		elif not tracker.next_goal().is_empty():
			_draw_line(tracker.next_goal())
		else:
			_draw_shade(SHADE_ALPHA, 0.0)
		if _shows_spire():
			var at := Vector2(POS.x + PAD.x, _rect.end.y - PAD.y - _spire_line_height())
			_paragraph(spire_text(), at, -1.0, SPIRE_FONT, MenuTheme.TEAL, true)
	if _band_chapter() > 0:
		_draw_band(_band_chapter())


## "Signal: 12/33 parts" until the signal is out, then "".
func spire_text() -> String:
	var spire := tracker.world.find_building(SignalSpire.ID) as SignalSpire
	return spire.goal_text() if spire != null else ""


## The spire line folds for the same things as the goal line, so a building's panel keeps its full height.
func _shows_spire() -> bool:
	return spire_text() != "" and not _menu_open() and not _card_open()


func _spire_line_height() -> float:
	return MenuTheme.font(1, 0.2).get_height(SPIRE_FONT)


## What `goal` asks you to build: [{id, costs: Buildings.cost_lines}], one per building, counted over this screen's
## player's bag and the storages as the build menu does.
func build_costs(goal: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if goal.is_empty():
		return out
	var ids := Goals.buildings_of(goal)
	if ids.is_empty():
		return out
	for p: Player in get_tree().get_nodes_in_group("players"):
		if p.owns_screen:
			var sources := p.count_sources()
			for id in ids:
				out.append({"id": id, "costs": Buildings.lines_for(_price_of(id, p.world), p.inventory, sources)})
			break
	return out


## What building `id` still costs; for the Signal spire, which stands already, the repair of its base. A home tier is
## no build menu card: it costs the upgrades up from the highest tier below it that stands, or from the first.
func _price_of(id: String, world: World) -> Dictionary:
	if Buildings.menu_ids().has(id) or Buildings.is_fixed(id):
		return Buildings.cost_of(id)
	var total := {}
	var at := id
	var base := Blueprint.base_id(id)
	while at != base:
		for prev: String in Buildings.DEFS:
			var up := Buildings.upgrade_of(prev)
			if up.get("to", "") != at:
				continue
			for item: String in up.cost:
				total[item] = int(total.get(item, 0)) + int(up.cost[item])
			at = prev
			break
		if world.find_building(at) != null:
			break
	return Buildings.price(total)


## What stands at the end of the line: `2 / 5`, or how long until the storm the goal waits for.
func _counter(goal: Dictionary) -> String:
	var count := Goals.count_of(goal)
	return "%d / %d" % [tracker.progress_of(goal), count] if count > 1 else tracker.countdown_of(goal)


func _title_width(goal: Dictionary) -> float:
	var counter := _counter(goal)
	var font := MenuTheme.font(1, 0.2)
	var count_w := font.get_string_size(counter, HORIZONTAL_ALIGNMENT_LEFT, -1, COUNT_FONT).x + 8.0 if counter != "" else 0.0
	return WIDTH - PAD.x * 2.0 - count_w - CHEVRON_W - 8.0


func _head_height(goal: Dictionary) -> float:
	var font := MenuTheme.font(1, 0.2)
	return _title_height(goal) + _cost_block(Vector2.ZERO, false)


func _title_height(goal: Dictionary) -> float:
	var font := MenuTheme.font(1, 0.2)
	return font.get_multiline_string_size(InputSetup.with_keys(goal.title), HORIZONTAL_ALIGNMENT_LEFT, _title_width(goal), TITLE_FONT).y


## One row per asked building: its icon, then each material's icon and have/need, wrapping when long. Returns the height.
func _cost_block(at: Vector2, paint: bool, alpha := 1.0) -> float:
	var font := MenuTheme.font(1, 0.2)
	var right := at.x + WIDTH - PAD.x * 2.0
	var line_h := maxf(COST_ICON, font.get_height(ROW_FONT))
	var y := at.y
	for row in _costs:
		y += HINT_GAP
		if paint and icons != null:
			draw_texture_rect(icons.icon_for(row.id), Rect2(Vector2(at.x, y), Vector2.ONE * BUILD_ICON), false, Color(1, 1, 1, alpha))
		var x := at.x + BUILD_ICON + UiSpace.S
		var line_y := y + (BUILD_ICON - line_h) * 0.5
		var rows_end := y + BUILD_ICON
		for line: Dictionary in row.costs:
			var have := str(line.have)
			var need := "/%d" % line.need
			var have_w := font.get_string_size(have, HORIZONTAL_ALIGNMENT_LEFT, -1, ROW_FONT).x
			var w := COST_ICON + UiSpace.TIGHT + have_w + font.get_string_size(need, HORIZONTAL_ALIGNMENT_LEFT, -1, ROW_FONT).x
			if x + w > right:
				x = at.x + BUILD_ICON + UiSpace.S
				line_y = rows_end + UiSpace.TIGHT
				rows_end = line_y + line_h
			if paint:
				if icons != null:
					draw_texture_rect(icons.icon_for(line.item), Rect2(Vector2(x, line_y + (line_h - COST_ICON) * 0.5), Vector2.ONE * COST_ICON), false, Color(1, 1, 1, alpha))
				var text_at := Vector2(x + COST_ICON + UiSpace.TIGHT, line_y + (line_h - font.get_height(ROW_FONT)) * 0.5)
				_paragraph(have, text_at, -1.0, ROW_FONT, Color(MenuTheme.TEXT if line.ok else MenuTheme.CORAL, alpha), true)
				_paragraph(need, text_at + Vector2(have_w, 0.0), -1.0, ROW_FONT, Color(MenuTheme.DIM if line.ok else MenuTheme.CORAL, alpha), true)
			x += w + UiSpace.M
		y = rows_end
	return y - at.y


func _draw_shade(alpha: float, end_alpha: float) -> void:
	MenuTheme.draw_fade_box(self, _rect, UiSpace.RADIUS_HUD, Color(MenuTheme.HUD_SHADE, alpha), Color(MenuTheme.HUD_SHADE, end_alpha))


## Wrapped text with its top at `y`, outlined so it reads on grass; returns its height.
func _paragraph(text: String, at: Vector2, width: float, font_size: int, col: Color, paint: bool) -> float:
	var font := MenuTheme.font(1, 0.2)
	var h := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, width, font_size).y
	if paint:
		var base := at + Vector2(0.0, font.get_ascent(font_size))
		draw_multiline_string_outline(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, width, font_size, -1, 4, Color(MenuTheme.HUD_SHADE, col.a * 0.7))
		draw_multiline_string(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, width, font_size, -1, col)
	return h


func _draw_line(goal: Dictionary) -> void:
	var open := is_open()
	_draw_shade(OPEN_ALPHA if open else SHADE_ALPHA, OPEN_END_ALPHA if open else 0.0)
	var k := 1.0 - pow(1.0 - _slide, 3.0)
	var at := POS + PAD - Vector2(0.0, (1.0 - k) * SLIDE_DIST)
	var title_w := _title_width(goal)
	_paragraph(InputSetup.with_keys(goal.title), at, title_w, TITLE_FONT, Color(MenuTheme.TEXT, k), true)
	var font := MenuTheme.font(1, 0.2)
	var counter := _counter(goal)
	var right := POS.x + WIDTH - PAD.x
	var mid := at.y + font.get_height(TITLE_FONT) * 0.5
	_draw_chevron(Vector2(right - CHEVRON_W * 0.5, mid), open, Color(MenuTheme.DIM, k))
	if counter != "":
		var w := font.get_string_size(counter, HORIZONTAL_ALIGNMENT_LEFT, -1, COUNT_FONT).x
		draw_string(font, Vector2(right - CHEVRON_W - 8.0 - w, mid + COUNT_FONT * 0.35), counter,
			HORIZONTAL_ALIGNMENT_LEFT, -1, COUNT_FONT, Color(MenuTheme.TEAL, k))
	_cost_block(at + Vector2(0.0, _title_height(goal)), true, k)
	if open:
		_open_body(goal, true, _head_height(goal))


## The opened part: chapter and its count, hint, and the chapter's other goals. Returns the line's whole height.
func _open_body(goal: Dictionary, paint: bool, head: float) -> float:
	var x := POS.x + PAD.x
	var w := WIDTH - PAD.x * 2.0
	var y := POS.y + PAD.y + head + HINT_GAP
	var chapter := mini(tracker.current_chapter(), Goals.chapter_count())
	var rows := tracker.goals_shown(chapter)
	var required := rows.filter(func(g: Dictionary) -> bool: return not Goals.is_optional(g))
	var done := required.filter(func(g: Dictionary) -> bool: return tracker.is_done(g.id))
	y += _paragraph("%s   %d / %d" % [chapter_name(chapter), done.size(), required.size()], Vector2(x, y), w, CHAPTER_FONT, MenuTheme.SUN, paint) + HINT_GAP
	var hint: String = InputSetup.with_keys(tracker.hint_of(goal))
	var waiting := waiting_note(tracker)
	if waiting != "":
		hint += ("\n" if hint != "" else "") + waiting
	if tracker.world != null and not tracker.world.survey_map.has_map():
		hint += ("\n" if hint != "" else "") + SurveyMap.HINT
	if hint != "":
		y += _paragraph(hint, Vector2(x, y), w, hint_font_size(), MenuTheme.TEXT, paint) + HINT_GAP
	if paint:
		draw_line(Vector2(x, y), Vector2(x + w, y), Color(1, 1, 1, 0.14), 1.0)
	y += HINT_GAP
	for g: Dictionary in rows:
		if g.id == goal.id:
			continue
		var ticked := tracker.is_done(g.id)
		var title := InputSetup.with_keys(g.title) + (" (optional)" if Goals.is_optional(g) else "")
		if paint:
			_draw_tick(Vector2(x + 8.0, y + 10.0), ticked)
		y += _paragraph(title, Vector2(x + TICK_W, y), w - TICK_W, ROW_FONT, MenuTheme.DIM if ticked else MenuTheme.TEXT, paint) + ROW_GAP
	return y + PAD.y - POS.y


## The finished goal (or medal, or milestone) on the line. Returns its height.
func _notice(t: Dictionary, paint: bool) -> float:
	if paint:
		_draw_shade(SHADE_ALPHA, 0.0)
	var age: float = t.age
	var fade := clampf(minf(age / TOAST_FADE, (TOAST_SECONDS - age) / TOAST_FADE), 0.0, 1.0)
	var x := POS.x + PAD.x
	var w := WIDTH - PAD.x * 2.0
	var y := POS.y + PAD.y
	if paint:
		_draw_tick(Vector2(x + 8.0, y + 12.0), true)
	y += _paragraph(t.text, Vector2(x + TICK_W, y), w - TICK_W, TITLE_FONT, Color(MenuTheme.TEXT, fade), paint)
	if t.reward != "":
		var font := MenuTheme.font(1, 0.2)
		var reward_w := font.get_string_size(t.reward, HORIZONTAL_ALIGNMENT_LEFT, -1, REWARD_FONT).x
		_paragraph(t.reward, Vector2(x + TICK_W, y + HINT_GAP), -1.0, REWARD_FONT, Color(MenuTheme.TEAL, fade), paint)
		y += _paragraph(t.detail, Vector2(x + TICK_W + reward_w + 6.0, y + HINT_GAP), -1.0, REWARD_FONT, Color(MenuTheme.TEXT, fade), paint) + HINT_GAP
	return y + PAD.y - POS.y


func _draw_tick(c: Vector2, ticked: bool) -> void:
	if ticked:
		draw_polyline(PackedVector2Array([c + Vector2(-6, 0), c + Vector2(-2, 4), c + Vector2(6, -5)]), MenuTheme.TEAL, 2.4, true)
	else:
		draw_arc(c, 4.5, 0.0, TAU, 20, MenuTheme.DIM, 1.6, true)


func _draw_chevron(c: Vector2, up: bool, col: Color) -> void:
	var dir := -1.0 if up else 1.0
	draw_polyline(PackedVector2Array([c + Vector2(-5, -2.5 * dir), c + Vector2(0, 2.5 * dir), c + Vector2(5, -2.5 * dir)]), col, 2.0, true)


func _band_chapter() -> int:
	return int(toasts[0].chapter) if not toasts.is_empty() else 0


## The chapter title across the view: what was finished and what comes next (none after the last chapter).
func _draw_band(chapter: int) -> void:
	var view_w := get_viewport_rect().size.x
	var age: float = toasts[0].age
	var fade := clampf(minf(age / TOAST_FADE, (TOAST_SECONDS - age) / TOAST_FADE), 0.0, 1.0)
	var clear := Color(MenuTheme.HUD_SHADE, 0.0)
	var dark := Color(MenuTheme.HUD_SHADE, 0.78 * fade)
	MenuTheme.draw_fade_box(self, Rect2(0.0, BAND_Y, view_w * 0.32, BAND_H), 0.0, clear, dark)
	draw_rect(Rect2(view_w * 0.32, BAND_Y, view_w * 0.36, BAND_H), dark)
	MenuTheme.draw_fade_box(self, Rect2(view_w * 0.68, BAND_Y, view_w * 0.32, BAND_H), 0.0, dark, clear)
	for y: float in [BAND_Y, BAND_Y + BAND_H]:
		draw_line(Vector2(view_w * 0.3, y), Vector2(view_w * 0.7, y), Color(MenuTheme.TEAL, 0.5 * fade), 1.0)
	var font := MenuTheme.font(2, 0.3)
	draw_string(font, Vector2(0.0, BAND_Y + 30.0), CHAPTER_DONE, HORIZONTAL_ALIGNMENT_CENTER, view_w, BAND_SUB_FONT, Color(MenuTheme.TEAL, fade))
	draw_string(font, Vector2(0.0, BAND_Y + 70.0), chapter_name(chapter), HORIZONTAL_ALIGNMENT_CENTER, view_w, BAND_FONT, Color(MenuTheme.TEXT, fade))
	if chapter < Goals.chapter_count():
		draw_string(font, Vector2(0.0, BAND_Y + 96.0), NEXT_CHAPTER % chapter_name(chapter + 1), HORIZONTAL_ALIGNMENT_CENTER, view_w, BAND_SUB_FONT, Color(MenuTheme.TEXT, fade))


## Pixel font size currently used for the goal hint (follows GameSettings.hint_text_size).
func hint_font_size() -> int:
	return GameSettings.hint_font_px()


## "Already done, waiting on this chapter: ..." when something from the next chapter is already built, else "".
static func waiting_note(t: GoalTracker) -> String:
	for g in Goals.in_chapter(t.current_chapter() + 1):
		if g.check.kind in ["build", "build_any", "spire_base"] and not t.is_done(g.id) and t.progress_of(g) >= Goals.count_of(g):
			return "Already done, waiting on this chapter: %s" % InputSetup.with_keys(g.title)
	return ""


## Whether a large panel is open over the line's corner.
func is_covered() -> bool:
	for panel: Control in [recipe_book, world_map, stats_panel, help_panel]:
		if is_instance_valid(panel) and panel.visible:
			return true
	return false


func _card_open() -> bool:
	return is_instance_valid(settler_card) and settler_card.visible


## Is this screen's own build menu or panel of a building open?
func _menu_open() -> bool:
	for p: Player in get_tree().get_nodes_in_group("players"):
		if p.owns_screen and (p.build_state == Player.BuildState.MENU or p.screen is BuildingScreen):
			return true
	return false
