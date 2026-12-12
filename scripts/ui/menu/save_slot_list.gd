class_name SaveSlotList
extends VBoxContainer
## A column of save slots: a NeonButton per slot with its summary line underneath. Used by the
## pause menu (save and load) and the main menu (load).

signal slot_chosen(slot: int)

const BUTTON_WIDTH := 560.0
const SUMMARY_FONT := 14
const ROW_GAP := 4
const LIST_GAP := 8

var buttons := {}  # slot -> NeonButton
var infos := {}  # slot -> SaveSystem.summary(slot)


## Builds the rows for `slots`. When `for_saving` is false, empty slots can't be picked.
func setup(slots: Array, for_saving: bool) -> void:
	add_theme_constant_override("separation", LIST_GAP)
	for slot: int in slots:
		var info := SaveSystem.summary(slot)
		infos[slot] = info
		var row := VBoxContainer.new()
		row.add_theme_constant_override("separation", ROW_GAP)
		var b := NeonButton.new("AUTOSAVE" if slot == SaveSystem.AUTOSAVE else "SLOT %d" % slot)
		b.custom_minimum_size.x = BUTTON_WIDTH
		if info.empty:
			b.tag = "EMPTY"
			b.disabled = not for_saving
		b.pressed.connect(func() -> void: slot_chosen.emit(slot))
		row.add_child(b)
		if not info.empty:  # an empty slot already wears the EMPTY tag
			row.add_child(MenuTheme.label(info.text, SUMMARY_FONT, MenuTheme.DIM, 1))
		add_child(row)
		buttons[slot] = b


## Gives keyboard and gamepad focus to the first slot that can be picked.
func focus_first() -> void:
	for b: NeonButton in buttons.values():
		if not b.disabled:
			(func() -> void:
				if is_instance_valid(b) and b.is_inside_tree():
					b.grab_focus()).call_deferred()
			return
