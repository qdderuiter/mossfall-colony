class_name Bonfire
extends Building
## The festival bonfire: settlers gather round it (see Festivals); using it during a festival sends them back.
## Art is a stopgap built in code (logs, flame, lanterns) until the models of set B are in.

const FLAME := Color(1.0, 0.62, 0.22)
const WOOD := Color(0.42, 0.28, 0.18)
const LANTERN := Color(1.0, 0.84, 0.50)
const LANTERN_POSTS: Array[Vector2] = [Vector2(-0.55, -0.55), Vector2(0.55, -0.55), Vector2(-0.55, 0.55), Vector2(0.55, 0.55)]  # m from the fire


func info_text() -> String:
	var f: Dictionary = Festivals.EVENTS.festival
	return "Bonfire: settlers gather here every %dth day at %02d:00" % [f.day_interval, f.start_hour]


func use_hint(_player: Player) -> String:
	return "Space: send everyone back to work" if world.colony.festivals.active else ""


func interact(_player: Player) -> String:
	if not world.colony.festivals.active:
		return info_text()
	world.colony.festivals.dismiss()
	return "Everyone heads back to their routine"


func stopgap_model() -> Node3D:
	var root := Node3D.new()
	for i in 3:  # three crossed logs
		var log_mesh := _part(root, CylinderMesh.new(), WOOD, Vector3(0, 0.08, 0))
		var shape := log_mesh.mesh as CylinderMesh
		shape.top_radius = 0.07
		shape.bottom_radius = 0.07
		shape.height = 0.7
		log_mesh.rotation = Vector3(PI / 2.0, i * PI / 3.0, 0)
	var flame := _part(root, CylinderMesh.new(), FLAME, Vector3(0, 0.35, 0), true).mesh as CylinderMesh
	flame.top_radius = 0.0
	flame.bottom_radius = 0.2
	flame.height = 0.5
	for p in LANTERN_POSTS:
		var post := _part(root, BoxMesh.new(), WOOD, Vector3(p.x, 0.3, p.y)).mesh as BoxMesh
		post.size = Vector3(0.05, 0.6, 0.05)
		var lamp := _part(root, SphereMesh.new(), LANTERN, Vector3(p.x, 0.65, p.y), true).mesh as SphereMesh
		lamp.radius = 0.08
		lamp.height = 0.16
	return root


func _part(root: Node3D, mesh: PrimitiveMesh, color: Color, at: Vector3, glows := false) -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = glows
	mat.emission = color
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	root.add_child(mi)
	return mi


func _draw() -> void:
	draw_box(FLAME, 20.0, 30, 20)
