class_name Mailbox
extends Building
## Fixed mailbox beside the crash pod that receives daily orbital postcards (see Letters).
## Shows a raised red flag only while unread mail waits. Gifts to claim, or unread mail, float above it.

const FLAG_NODE_NAME := "mail_flag"
const FLAG_UP_ROT_Z := 0.0  # upright when unread mail waits
const FLAG_DOWN_ROT_Z := -PI * 0.5  # folded flat once all mail is read


func _ready() -> void:
	add_child(RewardMarker.new(self, waiting_mail))


## Item id -> count over every unclaimed gift. With none, unread mail is one envelope (count 0: an icon alone).
func waiting_mail() -> Dictionary:
	var out := {}
	for id: String in world.letters.delivered.filter(world.letters.has_unclaimed_gift):
		var gift: Dictionary = Letters.entry(id).gift
		for item: String in gift:
			out[item] = int(out.get(item, 0)) + int(gift[item])
	if out.is_empty() and world.letters.has_unread():
		out[StatusLamps.ENVELOPE] = 0
	return out


func info_text() -> String:
	var unread := world.letters.unread_count()
	var total := world.letters.delivered.size()
	if unread > 0:
		return "Mailbox: %d new letter%s (%d total)" % [unread, "" if unread == 1 else "s", total]
	return "Mailbox: %d letter%s collected" % [total, "" if total == 1 else "s"]


func use_hint(player: Player) -> String:
	var unread := world.letters.unread_count()
	if unread > 0:
		return InputSetup.with_keys("{use}: read %d new letter%s" % [unread, "" if unread == 1 else "s"])
	return InputSetup.with_keys("{use}: open mailbox")


func has_mail_flag() -> bool:
	return world != null and world.letters.has_unread()


func interact(player: Player) -> String:
	MailboxScreen.open(player)
	return InputSetup.with_keys("Mailbox: reading postcards, {cancel} closes")


## Stand-in 3D mailbox until Codex delivers the glTF model (#247).
func stopgap_model() -> Node3D:
	var root := Node3D.new()

	var post_mat := StandardMaterial3D.new()
	post_mat.albedo_color = Color(0.42, 0.28, 0.18)
	post_mat.roughness = 0.85

	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.24, 0.44, 0.62)
	body_mat.roughness = 0.45
	body_mat.metallic = 0.35

	var flag_mat := StandardMaterial3D.new()
	flag_mat.albedo_color = Color(0.92, 0.26, 0.20)
	flag_mat.roughness = 0.35
	flag_mat.emission_enabled = true
	flag_mat.emission = Color(0.95, 0.28, 0.18)
	flag_mat.emission_energy_multiplier = 0.6

	var post := MeshInstance3D.new()
	var post_mesh := BoxMesh.new()
	post_mesh.size = Vector3(0.14, 0.95, 0.14)
	post.mesh = post_mesh
	post.material_override = post_mat
	post.position = Vector3(0.0, 0.475, 0.0)
	root.add_child(post)

	var box := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = Vector3(0.46, 0.34, 0.66)
	box.mesh = box_mesh
	box.material_override = body_mat
	box.position = Vector3(0.0, 1.08, 0.0)
	root.add_child(box)

	var roof := MeshInstance3D.new()
	var roof_mesh := CylinderMesh.new()
	roof_mesh.top_radius = 0.23
	roof_mesh.bottom_radius = 0.23
	roof_mesh.height = 0.66
	roof.mesh = roof_mesh
	roof.material_override = body_mat
	roof.rotation.x = PI * 0.5
	roof.position = Vector3(0.0, 1.25, 0.0)
	root.add_child(roof)

	var flag_pivot := Node3D.new()
	flag_pivot.name = FLAG_NODE_NAME
	flag_pivot.position = Vector3(0.28, 1.16, 0.08)
	var arm := MeshInstance3D.new()
	var arm_mesh := BoxMesh.new()
	arm_mesh.size = Vector3(0.06, 0.62, 0.06)
	arm.mesh = arm_mesh
	arm.material_override = flag_mat
	arm.position = Vector3(0.0, 0.31, 0.0)
	flag_pivot.add_child(arm)
	var pennant := MeshInstance3D.new()
	var pennant_mesh := BoxMesh.new()
	pennant_mesh.size = Vector3(0.06, 0.22, 0.28)
	pennant.mesh = pennant_mesh
	pennant.material_override = flag_mat
	pennant.position = Vector3(0.0, 0.51, -0.14)
	flag_pivot.add_child(pennant)
	root.add_child(flag_pivot)

	sync_flag(root)
	return root


## Updates the hinged red mail flag on `model` to reflect unread mail state.
func sync_flag(model: Node3D) -> void:
	if model == null:
		return
	var flag := model.find_child(FLAG_NODE_NAME, true, false) as Node3D
	if flag == null:
		return
	var up := has_mail_flag()
	flag.visible = up
	flag.rotation.z = FLAG_UP_ROT_Z if up else FLAG_DOWN_ROT_Z
