class_name RoverView
extends Node3D
## The rover under a driving player: shows it in place of their colonist model.

const TURN_RATE := 9.0  # exponential heading response per second

var model := RoverModel.new()
var _player: Player
var _terrain: TerrainView
var _colonist: Node3D
var _last := Vector2.ZERO  # px where the wheels were last turned


func setup(player: Player, terrain: TerrainView, colonist: Node3D) -> void:
	_player = player
	_terrain = terrain
	_colonist = colonist
	model.visible = false
	add_child(model)


func _process(delta: float) -> void:
	if not is_instance_valid(_player):
		return
	var driving := _player.rover.is_driving()
	var heading := atan2(_player.facing.x, _player.facing.y)  # the model's front is +Z, logic +Y
	if driving and not model.visible:
		model.rotation.y = heading
		_last = _player.global_position
	model.visible = driving
	_colonist.visible = not driving
	if not driving:
		return
	model.roll(_player.global_position.distance_to(_last) * Space.PX_TO_M)
	_last = _player.global_position
	model.position = Space.to_3d(_player.global_position, _terrain.height_at_px(_player.global_position))
	model.rotation.y = lerp_angle(model.rotation.y, heading, 1.0 - exp(-TURN_RATE * delta))
