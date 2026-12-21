class_name InventoryBar
extends Control
## Layout and clicks of one player's inventory row and gear slots along the bottom edge. The HUD draws
## them; this control says where each slot is and equips the gear you click. Slots shrink when a
## backpack makes the row too long for the screen.

const SLOT := 52.0  # largest slot size
const SORT_W := 34.0  # compact sort button at the end of the inventory row
const GAP := 6.0
const EDGE := 16.0  # slots, from the screen's side and bottom edges
const PAD := 10.0  # the glass frame round the slots

var player: Player
var gear_first := false  # player 2 is right-aligned, so its gear slots sit left of the inventory
var slot_size := SLOT
var sort_width := SORT_W


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


## Sizes the bar to fit `room` px of screen width and puts it in its bottom corner of `view`.
func fit(view: Vector2, room: float) -> void:
	var n := player.inventory.slots.size()
	var cells := n + Gear.GEAR.size()
	# both frames' padding, the gap between the frames, the gaps between slots, and the sort button
	var fixed := 4.0 * PAD + GAP + (n - 1 + Gear.GEAR.size() - 1) * GAP + GAP
	slot_size = minf(SLOT, floorf((room - fixed - SORT_W) / cells))
	sort_width = minf(SORT_W, slot_size)
	size = Vector2(cells * slot_size + sort_width + fixed, slot_size + 2.0 * PAD)
	var left := view.x - EDGE + PAD - size.x if gear_first else EDGE - PAD
	position = Vector2(left, view.y - EDGE - slot_size - PAD)


## Inventory slot `i`, in this control's coordinates.
func slot_rect(i: int) -> Rect2:
	var x := _gear_width() + GAP if gear_first else 0.0
	return Rect2(x + PAD + i * (slot_size + GAP), PAD, slot_size, slot_size)


## The bag sort button, right of the last inventory slot, in this control's coordinates.
func sort_rect() -> Rect2:
	var last := slot_rect(player.inventory.slots.size() - 1)
	return Rect2(last.end.x + GAP, last.position.y, sort_width, slot_size)


## The `i`th gear slot (in `Gear.GEAR` order), in this control's coordinates.
func gear_rect(i: int) -> Rect2:
	var x := 0.0 if gear_first else _inventory_width() + GAP
	return Rect2(x + PAD + i * (slot_size + GAP), PAD, slot_size, slot_size)


## The glass frame round the inventory slots and sort button, in this control's coordinates.
func inventory_frame() -> Rect2:
	return slot_rect(0).merge(sort_rect()).grow(PAD)


## The glass frame round the gear slots, in this control's coordinates.
func gear_frame() -> Rect2:
	return gear_rect(0).merge(gear_rect(Gear.GEAR.size() - 1)).grow(PAD)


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


## Moves part or all of slot `index` into the faced storage using `Inventory.move_stack`. Returns items moved.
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
	return player.inventory.move_stack(index, amount, dest)


## What to say about the inventory, sort button or gear slot under `at` (local), "" when there is none.
func hover_text(at: Vector2) -> String:
	var i := 0
	for slot: String in Gear.GEAR:
		if gear_rect(i).has_point(at):
			var worn: Dictionary = Gear.row(slot, player.gear[slot])
			var item: String = worn.item
			return "%s: %s" % [Items.item_name(item) if item != "" else Gear.GEAR[slot].label, worn.effect]
		i += 1
	if sort_rect().has_point(at):
		return "Sort bag"
	var has_target := transfer_destination() != null
	for k in player.inventory.slots.size():
		var s = player.inventory.slots[k]
		if s != null and slot_rect(k).has_point(at):
			var hint := ""
			if Gear.slot_of(s.id) != "":
				hint += "  -  click to equip"
			if has_target:
				hint += "  -  Ctrl: all, Shift: half, Right: 1"
			return Items.item_name(s.id) + hint
	return ""


func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or GameSession.menu_open:
		return
	if click.button_index == MOUSE_BUTTON_LEFT and sort_rect().has_point(click.position):
		player.inventory.sort()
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
				player.equip(i)
			accept_event()
			return


func _inventory_width() -> float:
	var n := player.inventory.slots.size()
	return n * slot_size + (n - 1) * GAP + GAP + sort_width + 2.0 * PAD


func _gear_width() -> float:
	var n := Gear.GEAR.size()
	return n * slot_size + (n - 1) * GAP + 2.0 * PAD
