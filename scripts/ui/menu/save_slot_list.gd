class_name SaveSlotList
extends VBoxContainer
## Save slots as a row of postcards (SlotCard, up to 4 per row, then a second row). Used by the
## pause menu (save and load) and the main menu (load).

signal slot_chosen(slot: int)

const PER_ROW := 4
const CARD_GAP := UiSpace.M

var buttons := {}  # slot -> SlotCard (a NeonButton)
var infos := {}  # slot -> SaveSystem.summary(slot)


## Builds the cards for `slots`. When `for_saving` is false, empty slots can't be picked.
func setup(slots: Array, for_saving: bool) -> void:
	add_theme_constant_override("separation", CARD_GAP)
	var row: HBoxContainer
	for i in slots.size():
		if i % PER_ROW == 0:
			row = HBoxContainer.new()
			row.add_theme_constant_override("separation", CARD_GAP)
			add_child(row)
		var slot: int = slots[i]
		var info := SaveSystem.summary(slot)
		infos[slot] = info
		var card := SlotCard.new(slot, info, for_saving)
		if info.empty:
			card.tag = "EMPTY"
			card.disabled = not for_saving
		card.pressed.connect(func() -> void: slot_chosen.emit(slot))
		row.add_child(card)
		buttons[slot] = card


## Gives keyboard and gamepad focus to the first slot that can be picked.
func focus_first() -> void:
	for b: NeonButton in buttons.values():
		if not b.disabled:
			(func() -> void:
				if is_instance_valid(b) and b.is_inside_tree():
					b.grab_focus()).call_deferred()
			return
