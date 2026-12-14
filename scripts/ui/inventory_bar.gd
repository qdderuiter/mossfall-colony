class_name InventoryBar
extends Control
## Layout and clicks of one player's inventory row and gear slots along the bottom edge. The HUD draws
## them; this control says where each slot is and equips the gear you click. Slots shrink when a
## backpack makes the row too long for the screen.

const SLOT := 52.0  # largest slot size
const GAP := 6.0
const EDGE := 16.0  # slots, from the screen's side and bottom edges
const PAD := 10.0  # the glass frame round the slots

var player: Player
var gear_first := false  # player 2 is right-aligned, so its gear slots sit left of the inventory
var slot_size := SLOT


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


## Sizes the bar to fit `room` px of screen width and puts it in its bottom corner of `view`.
func fit(view: Vector2, room: float) -> void:
	var n := player.inventory.slots.size()
	var cells := n + Gear.GEAR.size()
	# both frames' padding, the gap between the frames and the gaps between slots inside them
	var fixed := 4.0 * PAD + GAP + (n - 1 + Gear.GEAR.size() - 1) * GAP
	slot_size = minf(SLOT, floorf((room - fixed) / cells))
	size = Vector2(cells * slot_size + fixed, slot_size + 2.0 * PAD)
	var left := view.x - EDGE + PAD - size.x if gear_first else EDGE - PAD
	position = Vector2(left, view.y - EDGE - slot_size - PAD)


## Inventory slot `i`, in this control's coordinates.
func slot_rect(i: int) -> Rect2:
	var x := _gear_width() + GAP if gear_first else 0.0
	return Rect2(x + PAD + i * (slot_size + GAP), PAD, slot_size, slot_size)


## The `i`th gear slot (in `Gear.GEAR` order), in this control's coordinates.
func gear_rect(i: int) -> Rect2:
	var x := 0.0 if gear_first else _inventory_width() + GAP
	return Rect2(x + PAD + i * (slot_size + GAP), PAD, slot_size, slot_size)


## The glass frame round the inventory slots, in this control's coordinates.
func inventory_frame() -> Rect2:
	return slot_rect(0).merge(slot_rect(player.inventory.slots.size() - 1)).grow(PAD)


## The glass frame round the gear slots, in this control's coordinates.
func gear_frame() -> Rect2:
	return gear_rect(0).merge(gear_rect(Gear.GEAR.size() - 1)).grow(PAD)


## What to say about the inventory or gear slot under `at` (local), "" when there is none.
func hover_text(at: Vector2) -> String:
	var i := 0
	for slot: String in Gear.GEAR:
		if gear_rect(i).has_point(at):
			var worn: Dictionary = Gear.row(slot, player.gear[slot])
			var item: String = worn.item
			return "%s: %s" % [Items.item_name(item) if item != "" else Gear.GEAR[slot].label, worn.effect]
		i += 1
	for k in player.inventory.slots.size():
		var s = player.inventory.slots[k]
		if s != null and slot_rect(k).has_point(at):
			return Items.item_name(s.id) + ("  -  click to equip" if Gear.slot_of(s.id) != "" else "")
	return ""


func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT or GameSession.menu_open:
		return
	for i in player.inventory.slots.size():
		if slot_rect(i).has_point(click.position):
			player.equip(i)
			accept_event()


func _inventory_width() -> float:
	var n := player.inventory.slots.size()
	return n * slot_size + (n - 1) * GAP + 2.0 * PAD


func _gear_width() -> float:
	var n := Gear.GEAR.size()
	return n * slot_size + (n - 1) * GAP + 2.0 * PAD
