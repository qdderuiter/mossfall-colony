class_name BuildMenu
extends Control
## The build panel one player opens with B: category tabs, a grid of building cards with live
## have/need costs, and an info pane for the focused card. Choosing a card starts placement.
## Drawn in code like the rest of the HUD (frosted glass). It never pauses the game.

const WIDTH := 460.0
const MARGIN := 16.0  # distance from the screen edge
const TOP := 48.0  # below the top HUD row
const BOTTOM := 160.0  # leaves the inventory bar and the info line free
const PAD := 12.0
const GAP := 8.0
const TITLE_H := 28.0
const TAB_COLS := 3  # tabs sit in a grid of 3 per row
const TAB_H := 32.0
const COLS := 3  # cards per row
const CARD_H := 184.0
const GRID_ROWS := 2  # rows shown at once; the grid scrolls to keep the focus visible
const ICON := 72.0
const INFO_H := 140.0
const HINT_H := 24.0
const FONT_TITLE := 18
const FONT_NAME := 16
const FONT_BODY := 15
const FONT_MIN := 13  # names shrink to this to fit a card

const COL_TEXT := Color(0.94, 0.98, 1.0)
const COL_DIM := Color(0.94, 0.98, 1.0, 0.6)
const COL_OK := Color(0.55, 0.95, 0.60)
const COL_SHORT := Color(1.0, 0.50, 0.42)
const COL_LOCK := Color(0.94, 0.85, 0.55, 0.85)
const LOCKED_ALPHA := 0.45  # opacity of a locked card's picture and text
const COL_POWER_USE := Color(1.0, 0.62, 0.45)
const COL_POWER_MAKE := Color(0.55, 0.95, 0.60)

## Placement rule shown in the info pane.
const PLACE_TEXT := {
	"land": "On open ground",
	"deposit": "On a deposit",
	"water_edge": "At the water's edge",
	"zone_vein": "In a vein zone",
}
const HINT_TEXT := "Q E tabs   arrows choose   Space pick   Esc close"

var player: Player
var icons: ModelIcons  # set by the HUD; swatches are drawn without it
var tab := 0
var focus := 0
var _scroll_row := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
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
	queue_redraw()


func _place_panel() -> void:
	var view := get_viewport_rect().size
	var side_right := player.player_index == 2
	size = Vector2(WIDTH, minf(_content_height(), view.y - TOP - BOTTOM))
	position = Vector2(view.x - WIDTH - MARGIN if side_right else MARGIN, TOP)


func _content_height() -> float:
	return PAD + TITLE_H + _tabs_height() + GAP + _grid_height() + GAP + INFO_H + HINT_H + PAD


func _tabs_height() -> float:
	return ceilf(Buildings.CATEGORIES.size() / float(TAB_COLS)) * (TAB_H + 6.0)


func _grid_height() -> float:
	return GRID_ROWS * CARD_H + (GRID_ROWS - 1) * GAP


# --- State -----------------------------------------------------------------

func card_ids() -> Array[String]:
	return Buildings.in_category(Buildings.CATEGORIES[tab])


## Is this building still locked behind an item the colony has not seen yet?
func is_locked(id: String) -> bool:
	return player != null and player.world != null and not Buildings.is_unlocked(id, player.world.seen_items)


func focused_id() -> String:
	var ids := card_ids()
	return ids[focus] if focus >= 0 and focus < ids.size() else ""


func set_tab(i: int) -> void:
	tab = posmod(i, Buildings.CATEGORIES.size())
	focus = 0
	_scroll_row = 0


func move_focus(dx: int, dy: int) -> void:
	var n := card_ids().size()
	if n == 0:
		return
	var f := focus + dx + dy * COLS
	if dy != 0 and (f < 0 or f >= n):
		return  # up and down stay in the grid; left and right wrap through the rows
	focus = posmod(f, n)
	_clamp_focus()


func _clamp_focus() -> void:
	var n := card_ids().size()
	focus = clampi(focus, 0, maxi(n - 1, 0))
	var row := focus / COLS
	if row < _scroll_row:
		_scroll_row = row
	elif row >= _scroll_row + GRID_ROWS:
		_scroll_row = row - GRID_ROWS + 1


## Polled by the player while the panel is open. Returns the chosen building id, or "".
func handle_input(prefix: String) -> String:
	var next := Input.is_action_just_pressed(prefix + "next")
	if next:
		set_tab(tab + 1)
	elif Input.is_action_just_pressed(prefix + "prev"):
		set_tab(tab - 1)
	if Input.is_action_just_pressed(prefix + "left"):
		move_focus(-1, 0)
	if Input.is_action_just_pressed(prefix + "right"):
		move_focus(1, 0)
	if Input.is_action_just_pressed(prefix + "up"):
		move_focus(0, -1)
	if Input.is_action_just_pressed(prefix + "down"):
		move_focus(0, 1)
	# E is both "next tab" and "use" for player 1: the tab switch wins that frame.
	if Input.is_action_just_pressed(prefix + "use") and not next:
		return _pick(focused_id())
	return ""


## The id if it can be chosen; a locked building says what unlocks it instead.
func _pick(id: String) -> String:
	if id != "" and is_locked(id):
		player.message.emit(Buildings.unlock_hint(id, player.world.seen_items))
		return ""
	return id


func _input(event: InputEvent) -> void:
	if not visible or player == null or player.player_index != 1:
		return
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode >= KEY_1 \
			and key.physical_keycode < KEY_1 + Buildings.CATEGORIES.size():
		set_tab(key.physical_keycode - KEY_1)
		get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion != null:
		var hit := _card_at(motion.position)
		if hit >= 0:
			focus = hit
		return
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	var tab_hit := _tab_at(click.position)
	if tab_hit >= 0:
		set_tab(tab_hit)
		return
	var card_hit := _card_at(click.position)
	if card_hit >= 0:
		focus = card_hit
		var id := _pick(focused_id())
		if id != "":
			player.start_placing(id)


# --- Layout ----------------------------------------------------------------

func _tab_rect(i: int) -> Rect2:
	var w := (WIDTH - 2.0 * PAD - (TAB_COLS - 1) * 6.0) / TAB_COLS
	var origin := Vector2(PAD, PAD + TITLE_H)
	return Rect2(origin + Vector2((i % TAB_COLS) * (w + 6.0), (i / TAB_COLS) * (TAB_H + 6.0)), Vector2(w, TAB_H))


func _grid_origin() -> Vector2:
	return Vector2(PAD, PAD + TITLE_H + _tabs_height() + GAP)


## Rect of card `i` of the current tab as drawn now (scrolled).
func _card_rect(i: int) -> Rect2:
	var w := (WIDTH - 2.0 * PAD - (COLS - 1) * GAP) / COLS
	var row := i / COLS - _scroll_row
	return Rect2(_grid_origin() + Vector2((i % COLS) * (w + GAP), row * (CARD_H + GAP)), Vector2(w, CARD_H))


func _card_visible(i: int) -> bool:
	var row := i / COLS - _scroll_row
	return row >= 0 and row < GRID_ROWS


func _tab_at(pos: Vector2) -> int:
	for i in Buildings.CATEGORIES.size():
		if _tab_rect(i).has_point(pos):
			return i
	return -1


func _card_at(pos: Vector2) -> int:
	for i in card_ids().size():
		if _card_visible(i) and _card_rect(i).has_point(pos):
			return i
	return -1


func _info_rect() -> Rect2:
	return Rect2(_grid_origin() + Vector2(0, _grid_height() + GAP), Vector2(WIDTH - 2.0 * PAD, INFO_H))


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
	var panel := _glass(14, Color(0.04, 0.07, 0.10, 0.86), accent * Color(1, 1, 1, 0.45))
	panel.shadow_color = Color(0, 0, 0, 0.3)
	panel.shadow_size = 8
	draw_style_box(panel, Rect2(Vector2.ZERO, size))
	draw_string(font, Vector2(PAD, PAD + 18.0), "BUILD", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_TITLE, COL_TEXT)
	for i in Buildings.CATEGORIES.size():
		_draw_tab(i, accent)
	var ids := card_ids()
	if ids.is_empty():
		draw_string(font, _grid_origin() + Vector2(0, 28.0), "Nothing to build here yet", HORIZONTAL_ALIGNMENT_CENTER, WIDTH - 2.0 * PAD, FONT_BODY, COL_DIM)
	for i in ids.size():
		if _card_visible(i):
			_draw_card(ids[i], _card_rect(i), i == focus, accent)
	_draw_info(focused_id(), _info_rect(), accent)
	draw_string(font, Vector2(PAD, size.y - PAD - 2.0), HINT_TEXT, HORIZONTAL_ALIGNMENT_LEFT, WIDTH - 2.0 * PAD, FONT_BODY - 1, COL_DIM)


func _draw_tab(i: int, accent: Color) -> void:
	var r := _tab_rect(i)
	var on := i == tab
	var sb := _glass(8, accent * Color(1, 1, 1, 0.35) if on else Color(0.10, 0.14, 0.18, 0.8), \
		accent if on else Color(1, 1, 1, 0.10))
	draw_style_box(sb, r)
	var label := "%d %s" % [i + 1, Buildings.CATEGORY_NAMES[Buildings.CATEGORIES[i]]]
	var font := ThemeDB.fallback_font
	var fs := _fit_font(label, r.size.x - 8.0, FONT_BODY)
	draw_string(font, r.position + Vector2(0, r.size.y * 0.5 + fs * 0.36), label, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, COL_TEXT if on else COL_DIM)


func _fit_font(text: String, width: float, start: int) -> int:
	var font := ThemeDB.fallback_font
	var fs := start
	while fs > FONT_MIN and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
		fs -= 1
	return fs


func _draw_card(id: String, r: Rect2, focused: bool, accent: Color) -> void:
	var font := ThemeDB.fallback_font
	var d := Buildings.def(id)
	var locked := is_locked(id)
	var fade := Color(1, 1, 1, LOCKED_ALPHA if locked else 1.0)  # locked cards are dimmed
	var sb := _glass(10, Color(0.12, 0.17, 0.22, 0.95) if focused else Color(0.08, 0.11, 0.15, 0.9), \
		accent if focused else Color(1, 1, 1, 0.10))
	if focused:
		sb.set_border_width_all(2)
	draw_style_box(sb, r)
	_draw_icon(id, Rect2(r.position + Vector2((r.size.x - ICON) / 2.0, 8.0), Vector2.ONE * ICON), fade)
	var y := r.position.y + 8.0 + ICON + 18.0
	var name_fs := _fit_font(d.name, r.size.x - 8.0, FONT_NAME)
	draw_string(font, Vector2(r.position.x, y), d.name, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, name_fs, COL_TEXT * fade)
	y += 20.0
	var size_cells := Buildings.size_of(id, 0)
	draw_string(font, Vector2(r.position.x + 8.0, y), "%dx%d" % [size_cells.x, size_cells.y], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_BODY, COL_DIM * fade)
	var power := Buildings.power_of(id)
	if power != 0.0:
		draw_string(font, Vector2(r.position.x, y), "%+d" % roundi(power), HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 8.0, FONT_BODY, \
			(COL_POWER_MAKE if power > 0.0 else COL_POWER_USE) * fade)
	y += 20.0
	if locked:
		draw_multiline_string(font, Vector2(r.position.x + 8.0, y), Buildings.unlock_hint(id, player.world.seen_items), \
			HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 16.0, FONT_BODY, 2, COL_LOCK)
		return
	for line in Buildings.cost_lines(id, player.inventory):
		var have_text := "%d" % line.have
		var need_text := "/%d" % line.need
		var need_w := font.get_string_size(need_text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_BODY).x
		var have_w := font.get_string_size(have_text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_BODY).x
		var name_w := r.size.x - 16.0 - need_w - have_w - 6.0
		var fs := _fit_font(line.name, name_w, FONT_BODY)
		draw_string(font, Vector2(r.position.x + 8.0, y), line.name, HORIZONTAL_ALIGNMENT_LEFT, name_w, fs, COL_TEXT)
		draw_string(font, Vector2(r.end.x - 8.0 - need_w - have_w, y), have_text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_BODY, \
			COL_OK if line.ok else COL_SHORT)
		draw_string(font, Vector2(r.end.x - 8.0 - need_w, y), need_text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_BODY, COL_DIM)
		y += 18.0


## The building's picture: its rendered model, or a colour swatch while that is not ready.
func _draw_icon(id: String, r: Rect2, fade: Color) -> void:
	if icons != null:
		draw_texture_rect(icons.icon_for(id), r, false, fade)
		return
	var sb := _glass(10, Buildings.def(id).color * fade, Buildings.def(id).color.lightened(0.3) * fade)
	draw_style_box(sb, r)


func _draw_info(id: String, r: Rect2, accent: Color) -> void:
	draw_style_box(_glass(10, Color(0.07, 0.10, 0.13, 0.9), accent * Color(1, 1, 1, 0.25)), r)
	if id == "":
		return
	var font := ThemeDB.fallback_font
	var d := Buildings.def(id)
	var inner := r.size.x - 16.0
	var y := r.position.y + 22.0
	draw_string(font, Vector2(r.position.x + 8.0, y), d.name, HORIZONTAL_ALIGNMENT_LEFT, inner, FONT_NAME, COL_TEXT)
	y += 8.0
	var text: String = d.get("info", "")
	draw_multiline_string(font, Vector2(r.position.x + 8.0, y + FONT_BODY), text, HORIZONTAL_ALIGNMENT_LEFT, inner, FONT_BODY, 3, COL_DIM)
	var size_cells := Buildings.size_of(id, 0)
	var power := Buildings.power_of(id)
	var power_text := "no power" if power == 0.0 else ("makes %d power" % roundi(power) if power > 0.0 else "uses %d power" % roundi(-power))
	if is_locked(id):
		draw_string(font, Vector2(r.position.x + 8.0, r.end.y - 34.0), Buildings.unlock_hint(id, player.world.seen_items), HORIZONTAL_ALIGNMENT_LEFT, inner, FONT_BODY, COL_LOCK)
	var meta := "%s   %dx%d   %s" % [PLACE_TEXT.get(Buildings.place_rule(id), ""), size_cells.x, size_cells.y, power_text]
	draw_string(font, Vector2(r.position.x + 8.0, r.end.y - 10.0), meta, HORIZONTAL_ALIGNMENT_LEFT, inner, FONT_BODY, COL_TEXT)
