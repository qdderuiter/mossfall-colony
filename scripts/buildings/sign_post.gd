class_name SignPost
extends Building
## Sign post: a post with the player's own words, shown as its name tag. Use writes on it.
## Art is a stopgap built in code until the sign model (#336) is in.

const POST := Color(0.48, 0.34, 0.22)
const BOARD := Color(0.86, 0.72, 0.50)
const BOARD_GLOW := 0.3  # keeps the face light when the sun is behind the sign


func can_name() -> bool:
	return true


func use_hint(player: Player) -> String:
	return InputSetup.with_keys("{use}: write", player)


func info_text() -> String:
	return "Blank sign" if custom_name == "" else "Sign: %s" % custom_name


func stopgap_model() -> Node3D:
	var root := Node3D.new()
	var post := BoxMesh.new()
	post.size = Vector3(0.12, 1.1, 0.12)
	_part(root, post, POST, Vector3(0, 0.55, 0))
	var board := BoxMesh.new()
	board.size = Vector3(0.95, 0.5, 0.08)
	var face := _part(root, board, BOARD, Vector3(0, 0.95, 0.09), true)
	((face.mesh as PrimitiveMesh).material as StandardMaterial3D).emission_energy_multiplier = BOARD_GLOW
	return root
