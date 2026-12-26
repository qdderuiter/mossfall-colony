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
# The stand-in's look, gone when the real model lands.
const BASE_PIECES: Array[String] = ["plinth", "foot", "leg"]  # name prefixes of what holds the finished spire up
const WRECK_LEAN := 0.3  # radians
const WRECK_SINK_M := 0.55  # metres the leaning wreck is sunk, so no side of its plinth hangs in the air
const WRECK_TINT := Color(0.42, 0.34, 0.30)


static func show_stage(model: Node3D, spire: SignalSpire) -> void:
	if model.find_child(STAGE_BASE, true, false) == null:
		_add_stand_in_stages(model, spire.parts_total())
	(model.find_child(STAGE_BROKEN, true, false) as Node3D).visible = not spire.repaired
	(model.find_child(STAGE_BASE, true, false) as Node3D).visible = spire.repaired
	for part: Node3D in model.find_children(PART_PREFIX + "*", "Node3D", true, false):
		part.visible = spire.parts_done() >= part.name.trim_prefix(PART_PREFIX).to_int()


## TEMPORARY, until the broken and partly repaired models land: sorts the pieces of the finished spire into the nodes
## above, lowest first, and leans a dark copy of its legs over as the wreck.
static func _add_stand_in_stages(model: Node3D, part_count: int) -> void:
	var base_pieces: Array[Node] = []
	var part_pieces: Array[Node] = []
	for piece in model.get_children():
		if ModelLoader.mesh_instances(piece).is_empty():
			continue  # a lamp marker
		if BASE_PIECES.any(func(prefix: String) -> bool: return piece.name.begins_with(prefix)):
			base_pieces.append(piece)
		else:
			part_pieces.append(piece)
	part_pieces.sort_custom(func(a: Node3D, b: Node3D) -> bool: return _middle_height(a) < _middle_height(b))
	var base := _add_group(model, STAGE_BASE, base_pieces)
	for i in part_count:
		# spreads the pieces evenly: with 41 pieces and 33 parts, some parts add two
		var first := i * part_pieces.size() / part_count
		var end := (i + 1) * part_pieces.size() / part_count
		_add_group(model, "%s%02d" % [PART_PREFIX, i + 1], part_pieces.slice(first, end))
	var wreck := base.duplicate() as Node3D
	wreck.name = STAGE_BROKEN
	wreck.rotation.z = WRECK_LEAN
	wreck.position.y = -WRECK_SINK_M
	model.add_child(wreck)
	BuildingView.tint_model(wreck, WRECK_TINT)


static func _add_group(model: Node3D, group_name: String, pieces: Array[Node]) -> Node3D:
	var group := Node3D.new()
	group.name = group_name
	model.add_child(group)
	for piece in pieces:
		piece.owner = null  # the glTF root owns it, which would warn when it moves
		model.remove_child(piece)
		group.add_child(piece)
	return group


## Height (m) of the middle of `piece` in the model. Some meshes are built round the model's origin, not their own.
static func _middle_height(piece: Node3D) -> float:
	var mesh := piece as MeshInstance3D
	return (mesh.transform * mesh.get_aabb()).get_center().y if mesh != null else piece.position.y
