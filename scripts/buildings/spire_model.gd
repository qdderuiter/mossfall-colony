class_name SpireModel
## Shows how far the Signal spire is (#854) by switching nodes of its model on and off. What signal_spire.glb must hold:
## - `stage_broken`: the wreck, shown until the base is repaired.
## - `stage_base`: the repaired base, shown from then on.
## - `part_01` to `part_33` (one per part in SignalSpire.NEEDS): `part_NN` shows once NN parts are in, whichever kind
##   they are, so the spire always grows from the bottom up.
## Anything outside these nodes always shows. `anim_ring` and the `emit_lens` mesh belong inside a part node.

const STAGE_BROKEN := "stage_broken"
const STAGE_BASE := "stage_base"
const PART_PREFIX := "part_"


static func show_stage(model: Node3D, spire: SignalSpire) -> void:
	(model.find_child(STAGE_BROKEN, true, false) as Node3D).visible = not spire.repaired
	(model.find_child(STAGE_BASE, true, false) as Node3D).visible = spire.repaired
	var installed := spire.parts_done()
	for part: Node3D in model.find_children(PART_PREFIX + "*", "Node3D", true, false):
		part.visible = installed >= part.name.trim_prefix(PART_PREFIX).to_int()
