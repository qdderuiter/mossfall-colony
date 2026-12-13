class_name BuildMenu
extends Control
## The build panel one player opens with B: one flat panel of big cards (picture, name, cost) in
## four plain groups. It lists only what the colony can use now: affordable cards are bright, the
## others are dimmed with the missing items in red. Choosing a card starts placement at once, and
## placing goes on until Esc. Drawn in code like the rest of the HUD. It never pauses the game.

const COLS := 5  # cards per row
const CARD_W := 128.0
const CARD_H := 122.0
const ICON := 52.0
const MARGIN := 16.0  # distance from the screen edge
const TOP := 48.0  # below the top HUD row
const BOTTOM := 100.0  # leaves the inventory bar free
const PAD := 12.0
const GAP := 8.0
const TITLE_H := 28.0
const HEADER_H := 22.0  # the group label above each row of cards
const FOOT_H := 80.0  # info text of the focused card and the key hints
const SCROLL_STEP := 60.0  # pixels per mouse wheel notch
const FONT_TITLE := 18
const FONT_NAME := 16
const FONT_BODY := 14
const FONT_MIN := 12  # names shrink to this to fit a card
const MAX_COST_LINES := 3

const COL_TEXT := Color(0.94, 0.98, 1.0)
const COL_DIM := Color(0.94, 0.98, 1.0, 0.6)
const COL_OK := Color(0.55, 0.95, 0.60)
const COL_SHORT := Color(1.0, 0.50, 0.42)
const SHORT_ALPHA := 0.5  # opacity of a card the colony can't pay for yet
const HINT_TEXT := "Arrows choose   Space place   R rotate   X remove   Z zones   Esc leave"

var player: Player
var icons: ModelIcons  # set by the HUD; swatches are drawn without it
var focus := 0  # index into card_ids()
var _scroll := 0.0  # pixels the cards are scrolled up


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	visible = false
	set_process_input(true)


func _process(_delta: float) -> void:
	var is_open := player != null and player.build_state == Player.BuildState.MENU
	if is_open != visible:
		visible = is_open
		if is_open:
			_clamp_focus()
	if not visible:
		return
	_place_panel()
	_follow_focus()
	queue_redraw()


func _place_panel() -> void:
	var view := get_viewport_rect().size
	var side_right := player.player_index == 2
	var width := panel_width()
	size = Vector2(width, minf(_content_height(), view.y - TOP - BOTTOM))
	position = Vector2(view.x - width - MARGIN if side_right else MARGIN, TOP)


## As wide as the fullest row of cards (at least four columns, at most COLS).
func panel_width() -> float:
	var widest := 4
	var counts := {}
	for e in entries():
		counts[e.group] = counts.get(e.group, 0) + 1
		widest = maxi(widest, mini(counts[e.group], COLS))
	return 2.0 * PAD + widest * CARD_W + (widest - 1) * GAP


func _cards_top() -> float:
	return PAD + TITLE_H


func _content_height() -> float:
	return _cards_top() + _layout().height + FOOT_H + PAD


# --- Model -----------------------------------------------------------------

## What the panel lists now, in group order: [{id, group, locked, affordable, missing}].
## Locked buildings and ones not revealed yet are left out; unaffordable ones stay, dimmed.
func entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if player == null or player.world == null:
		return out
	for group in Buildings.CATEGORIES:
		for id in Buildings.in_category(group):
			if not Buildings.is_listed(id, player.world.seen_items):
				continue
			var missing := Buildings.missing_text(id, player.inventory)
			out.append({"id": id, "group": group, "locked": false, "affordable": missing == "", "missing": missing})
	return out


func card_ids() -> Array[String]:
	var out: Array[String] = []
	for e in entries():
		out.append(e.id)
	return out


## Is this building still locked behind an item the colony has not seen yet?
func is_locked(id: String) -> bool:
	return player != null and player.world != null and not Buildings.is_unlocked(id, player.world.seen_items)


func focused_id() -> String:
	var ids := card_ids()
	return ids[focus] if focus >= 0 and focus < ids.size() else ""


## Index of the first card of group `g` (wrapping through the groups that have cards); focus is moved there.
func jump_group(step: int) -> void:
	var list := entries()
	if list.is_empty():
		return
	var groups: Array[String] = []
	for e in list:
		if not e.group in groups:
			groups.append(e.group)
	var cur := groups.find(list[clampi(focus, 0, list.size() - 1)].group)
	var target := groups[posmod(cur + step, groups.size())]
	for i in list.size():
		if list[i].group == target:
			focus = i
			break


func move_focus(dx: int, dy: int) -> void:
	var n := card_ids().size()
	if n == 0:
		return
	if dy == 0:
		focus = posmod(focus + dx, n)
		return
	var rects: Array[Rect2] = _layout().rects
	var cur: Rect2 = rects[clampi(focus, 0, n - 1)]
	var best := -1
	for i in n:
		var r := rects[i]
		if (r.position.y - cur.position.y) * dy <= 0.0:
			continue  # not in the wanted direction
		if best < 0:
			best = i
			continue
		var b := rects[best]
		var dist_y := absf(r.position.y - cur.position.y)
		var best_y := absf(b.position.y - cur.position.y)
		if dist_y < best_y - 1.0 or (absf(dist_y - best_y) <= 1.0 and absf(r.position.x - cur.position.x) < absf(b.position.x - cur.position.x)):
			best = i
	if best >= 0:
		focus = best


func _clamp_focus() -> void:
	focus = clampi(focus, 0, maxi(card_ids().size() - 1, 0))


## Scrolls so the focused card is fully inside the visible area.
func _follow_focus() -> void:
	var lay := _layout()
	var view_h := size.y - _cards_top() - FOOT_H - PAD
	var max_scroll := maxf(lay.height - view_h, 0.0)
	if focus >= 0 and focus < lay.rects.size():
		var r: Rect2 = lay.rects[focus]
		if r.position.y - HEADER_H < _scroll:
			_scroll = r.position.y - HEADER_H
		elif r.end.y > _scroll + view_h:
			_scroll = r.end.y - view_h
	_scroll = clampf(_scroll, 0.0, max_scroll)


## Polled by the player while the panel is open. Returns the chosen building id, or "".
func handle_input(prefix: String) -> String:
	var next := Input.is_action_just_pressed(prefix + "next")
	if next:
		jump_group(1)
	elif Input.is_action_just_pressed(prefix + "prev"):
		jump_group(-1)
	if Input.is_action_just_pressed(prefix + "left"):
		move_focus(-1, 0)
	if Input.is_action_just_pressed(prefix + "right"):
		move_focus(1, 0)
	if Input.is_action_just_pressed(prefix + "up"):
		move_focus(0, -1)
	if Input.is_action_just_pressed(prefix + "down"):
		move_focus(0, 1)
	# E is both "next group" and "use" for player 1: the jump wins that frame.
	if Input.is_action_just_pressed(prefix + "use") and not next:
		return _pick(focused_id())
	return ""


## The id if it can be chosen; a locked building says what unlocks it instead. A building the
## colony can't pay for yet can still be picked: the ghost then says what is missing.
func _pick(id: String) -> String:
	if id != "" and is_locked(id):
		player.message.emit(Buildings.unlock_hint(id, player.world.seen_items))
		return ""
	return id


func _gui_input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion != null:
		var hit := _card_at(motion.position)
		if hit >= 0:
			focus = hit
		return
	var click := event as InputEventMouseButton
	if click == null or not click.pressed:
		return
	if click.button_index == MOUSE_BUTTON_WHEEL_UP:
		_scroll = maxf(_scroll - SCROLL_STEP, 0.0)
	elif click.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		_scroll += SCROLL_STEP  # clamped in _follow_focus
	elif click.button_index == MOUSE_BUTTON_LEFT:
		var card_hit := _card_at(click.position)
		if card_hit >= 0:
			focus = card_hit
			var id := _pick(focused_id())
			if id != "":
				player.start_placing(id)


# --- Layout ----------------------------------------------------------------

## Card rectangles (panel coordinates, unscrolled, indexed like card_ids()), the group labels
## [{text, y}] and the height of all of it. Every group starts a new row.
func _layout() -> Dictionary:
	var rects: Array[Rect2] = []
	var headers: Array[Dictionary] = []
	var y := 0.0
	var group := ""
	var col := 0
	for e in entries():
		if e.group != group:
			if col > 0:
				y += CARD_H + GAP
			group = e.group
			col = 0
			headers.append({"text": Buildings.CATEGORY_NAMES[group], "y": y})
			y += HEADER_H
		elif col == COLS:
			col = 0
			y += CARD_H + GAP
		rects.append(Rect2(Vector2(PAD + col * (CARD_W + GAP), _cards_top() + y), Vector2(CARD_W, CARD_H)))
		col += 1
	if col > 0:
		y += CARD_H
	return {"rects": rects, "headers": headers, "height": y}


## Rect of card `i` as drawn now (scrolled).
func _card_rect(i: int) -> Rect2:
	var r: Rect2 = _layout().rects[i]
	r.position.y -= _scroll
	return r


func _card_at(pos: Vector2) -> int:
	var rects: Array[Rect2] = _layout().rects
	if pos.y > size.y - FOOT_H - PAD:
		return -1
	for i in rects.size():
		var r := rects[i]
		r.position.y -= _scroll
		if r.has_point(pos):
			return i
	return -1


# --- Drawing ---------------------------------------------------------------

func _glass(radius: int, bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.anti_aliasing = true
	return sb


func _draw() -> void:
	if player == null:
		return
	var accent := player.accent_color
	var font := ThemeDB.fallback_font
	draw_style_box(_glass(14, Color(0.04, 0.07, 0.10, 0.88), accent * Color(1, 1, 1, 0.45)), Rect2(Vector2.ZERO, size))
	var list := entries()
	var lay := _layout()
	var foot_y := size.y - FOOT_H - PAD
	# Cards and group labels scroll; a strip over the panel's top and bottom keeps them off the title and footer.
	if list.is_empty():
		draw_string(font, Vector2(PAD, _cards_top() + 28.0), "Nothing to build yet", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_NAME, COL_DIM)
	for h: Dictionary in lay.headers:
		var hy: float = _cards_top() + h.y - _scroll
		if hy >= _cards_top() - 2.0 and hy + HEADER_H <= foot_y + 2.0:
			draw_string(font, Vector2(PAD + 2.0, hy + 17.0), String(h.text).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_BODY, accent.lightened(0.3))
	for i in list.size():
		var r := _card_rect(i)
		if r.position.y >= _cards_top() - 2.0 and r.end.y <= foot_y + 2.0:
			_draw_card(list[i], r, i == focus, accent)
	if lay.height > foot_y - _cards_top():
		draw_string(font, Vector2(size.x - PAD - 60.0, PAD + 18.0), "scroll", HORIZONTAL_ALIGNMENT_RIGHT, 60.0, FONT_BODY, COL_DIM)
	draw_style_box(_glass(0, Color(0.04, 0.07, 0.10, 0.96), Color(0, 0, 0, 0)), Rect2(0, 0, size.x, _cards_top() - 4.0))
	draw_string(font, Vector2(PAD, PAD + 18.0), "BUILD", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_TITLE, COL_TEXT)
	draw_style_box(_glass(0, Color(0.04, 0.07, 0.10, 0.96), Color(0, 0, 0, 0)), Rect2(2, foot_y + 2.0, size.x - 4.0, FOOT_H + PAD - 2.0))
	_draw_footer(focused_id(), foot_y, accent)


func _draw_footer(id: String, y: float, accent: Color) -> void:
	var font := ThemeDB.fallback_font
	draw_line(Vector2(PAD, y + 2.0), Vector2(size.x - PAD, y + 2.0), accent * Color(1, 1, 1, 0.25), 1.0)
	var inner := size.x - 2.0 * PAD
	if id != "":
		var d := Buildings.def(id)
		var size_cells := Buildings.size_of(id, 0)
		var power := Buildings.power_of(id)
		var power_text := "" if power == 0.0 else ("   makes %d power" % roundi(power) if power > 0.0 else "   uses %d power" % roundi(-power))
		draw_string(font, Vector2(PAD, y + 20.0), "%s   %dx%d%s" % [d.name, size_cells.x, size_cells.y, power_text], HORIZONTAL_ALIGNMENT_LEFT, inner, FONT_BODY + 1, COL_TEXT)
		draw_multiline_string(font, Vector2(PAD, y + 38.0), String(d.get("info", "")), HORIZONTAL_ALIGNMENT_LEFT, inner, FONT_BODY - 1, 2, COL_DIM)
	draw_string(font, Vector2(PAD, y + FOOT_H - 2.0), HINT_TEXT, HORIZONTAL_ALIGNMENT_LEFT, inner, FONT_BODY - 1, COL_DIM)


func _fit_font(text: String, width: float, start: int) -> int:
	var font := ThemeDB.fallback_font
	var fs := start
	while fs > FONT_MIN and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
		fs -= 1
	return fs


func _draw_card(e: Dictionary, r: Rect2, focused: bool, accent: Color) -> void:
	var font := ThemeDB.fallback_font
	var id: String = e.id
	var ok: bool = e.affordable
	var fade := Color(1, 1, 1, 1.0 if ok else SHORT_ALPHA)  # cards the colony can't pay for are dimmed
	var border := accent if focused else (COL_OK * Color(1, 1, 1, 0.45) if ok else Color(1, 1, 1, 0.10))
	var sb := _glass(10, Color(0.13, 0.19, 0.24, 0.96) if focused else Color(0.08, 0.11, 0.15, 0.9), border)
	if focused:
		sb.set_border_width_all(2)
	draw_style_box(sb, r)
	_draw_icon(id, Rect2(r.position + Vector2((r.size.x - ICON) / 2.0, 5.0), Vector2.ONE * ICON), fade)
	var y := r.position.y + 5.0 + ICON + 15.0
	var name_text: String = Buildings.def(id).name
	var name_fs := _fit_font(name_text, r.size.x - 8.0, FONT_NAME)
	draw_string(font, Vector2(r.position.x, y), name_text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, name_fs, COL_TEXT * fade)
	y += 17.0
	var lines := Buildings.cost_lines(id, player.inventory)
	for k in mini(lines.size(), MAX_COST_LINES):
		var line: Dictionary = lines[k]
		# "8 Regolith" when there is enough, "3/8 Regolith" in red when not.
		var text := "%d %s" % [line.need, line.name] if line.ok else "%d/%d %s" % [line.have, line.need, line.name]
		var fs := _fit_font(text, r.size.x - 12.0, FONT_BODY)
		draw_string(font, Vector2(r.position.x + 6.0, y), text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 12.0, fs, COL_TEXT if line.ok else COL_SHORT)
		y += 15.0


## The building's picture: its rendered model, or a colour swatch while that is not ready.
func _draw_icon(id: String, r: Rect2, fade: Color) -> void:
	if icons != null:
		draw_texture_rect(icons.icon_for(id), r, false, fade)
		return
	var sb := _glass(10, Buildings.def(id).color * fade, Buildings.def(id).color.lightened(0.3) * fade)
	draw_style_box(sb, r)
