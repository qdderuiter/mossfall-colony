class_name BuildMenu
extends Control
## The build dock one player opens with B: grouped grids instead of one long scrolling row (#446).
## It sits in the bottom-left corner (player 2: bottom-right). Each group (Gather, Make, Power, Base)
## has a clickable tab (switchable with mouse or Q/E) and lays its cards out from the left edge in rows
## of COLUMNS, so no card moves between tabs (#585). An info strip above the tabs shows the focused card's
## name, size, power, full have/need cost, and description. Keys 1-9 pick the nth card in the open
## group. Affordable cards are bright; unaffordable ones are dimmed with the first missing item in
## red. Drawn in code like the rest of the HUD. It never pauses the game.

const CARD_W := 84.0
const CARD_H := 84.0
const ICON := 40.0
const MARGIN := float(UiSpace.M)  # distance from the screen edge
const BOTTOM := 84.0  # leaves the inventory bar free
const PAD := float(UiSpace.S)
const GAP := float(UiSpace.TIGHT)  # between cards in the grid
const COLUMNS := 6  # cards per row; six fit inside DOCK_MIN_W
const RESERVED_ROWS := 2  # the dock keeps this height on every tab, so it does not jump on a tab switch
const TAB_H := 28.0  # height of the group tabs row
const TAB_GAP := float(UiSpace.S)  # gap between tab buttons
const TAB_PAD_X := float(UiSpace.S)  # horizontal padding inside each tab
const SECTION_GAP := float(UiSpace.TIGHT)  # vertical gap between info strip, tabs, grid, and paint strip
const INFO_H := 38.0  # the info strip of the focused card (2 lines: name/cost + description)
const PAINT_ROW_H := 22.0  # bottom paint toggle/swatch bar (#244, #577)
const PAINT_SWATCH_SIZE := 20.0
const PAINT_GAP := float(UiSpace.TIGHT)
const PAINT_TOGGLE_W := 52.0  # compact Paint toggle chip when collapsed
const PAINT_RESET_W := 54.0
const DOCK_MIN_W := 600.0  # minimum rendered dock width so the info strip reads cleanly
const DOCK_H := PAD + INFO_H + SECTION_GAP + TAB_H + SECTION_GAP + (RESERVED_ROWS * CARD_H + (RESERVED_ROWS - 1) * GAP) + SECTION_GAP + PAINT_ROW_H + PAD
const MAX_HOTKEYS := 9  # keys 1-9 pick the nth card in the open group
const FONT_LABEL := 11
const FONT_TAB := 13
const FONT_NAME := 13
const FONT_INFO := 13
const FONT_TITLE := 15
const FONT_MIN := 9  # names shrink to this to fit a card, then get an ellipsis
const STATUS_DOT := 4.0  # radius of the "ready" dot

const COL_TEXT := Color(0.94, 0.98, 1.0)
const COL_DIM := Color(0.94, 0.98, 1.0, 0.6)
const COL_OK := Color(0.55, 0.95, 0.60)
const COL_SHORT := Color(1.0, 0.50, 0.42)
const SHORT_ALPHA := 0.5  # opacity of a card the colony can't pay for yet
const INFO_LINE_H := 17.0  # baseline distance between the two info header lines
const HINT_ACTIONS := {"use": "place", "rotate": "rotate", "cancel": "leave"}  # action -> verb, shown after the move hint
const PAD_HINT_NAMES := {JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_RIGHT_STICK: "RS"}  # the pad's HINT_ACTIONS buttons
const HINT_SEPARATOR := "  ·  "

## Keys that pick the nth card: the number row for player 1, the keypad for player 2.
const DIGIT_KEYS := {
	1: [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9],
	2: [KEY_KP_1, KEY_KP_2, KEY_KP_3, KEY_KP_4, KEY_KP_5, KEY_KP_6, KEY_KP_7, KEY_KP_8, KEY_KP_9],
}

var player: Player
var icons: ModelIcons  # set by the HUD; swatches are drawn without it
var focus := 0  # index into card_ids() (the full unlocked list)
## px kept free under the dock: the HUD raises it over a wrapped inventory bar, and a dock above the minimap raises it too.
var bottom := BOTTOM:
	get:
		return maxf(bottom, _minimap_clearance)
var _minimap_clearance := 0.0  # set by _place_dock
var paint_expanded := false  # paint bar collapses to one compact button unless expanded or painting (#577)
var _digit_down: Array[bool] = []  # last polled state of the number keys, for "just pressed"


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	visible = false
	set_process_input(true)


func _process(_delta: float) -> void:
	var is_open := player != null and player.build_state == Player.BuildState.MENU
	# This screen's own dock covers the settler card's corner, so only the one asked for last stays open.
	var card: SettlerCard = get_parent().get("settler_card") if player != null and player.owns_screen else null
	if is_open and visible and card != null and card.visible:
		player.close_build()
		is_open = false
	if is_open != visible:
		visible = is_open
		if is_open:
			_clamp_focus()
			paint_expanded = false
			_digit_down = _poll_digits()  # a key held while opening is not a pick
			Sfx.trigger("build_open")
			if card != null:
				card.close()
		else:
			Sfx.trigger("build_close")
	if not visible:
		return
	_place_dock()
	queue_redraw()


## Bottom-left corner above the inventory bar; player 2's dock mirrors to the right edge.
func _place_dock(view := get_viewport_rect().size) -> void:
	size.x = minf(dock_width(), view.x - 2.0 * MARGIN)
	var x := view.x - size.x - MARGIN if player.player_index == 2 else MARGIN
	_minimap_clearance = _clearance_over_minimap(view, x, x + size.x)
	size.y = minf(dock_height(), view.y - bottom - MARGIN)
	position = Vector2(x, view.y - bottom - size.y)


## px above the screen bottom that clears the minimap when the dock spans its columns (`left` to `right`), else 0.
func _clearance_over_minimap(view: Vector2, left: float, right: float) -> float:
	var hud := get_parent()
	var minimap: Minimap = hud.get("minimap")
	if minimap == null or not minimap.visible:
		return 0.0
	var map: Rect2 = hud.call("minimap_rect", view)
	if right <= map.position.x or left >= map.end.x:
		return 0.0
	return view.y - map.position.y + GAP


## Width needed by the active group's grid (at least DOCK_MIN_W so the info strip reads comfortably).
func dock_width() -> float:
	return maxf(DOCK_MIN_W, 2.0 * PAD + _layout().width)


## Height needed by the info strip, tab row, grid rows (at least RESERVED_ROWS), and paint swatch bar.
func dock_height() -> float:
	var lay := _layout()
	return _grid_top() + float(lay.height) + SECTION_GAP + PAINT_ROW_H + PAD


# --- Model -----------------------------------------------------------------

## All listed buildings in group order: [{id, group, locked, affordable, missing}].
## Locked buildings and ones not revealed yet are left out; unaffordable ones stay, dimmed.
func entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if player == null or player.world == null:
		return out
	var sources := player.count_sources()
	for group in Buildings.CATEGORIES:
		for id in Buildings.in_category(group):
			if not Buildings.is_listed(id, player.world.seen_items) or not _has_upgrade_base(id):
				continue
			if Buildings.is_reward(id) and player.world.colony.wishes.earned(id) == 0:
				continue
			var missing := Buildings.missing_text(id, player.inventory, sources)
			out.append({"id": id, "group": group, "locked": false, "affordable": missing == "", "missing": missing})
	return out


## An upgrade card (see Buildings.upgrade_from) shows once a building it grows from, or an upgraded one, stands.
func _has_upgrade_base(id: String) -> bool:
	var base := Buildings.upgrade_from(id)
	return base == "" or player.world.find_building(base) != null or player.world.find_building(id) != null


func card_ids() -> Array[String]:
	var out: Array[String] = []
	for e in entries():
		out.append(e.id)
	return out


## Non-empty group ids in Buildings.CATEGORIES order.
func group_ids() -> Array[String]:
	var groups: Array[String] = []
	for e in entries():
		var g: String = e.group
		if not g in groups:
			groups.append(g)
	return groups


## Currently open group id (derived from the focused card so focus and tab always stay in sync).
func active_group() -> String:
	var list := entries()
	if list.is_empty():
		return ""
	return String(list[clampi(focus, 0, list.size() - 1)].group)


## Entries belonging only to the currently open group.
func open_entries() -> Array[Dictionary]:
	var grp := active_group()
	var out: Array[Dictionary] = []
	if grp == "":
		return out
	for e in entries():
		if String(e.group) == grp:
			out.append(e)
	return out


## Building ids in the currently open group.
func open_card_ids() -> Array[String]:
	var out: Array[String] = []
	for e in open_entries():
		out.append(e.id)
	return out


## Global index in `entries()` of the `local_idx`th card of the open group.
func _global_index_of(group_id: String, local_idx: int) -> int:
	var seen := 0
	var list := entries()
	for i in list.size():
		if String(list[i].group) == group_id:
			if seen == local_idx:
				return i
			seen += 1
	return -1


## Switches the open tab to `group_id` and focuses its first card.
func set_group(group_id: String) -> void:
	var list := entries()
	for i in list.size():
		if String(list[i].group) == group_id:
			focus = i
			return


## Is this building still locked behind an item the colony has not seen yet?
func is_locked(id: String) -> bool:
	return player != null and player.world != null and not Buildings.is_unlocked(id, player.world.seen_items)


func focused_id() -> String:
	var ids := card_ids()
	return ids[focus] if focus >= 0 and focus < ids.size() else ""


## Steps across the non-empty group tabs (wrapping) and focuses the first card of the target group.
func jump_group(step: int) -> void:
	var groups := group_ids()
	if groups.is_empty():
		return
	var cur := groups.find(active_group())
	var target := groups[posmod(cur + step, groups.size())]
	var prev_focus := focus
	set_group(target)
	if focus != prev_focus:
		Sfx.trigger("build_focus")


## Moves focus inside the active group's grid (wrapping cleanly within the group).
func move_focus(dx: int, dy: int) -> void:
	var open := open_card_ids()
	var n := open.size()
	if n == 0:
		return
	var grp := active_group()
	var cur_id := focused_id()
	var local := maxi(0, open.find(cur_id))
	var cols := COLUMNS
	if dx != 0:
		local = posmod(local + dx, n)
	if dy != 0:
		var col := local % cols
		var row := local / cols
		var rows := maxi(1, ceili(float(n) / float(cols)))
		var next_row := posmod(row + dy, rows)
		var candidate := next_row * cols + col
		while candidate >= n and next_row != row:
			next_row = posmod(next_row + dy, rows)
			candidate = next_row * cols + col
		local = clampi(candidate, 0, n - 1)
	var target_global := _global_index_of(grp, local)
	if target_global >= 0 and target_global != focus:
		focus = target_global
		Sfx.trigger("build_focus")


func _clamp_focus() -> void:
	focus = clampi(focus, 0, maxi(card_ids().size() - 1, 0))


## Polled by the player while the panel is open. Returns the chosen building id, or "".
func handle_input(frame: PlayerInput) -> String:
	var next := frame.pressed.has("next")
	if next:
		jump_group(1)
	elif frame.pressed.has("prev"):
		jump_group(-1)
	if frame.pressed.has("left"):
		move_focus(-1, 0)
	if frame.pressed.has("right"):
		move_focus(1, 0)
	if frame.pressed.has("up"):
		move_focus(0, -1)
	if frame.pressed.has("down"):
		move_focus(0, 1)
	# E is both "next group" and "use" for player 1: the jump wins that frame.
	if frame.pressed.has("use") and not next:
		return _pick(focused_id())
	var nth := _digit_pressed()
	if nth >= 0:
		return pick_nth(nth)
	return ""


## Chooses the nth card (0-based, the 1-9 keys) in the open group; "" when none or locked.
func pick_nth(n: int) -> String:
	var open := open_card_ids()
	if n < 0 or n >= mini(open.size(), MAX_HOTKEYS):
		return ""
	var grp := active_group()
	var g_idx := _global_index_of(grp, n)
	if g_idx >= 0:
		focus = g_idx
	return _pick(open[n])


func _poll_digits() -> Array[bool]:
	var out: Array[bool] = []
	for key: Key in DIGIT_KEYS[clampi(player.controls_index(), 1, 2)]:
		out.append(Input.is_physical_key_pressed(key))
	return out


## The index (0-8) of a number key that went down since the last poll, or -1.
func _digit_pressed() -> int:
	var now := _poll_digits()
	var hit := -1
	for i in now.size():
		var was: bool = i < _digit_down.size() and _digit_down[i]
		if now[i] and not was and hit < 0:
			hit = i
	_digit_down = now
	if player.controls_index() == 1 and (Input.is_physical_key_pressed(KEY_CTRL) or Input.is_physical_key_pressed(KEY_META)):
		return -1  # Ctrl+digit (Cmd on macOS) sets the game speed
	return hit


## The id if it can be chosen; a locked building says what unlocks it instead. A building the
## colony can't pay for yet can still be picked: the ghost then says what is missing.
func _pick(id: String) -> String:
	if id != "" and is_locked(id):
		Sfx.trigger("build_error")
		player.message.emit(Buildings.unlock_hint(id, player.world.seen_items))
		return ""
	if id != "":
		Sfx.trigger("build_pick")
	return id


func _gui_input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion != null:
		var hit := _card_at(motion.position)
		if hit >= 0 and hit != focus:
			focus = hit
			Sfx.trigger("ui_hover")
		return
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	var tab_hit := _tab_at(click.position)
	if tab_hit != "":
		set_group(tab_hit)
		queue_redraw()
		return
	if paint_toggle_rect().has_point(click.position):
		paint_expanded = not paint_expanded
		Sfx.trigger("build_focus")
		queue_redraw()
		return
	var paint_hit := paint_swatch_at(click.position)
	if paint_hit >= 0:
		if paint_hit < ModelLoader.PAINT_PALETTE.size():
			player.start_painting(String(ModelLoader.PAINT_PALETTE[paint_hit]["hex"]))
		else:
			player.start_painting("")
		Sfx.trigger("build_pick")
		return
	var card_hit := _card_at(click.position)
	if card_hit >= 0:
		focus = card_hit
		var id := _pick(focused_id())
		if id != "":
			player.start_placing(id)


func _get_tooltip(at_position: Vector2) -> String:
	if paint_toggle_rect().has_point(at_position):
		return "Paint building accent (Shift: all of type, Reset: default)"
	if _tab_at(at_position) != "":
		return "Q/E switches group"
	if _card_at(at_position) >= 0:
		return "1-9 picks card · X removes buildings"
	return ""


# --- Layout ----------------------------------------------------------------

func _tabs_top() -> float:
	return PAD + INFO_H + SECTION_GAP


func _grid_top() -> float:
	return _tabs_top() + TAB_H + SECTION_GAP


## Computes the active group's grid layout (no scrolling), from the left edge.
## Returns: {group, cols, rows, rects, tabs, width, height, global_indices}
func _layout() -> Dictionary:
	var all_entries := entries()
	var groups := group_ids()
	var grp := active_group()
	var open: Array[Dictionary] = []
	var global_indices: Array[int] = []
	var counts := {}
	for i in all_entries.size():
		var eg: String = all_entries[i].group
		counts[eg] = int(counts.get(eg, 0)) + 1
		if eg == grp:
			open.append(all_entries[i])
			global_indices.append(i)
	var n := open.size()
	var cols := COLUMNS
	var rows := maxi(RESERVED_ROWS, ceili(float(n) / float(cols)))
	var grid_w := float(cols) * CARD_W + float(cols - 1) * GAP
	var grid_h := float(rows) * CARD_H + float(rows - 1) * GAP
	var top_y := _grid_top()
	var rects: Array[Rect2] = []
	for i in n:
		var col := i % cols
		var row := i / cols
		var x := PAD + float(col) * (CARD_W + GAP)
		var y := top_y + float(row) * (CARD_H + GAP)
		rects.append(Rect2(Vector2(x, y), Vector2(CARD_W, CARD_H)))
	var font := ThemeDB.fallback_font
	var tabs: Array[Dictionary] = []
	var tx := PAD
	var ty := _tabs_top()
	for g: String in groups:
		var label := "%s  %d" % [Buildings.CATEGORY_NAMES[g], int(counts.get(g, 0))]
		var tw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_TAB).x + TAB_PAD_X * 2.0
		tabs.append({"group": g, "text": label, "rect": Rect2(Vector2(tx, ty), Vector2(tw, TAB_H))})
		tx += tw + TAB_GAP
	var tabs_total_w := tx - TAB_GAP - PAD if not tabs.is_empty() else 0.0
	return {
		"group": grp,
		"cols": cols,
		"rows": rows,
		"rects": rects,
		"tabs": tabs,
		"global_indices": global_indices,
		"width": maxf(grid_w, tabs_total_w),
		"height": grid_h,
	}


func _tab_at(pos: Vector2) -> String:
	for t: Dictionary in _layout().tabs:
		if (t.rect as Rect2).has_point(pos):
			return String(t.group)
	return ""


func _card_at(pos: Vector2) -> int:
	var lay := _layout()
	var rects: Array[Rect2] = lay.rects
	var g_indices: Array[int] = lay.global_indices
	for i in rects.size():
		if rects[i].has_point(pos):
			return g_indices[i]
	return -1


## Number of text lines drawn in the info header (name/cost, then description): the rows `_draw_info` draws.
func header_line_count() -> int:
	return _header_rows(focused_id()).size()


## The first key this player's `action` is bound to now ("Space"), else its pad button, else "".
func _bound_name(action: String) -> String:
	var pad_name := ""
	for event in InputMap.action_get_events("p%d_%s" % [player.controls_index(), action]):
		if event is InputEventKey:
			var key := InputSetup.key_text((event as InputEventKey).get_physical_keycode_with_modifiers())
			return "Esc" if key == "Escape" else key
		if event is InputEventJoypadButton:
			pad_name = PAD_HINT_NAMES.get((event as InputEventJoypadButton).button_index, "")
	return pad_name


## "WASD move", "Arrows move" or (pad only) "Stick move".
func _move_hint() -> String:
	var keys := ""
	for direction: String in ["up", "left", "down", "right"]:  # this order spells WASD
		keys += _bound_name(direction)
	if keys == "UpLeftDownRight":
		keys = "Arrows"
	return "%s move" % (keys if keys != "" else "Stick")


## The single hint line drawn in the collapsed paint bar: the move hint, then HINT_ACTIONS.
func _hint_line() -> String:
	var hints := PackedStringArray([_move_hint()])
	for action: String in HINT_ACTIONS:
		hints.append("%s %s" % [_bound_name(action), HINT_ACTIONS[action]])
	return HINT_SEPARATOR.join(hints)


## The compact control hints shown in the dock right now (move, place, rotate, leave), read back from the drawn line.
func visible_hints() -> PackedStringArray:
	return PackedStringArray(_hint_line().split(HINT_SEPARATOR))


## True while the paint swatch picker is expanded or the player is actively painting.
func is_paint_expanded() -> bool:
	return paint_expanded or (player != null and player.build_state == Player.BuildState.PAINTING)


## Number of paint controls currently rendered: 1 compact toggle when collapsed, or toggle + 12 swatches + Reset when open.
func visible_paint_controls() -> int:
	return 1 + ModelLoader.PAINT_PALETTE.size() + 1 if is_paint_expanded() else 1


## Rectangle for the compact Paint toggle pill on the left of the bottom bar.
func paint_toggle_rect() -> Rect2:
	var lay := _layout()
	var top_y := _grid_top() + float(lay.height) + SECTION_GAP
	var cy := top_y + (PAINT_ROW_H - PAINT_SWATCH_SIZE) * 0.5
	return Rect2(Vector2(PAD, cy), Vector2(PAINT_TOGGLE_W, PAINT_SWATCH_SIZE))


## Rectangles for the 12 paint swatches followed by the Reset pill button (index 12).
func paint_swatch_rects() -> Array[Rect2]:
	var lay := _layout()
	var top_y := _grid_top() + float(lay.height) + SECTION_GAP
	var cy := top_y + (PAINT_ROW_H - PAINT_SWATCH_SIZE) * 0.5
	var x := PAD + PAINT_TOGGLE_W + PAINT_GAP
	var out: Array[Rect2] = []
	for _i in ModelLoader.PAINT_PALETTE.size():
		out.append(Rect2(Vector2(x, cy), Vector2(PAINT_SWATCH_SIZE, PAINT_SWATCH_SIZE)))
		x += PAINT_SWATCH_SIZE + PAINT_GAP
	out.append(Rect2(Vector2(x + UiSpace.TIGHT, cy), Vector2(PAINT_RESET_W, PAINT_SWATCH_SIZE)))
	return out


## Returns swatch index 0..11, 12 for Reset, or -1 if collapsed or `pos` is outside the paint strip.
func paint_swatch_at(pos: Vector2) -> int:
	if not is_paint_expanded():
		return -1
	var rects := paint_swatch_rects()
	for i in rects.size():
		if rects[i].has_point(pos):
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
	draw_style_box(_glass(12, Color(0.04, 0.07, 0.10, 0.90), accent * Color(1, 1, 1, 0.45)), Rect2(Vector2.ZERO, size))
	var lay := _layout()
	var open := open_entries()
	var g_indices: Array[int] = lay.global_indices
	if open.is_empty():
		draw_string(font, Vector2(PAD, _grid_top() + 30.0), "Nothing to build yet", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_TITLE, COL_DIM)
	_draw_info(focused_id(), accent)
	for t: Dictionary in lay.tabs:
		var tr: Rect2 = t.rect
		var active: bool = String(t.group) == String(lay.group)
		if active:
			var sb := _glass(7, Color(accent.r, accent.g, accent.b, 0.22), accent * Color(1, 1, 1, 0.72))
			draw_style_box(sb, tr)
			draw_line(Vector2(tr.position.x + 8.0, tr.end.y - 1.0), Vector2(tr.end.x - 8.0, tr.end.y - 1.0), accent, 2.0)
		draw_string(font, tr.position + Vector2(0.0, TAB_H * 0.5 + FONT_TAB * 0.35), String(t.text),
			HORIZONTAL_ALIGNMENT_CENTER, tr.size.x, FONT_TAB, COL_TEXT if active else Color(COL_DIM, 0.78))
	for i in open.size():
		_draw_card(open[i], lay.rects[i], g_indices[i] == focus, accent, i)
	_draw_paint_bar(lay, accent)


func _draw_paint_bar(lay: Dictionary, accent: Color) -> void:
	var font := ThemeDB.fallback_font
	var line_y := _grid_top() + float(lay.height) + SECTION_GAP * 0.5
	draw_line(Vector2(PAD, line_y), Vector2(size.x - PAD, line_y), accent * Color(1, 1, 1, 0.14), 1.0)
	var expanded := is_paint_expanded()
	var toggle := paint_toggle_rect()
	var toggle_bg := Color(accent.r, accent.g, accent.b, 0.20) if expanded else Color(0.10, 0.14, 0.18, 0.55)
	var toggle_border := accent * Color(1, 1, 1, 0.78) if expanded else Color(1, 1, 1, 0.16)
	draw_style_box(_glass(5, toggle_bg, toggle_border), toggle)
	draw_string(font, toggle.position + Vector2(0.0, PAINT_SWATCH_SIZE * 0.5 + FONT_LABEL * 0.35), "Paint",
		HORIZONTAL_ALIGNMENT_CENTER, toggle.size.x, FONT_LABEL, COL_TEXT if expanded else COL_DIM)
	if not expanded:
		var hint_x := toggle.end.x + UiSpace.M
		var hint_w := maxf(0.0, size.x - PAD - hint_x)
		draw_string(font, Vector2(hint_x, toggle.position.y + PAINT_SWATCH_SIZE * 0.5 + FONT_LABEL * 0.35),
			_clip_text(_hint_line(), hint_w, FONT_LABEL), HORIZONTAL_ALIGNMENT_RIGHT, hint_w, FONT_LABEL, Color(COL_DIM, 0.68))
		return
	var rects := paint_swatch_rects()
	for i in ModelLoader.PAINT_PALETTE.size():
		var swatch: Dictionary = ModelLoader.PAINT_PALETTE[i]
		var col: Color = swatch["color"]
		var hex := String(swatch["hex"])
		var active := player.paint_color == hex and player.build_state == Player.BuildState.PAINTING
		var border := accent if active else Color(1, 1, 1, 0.28)
		var sb := _glass(5, col, border)
		if active:
			sb.set_border_width_all(2)
		draw_style_box(sb, rects[i])
	var reset_rect := rects[ModelLoader.PAINT_PALETTE.size()]
	var reset_active := player.paint_color == "" and player.build_state == Player.BuildState.PAINTING
	var reset_sb := _glass(5, Color(0.10, 0.14, 0.18, 0.90), accent if reset_active else Color(1, 1, 1, 0.22))
	if reset_active:
		reset_sb.set_border_width_all(2)
	draw_style_box(reset_sb, reset_rect)
	draw_string(font, reset_rect.position + Vector2(0.0, PAINT_SWATCH_SIZE * 0.5 + FONT_LABEL * 0.35), "Reset",
		HORIZONTAL_ALIGNMENT_CENTER, reset_rect.size.x, FONT_LABEL, COL_TEXT if reset_active else COL_DIM)


## The info header as rows of text segments, one row per drawn line: name/size/power then the
## costs, then the description. Each segment is {text, font, color, gap, fit, full_advance}.
func _header_rows(id: String) -> Array[Array]:
	var rows: Array[Array] = []
	if id == "":
		return rows
	var d := Buildings.def(id)
	var size_cells := Buildings.size_of(id, 0)
	var power := Buildings.power_of(id)
	var power_text := "" if power == 0.0 else ("   makes %d power" % roundi(power) if power > 0.0 else "   uses %d power" % roundi(-power))
	var head := "%s   %dx%d%s" % [d.name, size_cells.x, size_cells.y, power_text]
	var first_row: Array = [{"text": head, "font": FONT_TITLE, "color": COL_TEXT, "gap": float(UiSpace.M), "fit": false, "full_advance": true}]
	for line: Dictionary in Buildings.cost_lines(id, player.inventory, player.count_sources()):
		var text := "%d/%d %s" % [line.have, line.need, line.name]
		first_row.append({"text": text, "font": FONT_INFO, "color": COL_TEXT if line.ok else COL_SHORT, "gap": float(UiSpace.S), "fit": false, "full_advance": false})
	rows.append(first_row)
	var info := Buildings.info_of(id)
	if info != "":
		rows.append([{"text": info, "font": FONT_INFO, "color": COL_DIM, "gap": 0.0, "fit": true, "full_advance": false}])
	return rows


## The info strip: draws exactly the rows `_header_rows` returns, INFO_LINE_H apart.
func _draw_info(id: String, accent: Color) -> void:
	var font := ThemeDB.fallback_font
	var inner := size.x - 2.0 * PAD
	var max_x := size.x - PAD
	var rows := _header_rows(id)
	for r in rows.size():
		var y := PAD + 14.0 + INFO_LINE_H * float(r)
		var x := PAD
		for seg: Dictionary in rows[r]:
			var rem := max_x - x
			if rem < 20.0:
				break
			var text := String(seg.text)
			var fs := _fit_font(text, inner, int(seg.font)) if seg.fit else int(seg.font)
			var drawn := _clip_text(text, rem, fs)
			draw_string(font, Vector2(x, y), drawn, HORIZONTAL_ALIGNMENT_LEFT, rem, fs, seg.color)
			var advance_text := text if seg.full_advance else drawn
			x += font.get_string_size(advance_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + float(seg.gap)
	draw_line(Vector2(PAD, PAD + INFO_H + 1.0), Vector2(size.x - PAD, PAD + INFO_H + 1.0), accent * Color(1, 1, 1, 0.18), 1.0)


## The text cut with an ellipsis until it fits `width` at font size `fs`.
func _clip_text(text: String, width: float, fs: int) -> String:
	var font := ThemeDB.fallback_font
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= width:
		return text
	var cut := text
	while cut.length() > 1:
		cut = cut.left(cut.length() - 1)
		if font.get_string_size(cut.strip_edges() + "...", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= width:
			break
	return cut.strip_edges() + "..."


func _fit_font(text: String, width: float, start: int) -> int:
	var font := ThemeDB.fallback_font
	var fs := start
	while fs > FONT_MIN and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
		fs -= 1
	return fs


func _draw_card(e: Dictionary, r: Rect2, focused: bool, accent: Color, index: int) -> void:
	var font := ThemeDB.fallback_font
	var id: String = e.id
	var ok: bool = e.affordable
	var fade := Color(1, 1, 1, 1.0 if ok else SHORT_ALPHA)  # cards the colony can't pay for are dimmed
	var border := accent if focused else (Color(1, 1, 1, 0.08) if ok else Color(1, 1, 1, 0.04))
	var bg := Color(0.14, 0.21, 0.27, 0.98) if focused else (Color(0.07, 0.10, 0.14, 0.68) if ok else Color(0.05, 0.08, 0.11, 0.48))
	var sb := _glass(9, bg, border)
	if focused:
		sb.set_border_width_all(2)
	draw_style_box(sb, r)
	_draw_icon(id, Rect2(r.position + Vector2((r.size.x - ICON) / 2.0, 4.0), Vector2.ONE * ICON), fade)
	if index < MAX_HOTKEYS:
		draw_string(font, r.position + Vector2(5.0, 13.0), str(index + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_LABEL, COL_DIM)
	var name_text: String = Buildings.def(id).name
	var name_fs := _fit_font(name_text, r.size.x - UiSpace.TIGHT * 2, FONT_NAME)
	name_text = _clip_text(name_text, r.size.x - UiSpace.TIGHT * 2, name_fs)
	draw_string(font, r.position + Vector2(0.0, 4.0 + ICON + 13.0), name_text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, name_fs, COL_TEXT * fade)
	var status_y := r.position.y + r.size.y - 7.0
	if ok and Buildings.upgrade_from(id) != "":
		draw_string(font, Vector2(r.position.x, status_y), "Upgrade", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, FONT_LABEL, COL_OK)
		return
	if ok:
		draw_circle(Vector2(r.get_center().x, status_y - 3.0), STATUS_DOT, COL_OK)
		return
	for line: Dictionary in Buildings.cost_lines(id, player.inventory, player.count_sources()):
		if not line.ok:  # only the first missing item
			var text := "need %d %s" % [line.need - line.have, line.name]
			var fs := _fit_font(text, r.size.x - UiSpace.TIGHT * 2, FONT_LABEL)
			draw_string(font, Vector2(r.position.x + UiSpace.TIGHT, status_y), _clip_text(text, r.size.x - UiSpace.TIGHT * 2, fs), HORIZONTAL_ALIGNMENT_CENTER, r.size.x - UiSpace.TIGHT * 2, fs, COL_SHORT)
			break


## The building's picture: its rendered model, or a colour swatch while that is not ready.
func _draw_icon(id: String, r: Rect2, fade: Color) -> void:
	if icons != null:
		draw_texture_rect(icons.icon_for(id), r, false, fade)
		return
	var sb := _glass(10, Buildings.def(id).color * fade, Buildings.def(id).color.lightened(0.3) * fade)
	draw_style_box(sb, r)
