extends "res://scripts/buildings/crate.gd"
## The crash pod: the colony's home. A big crate that also makes a little
## power and refills oxygen tanks nearby.

const POWER := 6.0
const OXYGEN_RADIUS := 2.5  # tiles


func _on_setup() -> void:
	storage = Inventory.new(16)
	box_height = 36.0


func power_output() -> float:
	return POWER


func refills_oxygen_at(pos: Vector2) -> bool:
	return pos.distance_to(global_position) <= OXYGEN_RADIUS * World.TILE


func info_text() -> String:
	return "Crash pod: " + storage_text()


func _draw() -> void:
	# a tilted capsule half sunk into the sand, with a scorched ring
	draw_set_transform(Vector2(0, 14), 0, Vector2(1, 0.4))
	draw_circle(Vector2.ZERO, 44, Color(0.15, 0.1, 0.08, 0.35))
	draw_set_transform(Vector2(0, -10), -0.25, Vector2(1.0, 0.75))
	draw_circle(Vector2.ZERO, 30, Color(0.55, 0.55, 0.6))
	draw_circle(Vector2(-3, -4), 27, Color(0.88, 0.88, 0.90))
	draw_set_transform(Vector2.ZERO)
	draw_circle(Vector2(6, -16), 9, Color(0.3, 0.8, 0.95))
	draw_circle(Vector2(3, -19), 3, Color(1, 1, 1, 0.7))
	# oxygen zone
	var r := OXYGEN_RADIUS * World.TILE
	draw_arc(Vector2.ZERO, r, 0, TAU, 48, Color(0.5, 0.9, 1.0, 0.18), 2.0)
