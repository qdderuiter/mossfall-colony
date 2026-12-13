extends Node2D
## A dropped item. It pops out of the deposit, then flies to the nearest
## player who has room for it.

const MAGNET_RANGE := 160.0
const FLY_SPEED := 520.0

var item_id := ""
var _vel := Vector2.ZERO
var _height := 0.0
var _vz := 0.0
var _age := 0.0


func _ready() -> void:
	add_to_group("pickups")
	var a := randf_range(-PI, 0)  # pop out upwards-ish
	_vel = Vector2.from_angle(a) * randf_range(40, 90)
	_vz = randf_range(120, 180)


## What a save needs to drop this item again: its id and ground position (px).
func to_save() -> Dictionary:
	return {"item": item_id, "x": global_position.x, "y": global_position.y}


## Lies still on the ground instead of popping out of a deposit (used when a save is loaded).
func settle() -> void:
	_vel = Vector2.ZERO
	_vz = 0.0


func _physics_process(delta: float) -> void:
	if GameClock.is_paused():
		return
	_age += delta
	_vz -= 600 * delta
	_height = max(0.0, _height + _vz * delta)
	if _height == 0.0:
		_vz = 0.0
		_vel *= 0.85
	global_position += _vel * delta
	if _age > 0.35:
		var target := _nearest_player()
		if target:
			var to := target.global_position - global_position
			if to.length() < 14:
				if target.inventory.add(item_id) == 0:
					queue_free()
					return
			global_position += to.normalized() * min(FLY_SPEED * delta, to.length())
	queue_redraw()


func _nearest_player() -> Player:
	var best: Player = null
	var best_d := MAGNET_RANGE
	for p in get_tree().get_nodes_in_group("players"):
		var d: float = p.global_position.distance_to(global_position)
		if d < best_d and p.inventory.can_add(item_id):
			best = p
			best_d = d
	return best


func _draw() -> void:
	draw_set_transform(Vector2(0, 0), 0, Vector2(1, 0.4))
	draw_circle(Vector2.ZERO, 6, Color(0, 0, 0, 0.3))
	draw_set_transform(Vector2.ZERO)
	var col := Items.item_color(item_id)
	draw_circle(Vector2(0, -6 - _height), 6, col)
	draw_circle(Vector2(-2, -8 - _height), 2, col.lightened(0.5))
