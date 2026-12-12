extends "res://tests/screenshot.gd"
## Fixed seed-42 demo planting for art review only. Runtime scattering belongs to #105.

# Offsets in metres from the demo player, leaving the machines and approach open.
const BEDS := [
	Vector2(-5.3, -2.4), Vector2(-4.3, -1.5), Vector2(-3.1, 0.1),
	Vector2(-4.4, 1.1), Vector2(-5.4, 1.5), Vector2(-3.0, 3.2),
	Vector2(-1.9, 3.7), Vector2(1.7, 3.5), Vector2(4.7, 3.3),
	Vector2(6.6, 2.8), Vector2(6.9, -2.1), Vector2(5.2, -3.2),
]
const BORDER := ["tuft", "grass", "lime", "grass", "tuft", "grass"]


func _demo_base(main: Node) -> void:
	super._demo_base(main)
	var player: Player = main.get_node("Logic/Objects/Player1")
	var rng := RandomNumberGenerator.new()
	rng.seed = 101
	for i in BEDS.size():
		var bed: Vector2 = BEDS[i]
		var centre := "rosette" if i % 3 != 1 else "lime"
		_plant(main, player.global_position, bed, centre, rng)
		for j in BORDER.size():
			var offset := Vector2.from_angle(j * TAU / BORDER.size() + rng.randf_range(-0.2, 0.2))
			offset *= rng.randf_range(0.43, 0.76)
			var id: String = "blossom" if j == 0 and i % 3 == 0 else BORDER[j]
			_plant(main, player.global_position, bed + offset, id, rng)


func _plant(main: Node, origin: Vector2, offset: Vector2, id: String, rng: RandomNumberGenerator) -> void:
	var px := origin + offset / Space.PX_TO_M
	var model := ModelLoader.instance("res://assets/models/meadow/%s.glb" % id)
	model.position = Space.to_3d(px, main.views.terrain.height_at_px(px))
	model.rotation.y = rng.randf_range(0.0, TAU)
	model.scale = Vector3.ONE * rng.randf_range(0.8, 1.18)
	main.views.add_child(model)
