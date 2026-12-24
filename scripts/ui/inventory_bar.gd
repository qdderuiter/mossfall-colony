class_name InventoryBar
extends Control
## Layout and clicks of one player's inventory row and gear slots along the bottom edge. The HUD draws
## them; this control says where each slot is and equips the gear you click. Slots shrink when a
## backpack makes the row too long for its room, and the slots wrap to a second row at MIN_SLOT.

const SLOT := 52.0  # largest slot size
const MIN_SLOT := 36.0  # smallest slot whose icon and count stay readable
const WRAPPED_ROWS := 2  # inventory rows once one row would need slots under MIN_SLOT
const SORT_W := 34.0  # compact sort button at the end of the inventory row
const GAP := float(UiSpace.TIGHT)
const EDGE := 16.0  # slots, from the screen's side and bottom edges
const PAD := float(UiSpace.TIGHT)  # the glass frame round the slots

var player: Player
var gear_first := false  # player 2 is right-aligned, so its gear slots sit left of the inventory
var slot_size := SLOT
var rows := 1  # inventory rows; the gear slots and sort button stay on the bottom one
var columns := Gear.BASE_SLOTS  # inventory slots per row


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


## Sizes the bar to fit `room` px of screen width and stands it on the bottom edge of a `view_height` screen.
## `x` is its left edge, or its right edge for a gear-first bar.
func fit(view_height: float, x: float, room: float) -> void:
	var n := player.inventory.slots.size()
	rows = 1 if _width_at(MIN_SLOT, n) <= room else WRAPPED_ROWS
	columns = ceili(float(n) / rows)
	var fixed := _width_at(0.0, columns)
	slot_size = clampf(floorf((room - fixed) / (columns + Gear.GEAR.size())), MIN_SLOT, SLOT)
	size = Vector2(_width_at(slot_size, columns), rows * slot_size + (rows - 1) * GAP + 2.0 * PAD)
	position = Vector2(x - size.x if gear_first else x, view_height - (EDGE - PAD) - size.y)


## The width of the bar at its most compact: MIN_SLOT slots, wrapped.
func narrowest_width() -> float:
	return _width_at(MIN_SLOT, ceili(float(player.inventory.slots.size()) / WRAPPED_ROWS))


## Inventory slot `i`, in this control's coordinates.
func slot_rect(i: int) -> Rect2:
	var x := _gear_width() + GAP if gear_first else 0.0
	var step := slot_size + GAP
	return Rect2(x + PAD + (i % columns) * step, PAD + floorf(float(i) / columns) * step, slot_size, slot_size)


## The bag sort button, right of the bottom inventory row, in this control's coordinates.
func sort_rect() -> Rect2:
	return Rect2(slot_rect(columns - 1).end.x + GAP, _bottom_row_y(), SORT_W, slot_size)


## The `i`th gear slot (in `Gear.GEAR` order), in this control's coordinates.
func gear_rect(i: int) -> Rect2:
	var x := 0.0 if gear_first else _inventory_width() + GAP
	return Rect2(x + PAD + i * (slot_size + GAP), _bottom_row_y(), slot_size, slot_size)


## The glass frame round the inventory slots and sort button, in this control's coordinates.
func inventory_frame() -> Rect2:
	return slot_rect(0).merge(slot_rect(columns - 1)).merge(sort_rect()).grow(PAD)


## The glass frame round the gear slots, in this control's coordinates.
func gear_frame() -> Rect2:
	return gear_rect(0).merge(gear_rect(Gear.GEAR.size() - 1)).grow(PAD)


## Only the two frames take the mouse: above the gear slots of a wrapped bar, clicks reach the world.
func _has_point(point: Vector2) -> bool:
	return inventory_frame().has_point(point) or gear_frame().has_point(point)


## How many items a stack click should move: right-click moves 1, Ctrl moves 100%, Shift moves 50% (rounded up).
static func transfer_amount(stack_count: int, ctrl: bool, shift: bool, right_click: bool) -> int:
	if stack_count <= 0:
		return 0
	if right_click:
		return 1
	if ctrl:
		return stack_count
	if shift:
		return Inventory.half_of(stack_count)
	return 0


## Storage inventory the player is currently facing (crate or silo), or null if none.
func transfer_destination() -> Inventory:
	if player == null or player.world == null:
		return null
	var b: Building = player.world.building_at(player.target_cell)
	if b != null and b.is_storage() and b.storage != null:
		return b.storage
	return null


## Moves part or all of slot `index` into the faced storage using `Inventory.move_stack`. Returns items moved
## (0 on a co-op client, whose host moves them).
func move_slot(index: int, ctrl: bool, shift: bool, right_click: bool) -> int:
	if player == null or index < 0 or index >= player.inventory.slots.size():
		return 0
	var s = player.inventory.slots[index]
	if s == null:
		return 0
	var dest := transfer_destination()
	if dest == null:
		return 0
	var amount := transfer_amount(int(s.count), ctrl, shift, right_click)
	if amount <= 0:
		return 0
	if player.world.requests != null:
		player.world.requests.ask(Requests.Act.MOVE_STACK, [index, s.id, player.target_cell, ctrl, shift, right_click], player)
		return 0
	return player.inventory.move_stack(index, amount, dest)


## What to say about the inventory, sort button or gear slot under `at` (local), "" when there is none.
func hover_text(at: Vector2) -> String:
	var slot := _gear_at(at)
	if slot != "":
		var worn: Dictionary = Gear.row(slot, player.gear[slot])
		var item: String = worn.item
		return "%s: %s" % [Items.item_name(item) if item != "" else Gear.GEAR[slot].label, worn.effect]
	if sort_rect().has_point(at):
		return "Sort bag"
	var held := _item_at(at)
	if held == "":
		return ""
	var hint := ""
	if Gear.slot_of(held) != "":
		hint += "  -  click to equip"
	elif held in Items.USABLE:
		hint += "  -  click to use"
	if transfer_destination() != null:
		hint += "  -  Ctrl: all, Shift: half, Right: 1"
	return Items.item_name(held) + hint


## The story of the gear piece or item under `at` (local), "" when there is neither.
func hover_story(at: Vector2) -> String:
	var slot := _gear_at(at)
	return Stories.of(Gear.icon(slot, player.gear[slot]) if slot != "" else _item_at(at))


## The gear slot drawn under `at`, "" when there is none.
func _gear_at(at: Vector2) -> String:
	var i := 0
	for slot: String in Gear.GEAR:
		if gear_rect(i).has_point(at):
			return slot
		i += 1
	return ""


## The id of the inventory item under `at`, "" over an empty slot or none.
func _item_at(at: Vector2) -> String:
	for k in player.inventory.slots.size():
		var s = player.inventory.slots[k]
		if s != null and slot_rect(k).has_point(at):
			return s.id
	return ""


func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or GameSession.menu_open:
		return
	if click.button_index == MOUSE_BUTTON_LEFT and sort_rect().has_point(click.position):
		player.sort_bag()
		accept_event()
		return
	var right_click := click.button_index == MOUSE_BUTTON_RIGHT
	if click.button_index != MOUSE_BUTTON_LEFT and not right_click:
		return
	for i in player.inventory.slots.size():
		if slot_rect(i).has_point(click.position):
			if right_click or click.ctrl_pressed or click.shift_pressed:
				move_slot(i, click.ctrl_pressed, click.shift_pressed, right_click)
			else:
				player.use_slot(i)
			accept_event()
			return


func _bottom_row_y() -> float:
	return PAD + (rows - 1) * (slot_size + GAP)


## The bar's width with `per_row` inventory slots of `slot` px in a row.
func _width_at(slot: float, per_row: int) -> float:
	# both frames' padding, the gap between the frames, the gaps between slots, and the sort button
	var fixed := 4.0 * PAD + GAP + (per_row - 1 + Gear.GEAR.size() - 1) * GAP + GAP + SORT_W
	return (per_row + Gear.GEAR.size()) * slot + fixed


func _inventory_width() -> float:
	return columns * slot_size + (columns - 1) * GAP + GAP + SORT_W + 2.0 * PAD


func _gear_width() -> float:
	var n := Gear.GEAR.size()
	return n * slot_size + (n - 1) * GAP + 2.0 * PAD
