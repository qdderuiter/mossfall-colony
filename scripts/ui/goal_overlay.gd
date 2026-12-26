class_name GoalOverlay
extends Control
## The HUD's goal chip under the top bar (the next goal and `2 / 5` when it counts), the amber toast that replaces it
## when a goal is finished, and under those the line that says how far the Signal spire is (#854). Sunrise-orbit style,
## see MenuTheme. Real-time, so it keeps running while the game is paused.

const LINE_GAP := 6.0  # px under the top bar's clusters, or under its status chip
const PILL_RADIUS := 10
const SCREEN_MARGIN := 16.0  # kept free at both sides of a narrow view
const LINE_H := 30.0
const LINE_MAX_W := 520.0
const LINE_PAD := 12.0
const GOAL_LABEL := "Goal"
const LABEL_GAP := 8.0
const TITLE_FONT := 16
const COUNT_FONT := 14
const SLIDE_SECONDS := 0.45  # the line slides in when the goal changes
const SLIDE_DIST := 14.0  # px it drops
const HINT_GAP := 4.0  # px between the title row and the how-to line
const HINT_TEXT_ALPHA := 0.75
const REFRESH_SECONDS := 0.1  # real seconds between looks at the goal: nothing signals when a counter moves
const TOAST_SECONDS := 3.0
const TOAST_FADE := 0.5
const TOAST_Y := TopBar.TOP + TopBar.HEIGHT + LINE_GAP  # where the chip sits, unless the top bar reaches lower
const TOAST_FONT := 19
const TOAST_H := 34.0
const TOAST_PAD := 22.0  # px each side of the text
const TOAST_RISE := 6.0  # px it drops while fading in
const SPIRE_FONT := 14
const SPIRE_H := 24.0
const SPIRE_GAP := 4.0  # px between the goal chip and the spire line
const COL_LINE_BG := Color(0.06, 0.07, 0.16, 0.82)
const COL_TOAST_TEXT := Color(0.14, 0.08, 0.04)
const COL_TOAST_END := Color(1.0, 0.83, 0.5)

var tracker: GoalTracker
var top_bar: TopBar  # set by the HUD; the chip sits centred under it
var toasts: Array[Dictionary] = []  # {text, age}; the first one is showing
var _shown_id := ""
var _slide := 1.0
var _since_draw := 0.0
var _bottom := TOAST_Y
var _drawn_layout := []  # `_layout_state()` at the last redraw


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_tracker(t: GoalTracker) -> void:
	tracker = t
	t.goal_done.connect(_on_goal_done)
	t.medal_earned.connect(_on_medal_earned)


## The text of the toast on screen ("" when none).
func toast_text() -> String:
	return toasts[0].text if not toasts.is_empty() else ""


func show_toast(text: String) -> void:
	toasts.append({"text": text, "age": 0.0})


func _on_goal_done(g: Dictionary, reward: Dictionary) -> void:
	var text: String = "Goal done: " + InputSetup.with_keys(g.title)
	if not reward.is_empty():
		text += "   +" + Goals.reward_text(reward) + " at the crash pod"
	show_toast(text)


func _on_medal_earned(m: Dictionary) -> void:
	show_toast("Medal earned: " + str(m.name))


func _process(delta: float) -> void:
	_since_draw += delta
	var layout := _layout_state()
	if _slide < 1.0 or not toasts.is_empty() or _since_draw >= REFRESH_SECONDS or layout != _drawn_layout:
		_since_draw = 0.0
		_drawn_layout = layout
		queue_redraw()
	_slide = minf(_slide + delta / SLIDE_SECONDS, 1.0)
	if not toasts.is_empty():
		toasts[0].age += delta
		if toasts[0].age >= TOAST_SECONDS:
			toasts.remove_at(0)


## What the chip's place and size follow. A change shows on the same frame, so the chip never trails the top bar.
func _layout_state() -> Array:
	return [get_viewport_rect().size, _centre_x(), top_y(), _menu_open()]


## y of the chip's top edge: LINE_GAP under everything the top bar shows.
func top_y() -> float:
	return top_bar.bottom() + LINE_GAP if is_instance_valid(top_bar) else TOAST_Y


## y under the chip as last drawn, for what the HUD places below it.
func bottom() -> float:
	return _bottom


func _centre_x() -> float:
	return top_bar.position.x + top_bar.size.x * 0.5 if is_instance_valid(top_bar) else get_viewport_rect().size.x * 0.5


func _draw() -> void:
	if tracker == null:
		return
	var goal := tracker.next_goal()
	var id: String = goal.get("id", "")
	if id != _shown_id:
		_shown_id = id
		_slide = 0.0
	if not toasts.is_empty():
		_draw_toast(toasts[0])  # takes the chip's place
	elif not goal.is_empty():
		_draw_line(goal)
	else:
		_bottom = top_y()
	_draw_spire_line()


## "Signal: 12/33 parts" until the signal is out, then "".
func spire_text() -> String:
	var spire := tracker.world.find_building(SignalSpire.ID) as SignalSpire
	return spire.goal_text() if spire != null else ""


## The line under whatever the chip's place holds now. It moves `_bottom` down, so the HUD keeps clear of it.
func _draw_spire_line() -> void:
	var text := spire_text()
	if text == "":
		return
	var font := MenuTheme.font(1, 0.2)
	var text_w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, SPIRE_FONT).x
	var r := pill_rect(text_w + LINE_PAD * 2.0, SPIRE_H)
	r.position.y = _bottom + SPIRE_GAP
	_bottom = r.end.y
	_draw_pill(r, COL_LINE_BG, Color(MenuTheme.TEAL, 0.4))
	draw_string(font, Vector2(r.position.x, r.position.y + SPIRE_H * 0.5 + SPIRE_FONT * 0.35), text,
		HORIZONTAL_ALIGNMENT_CENTER, r.size.x, SPIRE_FONT, MenuTheme.TEAL)


## The chip's box at rest for a content width of `w`, centred under the top bar and kept inside the view.
func pill_rect(w: float, h: float) -> Rect2:
	var view_w := get_viewport_rect().size.x
	var fit_w := minf(w, view_w - SCREEN_MARGIN * 2.0)
	var x := clampf(_centre_x() - fit_w * 0.5, SCREEN_MARGIN, view_w - SCREEN_MARGIN - fit_w)
	return Rect2(x, top_y(), fit_w, h)


func _draw_pill(r: Rect2, bg: Color, border: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(PILL_RADIUS)
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.anti_aliasing = true
	draw_style_box(sb, r)


## Pixel font size currently used for the goal hint line (follows GameSettings.hint_text_size).
func hint_font_size() -> int:
	return GameSettings.hint_font_px()


## Height in pixels of the hint line box for `hint` at `max_w`.
func hint_box_height(hint: String, max_w: float) -> float:
	if hint == "":
		return 0.0
	var font := MenuTheme.font(1, 0.2)
	return font.get_multiline_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, max_w, hint_font_size()).y + HINT_GAP


func _draw_line(goal: Dictionary) -> void:
	var font := MenuTheme.font(1, 0.2)
	var title := InputSetup.with_keys(goal.title)
	var count := Goals.count_of(goal)
	var counter := "%d / %d" % [tracker.progress_of(goal), count] if count > 1 else ""
	var slide_k := 1.0 - pow(1.0 - _slide, 3.0)
	var label_w := font.get_string_size(GOAL_LABEL, HORIZONTAL_ALIGNMENT_LEFT, -1, TITLE_FONT).x + LABEL_GAP
	var title_w := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, TITLE_FONT).x
	var count_w := font.get_string_size(counter, HORIZONTAL_ALIGNMENT_LEFT, -1, COUNT_FONT).x + 12.0 if counter != "" else 0.0
	var natural_w := minf(LINE_PAD * 2.0 + label_w + title_w + count_w, LINE_MAX_W)
	var hint: String = "" if _menu_open() else InputSetup.with_keys(Goals.hint_of(goal))  # the build menu covers the area and has its own help
	var waiting := waiting_note(tracker)
	if hint != "" and waiting != "":
		hint += "\n" + waiting
	var w := pill_rect(LINE_MAX_W if hint != "" else natural_w, LINE_H).size.x
	var hint_font := hint_font_size()
	var hint_size := Vector2.ZERO
	if hint != "":
		hint_size = font.get_multiline_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, w - 2.0 * LINE_PAD, hint_font)
	var h := LINE_H + (hint_size.y + HINT_GAP if hint != "" else 0.0)
	var r := pill_rect(w, h)
	_bottom = r.end.y
	r.position.y -= (1.0 - slide_k) * SLIDE_DIST
	var a := slide_k
	_draw_pill(r, Color(COL_LINE_BG, COL_LINE_BG.a * a), Color(MenuTheme.SUN, 0.4 * a))
	var x := r.position.x + LINE_PAD
	var base := r.position.y + LINE_H * 0.5 + TITLE_FONT * 0.35
	draw_string(font, Vector2(x, base), GOAL_LABEL, HORIZONTAL_ALIGNMENT_LEFT, -1, TITLE_FONT, Color(MenuTheme.SUN, a))
	x += label_w
	draw_string(font, Vector2(x, base), title, HORIZONTAL_ALIGNMENT_LEFT, w - (x - r.position.x) - count_w - LINE_PAD, TITLE_FONT, Color(MenuTheme.TEXT, a))
	if counter != "":
		draw_string(font, Vector2(r.end.x - LINE_PAD - count_w + 12.0, base), counter, HORIZONTAL_ALIGNMENT_LEFT, -1, COUNT_FONT, Color(MenuTheme.TEAL, a))
	if hint != "":
		draw_multiline_string(font, Vector2(r.position.x + LINE_PAD, r.position.y + LINE_H - 2.0 + hint_font), hint,
			HORIZONTAL_ALIGNMENT_LEFT, w - 2.0 * LINE_PAD, hint_font, -1, Color(MenuTheme.TEXT, HINT_TEXT_ALPHA * a))


## "Already done, waiting on this chapter: ..." when something from the next chapter is already built, else "".
static func waiting_note(t: GoalTracker) -> String:
	for g in Goals.in_chapter(t.current_chapter() + 1):
		if g.check.kind in ["build", "build_any", "spire_base"] and not t.is_done(g.id) and t.progress_of(g) > 0:
			return "Already done, waiting on this chapter: %s" % InputSetup.with_keys(g.title)
	return ""


## Is this screen's own build menu open (it sits under the goal line, so the how-to line steps aside)?
func _menu_open() -> bool:
	for p: Player in get_tree().get_nodes_in_group("players"):
		if p.owns_screen and p.build_state == Player.BuildState.MENU:
			return true
	return false


func _draw_toast(t: Dictionary) -> void:
	var font := MenuTheme.font(1, 0.3)
	var text: String = t.text
	var age: float = t.age
	var fade := minf(minf(age / TOAST_FADE, (TOAST_SECONDS - age) / TOAST_FADE), 1.0)
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, TOAST_FONT).x
	var r := pill_rect(tw + TOAST_PAD * 2.0, TOAST_H)
	_bottom = r.end.y
	r.position.y -= (1.0 - fade) * TOAST_RISE
	_draw_pill(r, Color(MenuTheme.SUN, fade), Color(COL_TOAST_END, fade))
	draw_string(font, Vector2(r.position.x, r.position.y + TOAST_H * 0.5 + TOAST_FONT * 0.35), text,
		HORIZONTAL_ALIGNMENT_CENTER, r.size.x, TOAST_FONT, Color(COL_TOAST_TEXT, fade))
