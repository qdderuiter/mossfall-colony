class_name BuildMenu
extends Control
## The build bar the player opens with B. It stands where their bag bar was: group buttons,
## then the open group's buildings in the same slots the bag uses, or the paint swatches in the Paint group. A card
## over the bar tells about the selected slot. The bar stays while painting and while placing what was picked in it. The control's rect is the
## bar; the card is drawn above it and takes the mouse too. Drawn in code like the rest of the HUD. It never pauses the game.

const HUD_PANEL := {
	"name": "BuildMenu", "when": "player", "order": 1800, "takes": "set_player", "gets": {"icons": "ModelIcons"},
	"gives": ["menus", "AlertStrip.menus"],
}
const SLOT := InventoryBar.SLOT  # the same size as a bag slot
const SMALL_SLOT := 46.0  # with more than MANY slots in the group
const MIN_SLOT := 40.0  # below this the slots wrap to more rows
const MANY := 10
const ICON_SHARE := 40.0 / 52.0  # icon width over slot width
const GAP := float(UiSpace.TIGHT)  # between slots
const PAD := float(UiSpace.TIGHT)  # panel edge to slots
const GROUP := 52.0  # a group button is this wide and high
const GROUP_ICON := 24.0
const GROUP_COLUMNS := 3  # group buttons per row once the bar wraps
const DIVIDER_W := 13.0  # the line between groups and slots, with its margins
const SWATCH_W := 40.0
const RESET_W := 56.0
const RADIUS: float = UiSpace.RADIUS_PANEL
const SLOT_RADIUS := UiSpace.RADIUS_CONTROL
const CARD_W := 400.0
const CARD_GAP := float(UiSpace.S + UiSpace.TIGHT)  # bar to card
const CARD_PAD := Vector2(UiSpace.L, UiSpace.L)
const ROW_GAP := float(UiSpace.M)  # between the card's rows
const POINTER := 8.0  # half width and height of the card's pointer
const NAME_H := 24.0
const COST_H := 26.0  # a cost icon, and the height of its row
const KEY_H := 22.0
const FOOT_CELL := 7.0  # px from one footprint square to the next
const MARGIN := InventoryBar.EDGE - InventoryBar.PAD  # from the screen edges, as the bag bar
const MAX_HOTKEYS := 9  # keys 1-9 pick the nth building in the open group
const FONT_SMALL := 12
const FONT_TEXT := 14
const FONT_NAME := 19
const SHORT_ALPHA := 0.42  # opacity of a building the colony can't pay for yet
const PAINT := "paint"  # the pseudo group after the building groups
const PAINT_NAME := "Paint"
const PAINT_INFO := "Pick a colour, then click a building. Shift paints all of that type."
const PAD_HINT_NAMES := {JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_RIGHT_STICK: "RS",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB"}
## Line icons of the groups on a 24x24 grid, as polylines.
const GROUP_ICONS := {
	"gather": [[Vector2(4, 9), Vector2(7, 6.2), Vector2(10, 4.8), Vector2(12, 4.5), Vector2(14, 4.8), Vector2(17, 6.2), Vector2(20, 9)],
		[Vector2(12, 5), Vector2(12, 21)]],
	"make": [[Vector2(4, 20), Vector2(4, 10), Vector2(9, 13), Vector2(9, 10), Vector2(14, 13), Vector2(14, 5), Vector2(19, 5), Vector2(19, 20), Vector2(4, 20)],
		[Vector2(8, 17), Vector2(10, 17)], [Vector2(14, 17), Vector2(16, 17)]],
	"power": [[Vector2(13, 3), Vector2(6, 13), Vector2(11, 13), Vector2(10, 21), Vector2(18, 10), Vector2(12, 10), Vector2(13, 3)]],
	"base": [[Vector2(4, 11.5), Vector2(12, 5), Vector2(20, 11.5)], [Vector2(6.5, 10), Vector2(6.5, 20), Vector2(17.5, 20), Vector2(17.5, 10)],
		[Vector2(10.5, 20), Vector2(10.5, 15), Vector2(13.5, 15), Vector2(13.5, 20)]],
	"paint": [[Vector2(5, 4), Vector2(17, 4), Vector2(17, 9), Vector2(5, 9), Vector2(5, 4)],
		[Vector2(17, 6), Vector2(20, 6), Vector2(20, 12), Vector2(12, 12), Vector2(12, 15)],
		[Vector2(10.5, 15), Vector2(13.5, 15), Vector2(13.5, 21), Vector2(10.5, 21), Vector2(10.5, 15)]],
}
const BOLT: Array[Vector2] = [Vector2(13, 2), Vector2(5, 13), Vector2(11, 13), Vector2(10, 22), Vector2(19, 10), Vector2(12, 10)]
const BOLT_SIZE := 15.0

## Keys that pick the nth building.
const DIGIT_KEYS: Array[Key] = [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9]
const REFRESH_SECONDS := 0.1  # the open bar reads stock and unlocks this often; a new selection shows at once

## What the bar and its card show, worked out in one go by `_read`. Drawing, the mouse and the HUD's layout read it from here.
class Shown:
	var state: Array  # the `_state` this was read in
	var tab: String  # the open group button
	var open: Array[Dictionary]  # the open group's entries, none in the Paint group
	var selected: int  # slot in the open group, -1 when the group is empty
	var lay: Dictionary  # see `_lay_out`
	var card: Dictionary  # see `card_info`
	var cost_rows: Array[Array]
	var key_rows: Array[Array]
	var card_rect: Rect2
	var pointer_x: float


var player: Player
var icons: ModelIcons  # set by the HUD; swatches are drawn without it
var focus := 0  # index into card_ids() (the full unlocked list)
var paint_open := false  # the Paint group is open instead of a building group
var paint_focus := 0  # selected swatch; PAINT_PALETTE.size() is Reset
var room := Vector2.ZERO  # left and right screen x the bar and card may use, set by the HUD; zero: the whole view
var _screen := Vector2(1600, 900)  # the view the bar is laid out for
var _shown: Shown
var _age := 0.0  # seconds since `_shown` was read
var _digit_down: Array[bool] = []  # last polled state of the number keys, for "just pressed"


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func set_player(p: Player) -> void:
	player = p
	p.menu = self


## Does the player's build state call for the bar? The HUD asks this before `visible` follows in `_process`.
func is_showing() -> bool:
	if player == null:
		return false
	match player.build_state:
		Player.BuildState.MENU, Player.BuildState.PAINTING:
			return true
		Player.BuildState.PLACING:
			return player.placing_from_menu and _is_card(player.placing_id, _asked_ids())
	return false


func _process(delta: float) -> void:
	var is_open := is_showing()
	# This screen's own card covers the settler card's corner, so only the one asked for last stays open.
	var card: SettlerCard = get_parent().get("settler_card") if player != null and player.owns_screen else null
	if is_open and visible and card != null and card.visible:
		player.close_build()
		is_open = false
	if is_open != visible:
		visible = is_open
		if is_open:
			_shown = null  # stock may have changed while it was closed
			_clamp_focus()
			paint_open = false
			_digit_down = _poll_digits()  # a key held while opening is not a pick
			if player.build_state == Player.BuildState.MENU:
				Sfx.trigger("build_open")
			if card != null:
				card.close()
		else:
			Sfx.trigger("build_close")
	if not visible:
		return
	_age += delta
	_screen = get_viewport_rect().size
	if _shown == null or _age >= REFRESH_SECONDS or _shown.state != _state():
		_read()


## What the player changes on the bar by hand, and where it stands. Any change here is read on the next frame.
func _state() -> Array:
	return [focus, paint_open, paint_focus, player.build_state, player.placing_id, player.paint_color, room, _screen]


## What the bar shows now, read again only when `_state` changed.
func _now() -> Shown:
	if _shown == null or _shown.state != _state():
		_read()
	return _shown


## Works out what the bar shows from one pass over the buildings, and stands the bar on the bottom edge of the
## screen, at the left of its room.
func _read() -> void:
	var list := entries()
	if is_showing():  # not `visible`, which lags the build state by a frame
		_follow_player(list)
	var now := Shown.new()
	now.state = _state()
	now.tab = PAINT if paint_open else _group_in(list)
	if not paint_open:
		now.open = _entries_of(list, now.tab)
	var id := String(list[focus].id) if not paint_open and focus >= 0 and focus < list.size() else ""
	now.selected = paint_focus if paint_open else now.open.find_custom(func(e: Dictionary) -> bool: return e.id == id)
	var tabs := _groups_of(list)
	tabs.append(PAINT)
	now.lay = _lay_out(tabs, ModelLoader.PAINT_PALETTE.size() + 1 if paint_open else now.open.size())
	size = now.lay.size
	var span := _span()
	position = Vector2(span.x, _screen.y - MARGIN - size.y)
	var slots: Array[Rect2] = now.lay.slots
	now.pointer_x = slots[now.selected].get_center().x if now.selected >= 0 and now.selected < slots.size() else size.x * 0.5
	now.card = card_info(id)
	var w := minf(CARD_W, span.y - span.x)
	var inner := w - 2.0 * CARD_PAD.x
	now.cost_rows = _cost_rows(now.card.costs, inner)
	now.key_rows = hint_rows(inner)
	var h := _card_height(now, inner)
	now.card_rect = Rect2(clampf(now.pointer_x - w * 0.5, 0.0, maxf(0.0, span.y - w - span.x)), -CARD_GAP - h, w, h)
	_shown = now
	_age = 0.0
	queue_redraw()


## While placing or painting, the selected slot is what the player holds.
func _follow_player(list: Array[Dictionary]) -> void:
	if player.build_state == Player.BuildState.PLACING:
		paint_open = false
		focus = maxi(0, list.find_custom(func(e: Dictionary) -> bool: return e.id == player.placing_id))
	elif player.build_state == Player.BuildState.PAINTING:
		paint_open = true
		paint_focus = ModelLoader.PAINT_PALETTE.size()
		for i in ModelLoader.PAINT_PALETTE.size():
			if String(ModelLoader.PAINT_PALETTE[i]["hex"]) == player.paint_color:
				paint_focus = i


## Lays the bar out for a screen of `view`.
func _place_dock(view: Vector2) -> void:
	_screen = view
	_read()


## Left and right x the bar and card may use.
func _span() -> Vector2:
	return room if room != Vector2.ZERO else Vector2(MARGIN, _screen.x - MARGIN)


## Height of the bar and the card over it.
func dock_height() -> float:
	return size.y + CARD_GAP + card_rect().size.y


## The bar and its card together, in screen coordinates.
func dock_rect() -> Rect2:
	var both := Rect2(Vector2.ZERO, size).merge(card_rect())
	return Rect2(position + both.position, both.size)


func _has_point(point: Vector2) -> bool:
	return Rect2(Vector2.ZERO, size).has_point(point) or card_rect().has_point(point)


# --- Model -----------------------------------------------------------------

## All listed buildings in group order: [{id, group, locked, affordable, missing}].
## Locked buildings and ones not revealed yet are left out, unless an open goal asks for them (locked ones then show
## dimmed); unaffordable ones stay, dimmed.
func entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if player == null or player.world == null:
		return out
	var sources := player.count_sources()
	var asked := _asked_ids()
	for group in Buildings.CATEGORIES:
		for id in Buildings.in_category(group):
			if not _is_revealed(id, asked):
				continue
			var missing := Buildings.missing_text(id, player.inventory, sources)
			out.append({"id": id, "group": group, "locked": is_locked(id), "affordable": missing == "", "missing": missing})
	return out


## Does the bar have a card for `id`? `asked` is `_asked_ids()`.
func _is_card(id: String, asked: Array[String]) -> bool:
	return Buildings.category_of(id) in Buildings.CATEGORIES and _is_revealed(id, asked)


func _is_revealed(id: String, asked: Array[String]) -> bool:
	if not id in asked and (not Buildings.is_listed(id, player.world.seen_items) or not _has_upgrade_base(id)):
		return false
	return not Buildings.is_reward(id) or player.world.colony.wishes.earned(id) > 0


## The buildings the open goals ask for.
func _asked_ids() -> Array[String]:
	var out: Array[String] = []
	if player.world.goals != null:
		for g in player.world.goals.active_goals():
			out.append_array(Goals.buildings_of(g))
	return out


## Drawn grey: the colony can't pay for it yet, or it is still locked.
static func is_dimmed(entry: Dictionary) -> bool:
	return entry.locked or not entry.affordable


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
	return _groups_of(entries())


static func _groups_of(list: Array[Dictionary]) -> Array[String]:
	var groups: Array[String] = []
	for e in list:
		var g: String = e.group
		if not g in groups:
			groups.append(g)
	return groups


## Currently open group id (derived from the focused card so focus and tab always stay in sync).
func active_group() -> String:
	return _group_in(entries())


func _group_in(list: Array[Dictionary]) -> String:
	return "" if list.is_empty() else String(list[clampi(focus, 0, list.size() - 1)].group)


## Entries belonging only to the currently open group.
func open_entries() -> Array[Dictionary]:
	var list := entries()
	return _entries_of(list, _group_in(list))


static func _entries_of(list: Array[Dictionary], group: String) -> Array[Dictionary]:
	return list.filter(func(e: Dictionary) -> bool: return e.group == group)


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


## The group buttons: the building groups, then Paint.
func tab_ids() -> Array[String]:
	var out := group_ids()
	out.append(PAINT)
	return out


## The open group button.
func open_tab() -> String:
	return PAINT if paint_open else active_group()


## Opens the group `group_id` and selects its first building.
func set_group(group_id: String) -> void:
	paint_open = group_id == PAINT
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


## Steps across the group buttons, Paint included, wrapping.
func jump_group(step: int) -> void:
	var groups := tab_ids()
	var was := open_tab()
	set_group(groups[posmod(groups.find(was) + step, groups.size())])
	if open_tab() != was:
		Sfx.trigger("build_focus")


## Moves focus inside the active group's grid (wrapping cleanly within the group).
func move_focus(dx: int, dy: int) -> void:
	if paint_open:
		var swatches := ModelLoader.PAINT_PALETTE.size() + 1
		paint_focus = posmod(paint_focus + dx + dy * int(_layout().columns), swatches)
		Sfx.trigger("build_focus")
		return
	var open := open_card_ids()
	var n := open.size()
	if n == 0:
		return
	var grp := active_group()
	var cur_id := focused_id()
	var local := maxi(0, open.find(cur_id))
	var cols: int = _layout().columns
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
		if paint_open:
			pick_paint()
			return ""
		return _pick(focused_id())
	return pick_digit()


## The building whose number key went down since the last call, or "". Also polled while placing.
func pick_digit() -> String:
	var nth := _digit_pressed()
	return pick_nth(nth) if nth >= 0 and not paint_open else ""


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
	for key: Key in DIGIT_KEYS:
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
		if player.build_state == Player.BuildState.MENU:  # while placing, the held building stays selected
			_hover(slot_at(motion.position))
		return
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	var group := _tab_at(click.position)
	if group != "":
		if player.build_state != Player.BuildState.MENU:
			player.open_menu()
		set_group(group)
		return
	var slot := slot_at(click.position)
	if slot < 0:
		return
	if paint_open:
		paint_focus = slot
		pick_paint()
		return
	focus = _global_index_of(active_group(), slot)
	var id := _pick(focused_id())
	if id != "":
		player.start_placing(id, true)


func _hover(slot: int) -> void:
	if slot < 0 or slot == selected_slot():
		return
	if paint_open:
		paint_focus = slot
	else:
		focus = _global_index_of(active_group(), slot)
	Sfx.trigger("ui_hover")


## Starts painting with the selected swatch.
func pick_paint() -> void:
	var is_reset := paint_focus >= ModelLoader.PAINT_PALETTE.size()
	player.start_painting("" if is_reset else String(ModelLoader.PAINT_PALETTE[paint_focus]["hex"]))
	Sfx.trigger("build_pick")


func _get_tooltip(at_position: Vector2) -> String:
	var group := _tab_at(at_position)
	if group == PAINT:
		return "Paint building accent (Shift: all of type, Reset: default)"
	if group != "":
		return InputSetup.with_keys("{prev}/{next} switches group")
	var slot := slot_at(at_position)
	if slot < 0:
		return ""
	if paint_open:
		return ModelLoader.paint_name("" if slot >= ModelLoader.PAINT_PALETTE.size() else String(ModelLoader.PAINT_PALETTE[slot]["hex"]))
	return InputSetup.with_keys("1-9 picks a building · {demolish} removes buildings")


# --- Layout ----------------------------------------------------------------

func _layout() -> Dictionary:
	return _now().lay


## Where everything in the bar is, in this control's coordinates: {size, tabs: [{group, rect}], slots: [Rect2], columns, divider}.
## One row when the `n` slots fit at MIN_SLOT or more, else more rows with the group buttons GROUP_COLUMNS to a row.
func _lay_out(groups: Array[String], n: int) -> Dictionary:
	var span := _span()
	var inner := span.y - span.x - 2.0 * PAD - DIVIDER_W
	var extra := RESET_W - SWATCH_W if paint_open else 0.0  # Reset is the last slot and wider
	var slot_w := SWATCH_W if paint_open else (SMALL_SLOT if n > MANY else SLOT)
	var group_columns := groups.size()
	var columns := maxi(1, n)
	var beside := inner - group_columns * GROUP - extra
	if columns * (slot_w + GAP) - GAP > beside:
		var shrunk := floorf((beside + GAP) / columns - GAP)
		if shrunk >= MIN_SLOT:
			slot_w = shrunk
		else:
			group_columns = mini(GROUP_COLUMNS, groups.size())
			beside = inner - group_columns * GROUP - extra
			columns = clampi(floori((beside + GAP) / (slot_w + GAP)), 1, columns)
	var slot_h := SLOT if paint_open else slot_w
	var slot_rows := ceili(float(maxi(1, n)) / columns)
	var group_rows := ceili(float(groups.size()) / group_columns)
	var slots_h := slot_rows * (slot_h + GAP) - GAP
	var groups_h := group_rows * (GROUP + GAP) - GAP
	var inner_h := maxf(slots_h, groups_h)
	var tabs: Array[Dictionary] = []
	for i in groups.size():
		var at := Vector2(PAD + (i % group_columns) * GROUP, PAD + (inner_h - groups_h) * 0.5 + (i / group_columns) * (GROUP + GAP))
		tabs.append({"group": groups[i], "rect": Rect2(at, Vector2.ONE * GROUP)})
	var left := PAD + group_columns * GROUP + DIVIDER_W
	var slots: Array[Rect2] = []
	for i in n:
		var at := Vector2(left + (i % columns) * (slot_w + GAP), PAD + (inner_h - slots_h) * 0.5 + (i / columns) * (slot_h + GAP))
		slots.append(Rect2(at, Vector2(slot_w + (extra if i == n - 1 else 0.0), slot_h)))
	return {
		"size": Vector2(left + columns * (slot_w + GAP) - GAP + extra + PAD, inner_h + 2.0 * PAD),
		"tabs": tabs, "slots": slots, "columns": columns, "divider": left - DIVIDER_W * 0.5,
	}


func _tab_at(pos: Vector2) -> String:
	for t: Dictionary in _layout().tabs:
		if (t.rect as Rect2).has_point(pos):
			return String(t.group)
	return ""


## The slot of the open group under `pos`, -1 when there is none.
func slot_at(pos: Vector2) -> int:
	var slots: Array[Rect2] = _layout().slots
	for i in slots.size():
		if slots[i].has_point(pos):
			return i
	return -1


## The selected slot in the open group, -1 when the group is empty.
func selected_slot() -> int:
	return _now().selected


## The card over the bar, in this control's coordinates: over the selected slot, inside the room.
func card_rect() -> Rect2:
	return _now().card_rect


func _card_height(now: Shown, inner: float) -> float:
	var h := 2.0 * CARD_PAD.y + NAME_H + ROW_GAP + now.key_rows.size() * (KEY_H + GAP) - GAP
	if not now.cost_rows.is_empty():
		h += ROW_GAP + now.cost_rows.size() * (COST_H + GAP) - GAP
	if now.card.info != "":
		h += ROW_GAP + _info_size(now.card.info, inner).y
	return h


func _info_size(text: String, width: float) -> Vector2:
	return ThemeDB.fallback_font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, width, FONT_TEXT)


## What the card says: {name, cells, power, costs: [{item, have, need, name, ok}], info, locked}. `id` defaults to the
## selected building, or the Paint group's text. The description steps aside while placing, and for a locked building
## it says what unlocks it.
func card_info(id := "" if paint_open else focused_id()) -> Dictionary:
	var costs: Array[Dictionary] = []
	if id == "":
		var text := PAINT_INFO if paint_open else ""
		return {"name": PAINT_NAME if paint_open else "Nothing to build yet", "cells": Vector2i.ZERO, "power": 0, "costs": costs,
			"info": text, "locked": false}
	costs.assign(Buildings.cost_lines(id, player.inventory, player.count_sources()))
	var is_placing := player.build_state == Player.BuildState.PLACING
	var locked := is_locked(id)
	var info := "" if is_placing else Buildings.info_of(id)
	if locked:
		info = Buildings.unlock_hint(id, player.world.seen_items)
	return {"name": Buildings.def(id).name, "cells": Buildings.size_of(id, 0), "power": roundi(Buildings.power_of(id)),
		"costs": costs, "info": info, "locked": locked}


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


## The card's bottom row: {key, verb} of what works in this state. An unbound action is left out.
func hints() -> Array[Dictionary]:
	var wanted := {}  # verb -> keys
	match player.build_state:
		Player.BuildState.PLACING:
			wanted["place"] = _bound_name("use")
			if Buildings.is_rotatable(player.placing_id) and Buildings.upgrade_from(player.placing_id) == "":
				wanted["rotate"] = _bound_name("rotate")
			wanted["remove"] = _bound_name("demolish")
			wanted["back"] = _bound_name("cancel")
		Player.BuildState.PAINTING:
			wanted = {"paint": _bound_name("use"), "undo": _bound_name("undo"), "close": _bound_name("cancel")}
		_:
			wanted = {"group": ("%s %s" % [_bound_name("prev"), _bound_name("next")]).strip_edges(),
				"pick": _bound_name("use"), "close": _bound_name("cancel")}
	var out: Array[Dictionary] = []
	for verb: String in wanted:
		if wanted[verb] != "":
			out.append({"key": wanted[verb], "verb": verb})
	return out


## The hints split into rows that fit `width`, each {key, verb, key_w, verb_w, w}. Longer key names after a
## rebind ("PageUp PageDown") need two rows.
func hint_rows(width: float) -> Array[Array]:
	var font := ThemeDB.fallback_font
	var rows: Array[Array] = []
	var x := INF
	for hint in hints():
		var key_w := font.get_string_size(hint.key, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SMALL).x + 2.0 * UiSpace.S
		var verb_w := font.get_string_size(hint.verb, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_TEXT).x
		var w := key_w + UiSpace.TIGHT + verb_w
		if x + w > width:
			rows.append([])
			x = 0.0
		rows[-1].append({"key": hint.key, "verb": hint.verb, "key_w": key_w, "verb_w": verb_w, "w": w})
		x += w + UiSpace.M
	return rows


# --- Drawing ---------------------------------------------------------------

func _draw() -> void:
	if _shown == null:
		return
	var lay := _shown.lay
	_draw_panel(Rect2(Vector2.ZERO, size))
	for t: Dictionary in lay.tabs:
		_draw_tab(String(t.group), t.rect, String(t.group) == _shown.tab)
	var x: float = lay.divider
	draw_line(Vector2(x, PAD + GAP), Vector2(x, size.y - PAD - GAP), Color(1, 1, 1, 0.11), 1.0)
	var slots: Array[Rect2] = lay.slots
	if paint_open:
		_draw_swatches(slots)
	else:
		for i in _shown.open.size():
			_draw_slot(_shown.open[i], slots[i], i)
	_draw_card()


func _draw_panel(r: Rect2) -> void:
	MenuTheme.draw_gradient_box(self, r, RADIUS, Color(MenuTheme.INDIGO, 0.94), Color(MenuTheme.DEEP, 0.94))
	MenuTheme.draw_rounded_outline(self, r, RADIUS, Color(1, 1, 1, 0.07), 1.0)


func _draw_tab(group: String, r: Rect2, active: bool) -> void:
	var color := MenuTheme.SUN if active else MenuTheme.DIM
	var at := r.position + Vector2((GROUP - GROUP_ICON) * 0.5, GAP)
	for line: Array in GROUP_ICONS[group]:
		draw_polyline(Transform2D(0.0, at) * PackedVector2Array(line), color, 1.9, true)
	draw_string(ThemeDB.fallback_font, Vector2(r.position.x, r.end.y - UiSpace.S), PAINT_NAME if group == PAINT else String(Buildings.CATEGORY_NAMES[group]),
		HORIZONTAL_ALIGNMENT_CENTER, r.size.x, FONT_SMALL, color)


func _box(bg: Color, ring: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(SLOT_RADIUS)
	if ring:
		sb.border_color = MenuTheme.SUN
		sb.set_border_width_all(2)
	return sb


func _draw_slot(e: Dictionary, r: Rect2, index: int) -> void:
	var id: String = e.id
	var selected := index == _shown.selected
	draw_style_box(_box(Color(MenuTheme.SUN, 0.19) if selected else Color(1, 1, 1, 0.05), selected), r)
	var ok := not is_dimmed(e)
	var icon := r.grow(-r.size.x * (1.0 - ICON_SHARE) * 0.5)
	var fade := Color(1, 1, 1, 1.0 if ok else SHORT_ALPHA)
	if icons != null:
		draw_texture_rect(icons.icon_for(id) if ok else icons.gray_icon_for(id), icon, false, fade)
	else:
		draw_style_box(_box(Buildings.def(id).color * fade, false), icon)
	if index < MAX_HOTKEYS:
		var at := r.position + Vector2(5.0, 14.0)
		draw_string_outline(ThemeDB.fallback_font, at, str(index + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SMALL, 4, Color(0, 0, 0, 0.8))
		draw_string(ThemeDB.fallback_font, at, str(index + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SMALL, MenuTheme.TEXT if selected else MenuTheme.DIM)
	if Buildings.upgrade_from(id) != "":
		var tip := Vector2(r.end.x - 10.0, r.position.y + 6.0)
		draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(5, 7), tip + Vector2(-5, 7)]), MenuTheme.TEAL)


func _draw_swatches(slots: Array[Rect2]) -> void:
	for i in slots.size():
		var is_reset := i == ModelLoader.PAINT_PALETTE.size()
		var color: Color = Color(1, 1, 1, 0.08) if is_reset else ModelLoader.PAINT_PALETTE[i]["color"]
		draw_style_box(_box(color, i == paint_focus), slots[i])
		if is_reset:
			draw_string(ThemeDB.fallback_font, Vector2(slots[i].position.x, slots[i].get_center().y + FONT_TEXT * 0.35), "Reset",
				HORIZONTAL_ALIGNMENT_CENTER, slots[i].size.x, FONT_TEXT, MenuTheme.TEXT)


## The cost lines split into rows that fit `width`, each {line, w}.
func _cost_rows(costs: Array[Dictionary], width: float) -> Array[Array]:
	var rows: Array[Array] = []
	var x := INF
	for line in costs:
		var text := "%d/%d %s" % [line.have, line.need, line.name]
		var w := COST_H + GAP + ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_TEXT).x
		if x + w > width:
			rows.append([])
			x = 0.0
		rows[-1].append({"line": line, "w": w})
		x += w + UiSpace.M
	return rows


func _draw_card() -> void:
	var r := _shown.card_rect
	_draw_panel(r)
	var tip := clampf(_shown.pointer_x, r.position.x + RADIUS + POINTER, r.end.x - RADIUS - POINTER)
	draw_colored_polygon(PackedVector2Array([Vector2(tip - POINTER, r.end.y - 0.5), Vector2(tip + POINTER, r.end.y - 0.5), Vector2(tip, r.end.y + POINTER)]),
		Color(MenuTheme.DEEP, 0.94))
	var font := ThemeDB.fallback_font
	var card := _shown.card
	var inner := r.size.x - 2.0 * CARD_PAD.x
	var at := r.position + CARD_PAD
	draw_string(MenuTheme.font(0, 0.5), at + Vector2(0, FONT_NAME), card.name, HORIZONTAL_ALIGNMENT_LEFT, inner, FONT_NAME, Color.WHITE)
	_draw_facts(card, Vector2(at.x + inner, at.y))
	at.y += NAME_H
	var rows := _shown.cost_rows
	for i in rows.size():
		at.y += ROW_GAP if i == 0 else GAP
		_draw_cost_row(rows[i], at)
		at.y += COST_H
	if card.info != "":
		at.y += ROW_GAP
		draw_multiline_string(font, at + Vector2(0, font.get_ascent(FONT_TEXT)), card.info, HORIZONTAL_ALIGNMENT_LEFT, inner, FONT_TEXT, -1, MenuTheme.CORAL if card.locked else Color(MenuTheme.TEXT, 0.8))
		at.y += _info_size(card.info, inner).y
	at.y += ROW_GAP
	for row: Array in _shown.key_rows:
		_draw_hint_row(row, at)
		at.y += KEY_H + GAP


func _draw_hint_row(row: Array, at: Vector2) -> void:
	var font := ThemeDB.fallback_font
	for hint: Dictionary in row:
		var key_w: float = hint.key_w
		var cap := _box(Color(1, 1, 1, 0.1), false)
		cap.set_corner_radius_all(UiSpace.RADIUS_CONTROL)
		draw_style_box(cap, Rect2(at, Vector2(key_w, KEY_H)))
		var line_y := at.y + KEY_H * 0.5 + FONT_SMALL * 0.38
		draw_string(font, Vector2(at.x, line_y), hint.key, HORIZONTAL_ALIGNMENT_CENTER, key_w, FONT_SMALL, MenuTheme.TEXT)
		at.x += key_w + UiSpace.TIGHT
		draw_string(font, Vector2(at.x, line_y), hint.verb, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_TEXT, MenuTheme.DIM)
		at.x += float(hint.verb_w) + UiSpace.M


## Footprint and power, right-aligned to `corner` on the name's row.
func _draw_facts(card: Dictionary, corner: Vector2) -> void:
	var font := ThemeDB.fallback_font
	var line_y := corner.y + FONT_NAME - 1.0
	var x := corner.x
	var power: int = card.power
	if power != 0:
		var color := MenuTheme.TEAL if power > 0 else MenuTheme.SUN
		var text := "%s%d" % ["+" if power > 0 else "-", absi(power)]
		x -= font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_TEXT).x
		draw_string(font, Vector2(x, line_y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_TEXT, color)
		x -= BOLT_SIZE
		var bolt := PackedVector2Array(BOLT)
		draw_colored_polygon(Transform2D(0.0, Vector2.ONE * BOLT_SIZE / 24.0, 0.0, Vector2(x, corner.y + UiSpace.TIGHT)) * bolt, color)
		x -= UiSpace.S
	var cells: Vector2i = card.cells
	if cells == Vector2i.ZERO:
		return
	var label := "%dx%d" % [cells.x, cells.y]
	x -= font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_TEXT).x
	draw_string(font, Vector2(x, line_y), label, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_TEXT, MenuTheme.DIM)
	x -= cells.x * FOOT_CELL + UiSpace.TIGHT
	var top := corner.y + (NAME_H - cells.y * FOOT_CELL) * 0.5
	for cy in cells.y:
		for cx in cells.x:
			draw_rect(Rect2(x + cx * FOOT_CELL, top + cy * FOOT_CELL, FOOT_CELL - 1.5, FOOT_CELL - 1.5), MenuTheme.DIM)


func _draw_cost_row(row: Array, at: Vector2) -> void:
	var font := ThemeDB.fallback_font
	var x := at.x
	var y := at.y + COST_H * 0.5 + FONT_TEXT * 0.35
	for part: Dictionary in row:
		var line: Dictionary = part.line
		var tx := x + COST_H + GAP
		if icons != null:
			draw_texture_rect(icons.icon_for(line.item), Rect2(Vector2(x, at.y), Vector2.ONE * COST_H), false)
		for piece: Array in [[str(line.have), MenuTheme.TEXT], ["/%d" % line.need, MenuTheme.DIM], [" %s" % line.name, MenuTheme.TEXT]]:
			draw_string(font, Vector2(tx, y), piece[0], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_TEXT, piece[1] if line.ok else MenuTheme.CORAL)
			tx += font.get_string_size(piece[0], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_TEXT).x
		x += part.w + UiSpace.M
