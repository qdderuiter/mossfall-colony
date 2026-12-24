class_name TradeShipView
extends Node3D
## Draws the orbital trade ship (#199) on the trade pad while it visits: the model's `anim_land` clip brings it
## down and opens the ramp, and runs backwards when it leaves.

## The ship has just come down (not when a save is loaded mid-visit).
signal landed

const MODEL := "res://assets/models/vehicles/trade_ship.glb"
const CLIP := "anim_land"
## Game hours after arrival within which a newly shown ship still flies in; later it already stands on the pad.
const ARRIVING_HOURS := 0.5

var world: World
var terrain: TerrainView
var ship: Node3D = null
var _player: AnimationPlayer
var _leaving := false


func setup(p_world: World) -> void:
	name = "TradeShipView"
	world = p_world
	terrain = p_world.terrain_view


func _process(_delta: float) -> void:
	var here := world.trade.is_visiting()
	if ship != null:
		_player.speed_scale = GameClock.speed()  # holds still on pause
		if _leaving and not _player.is_playing():
			ship.queue_free()
			ship = null
		elif not here and not _leaving:
			_leaving = true
			_player.play_backwards(CLIP)
	elif here:
		_arrive()


func _arrive() -> void:
	var pad := world.trade.pad()
	ship = ModelLoader.instance(MODEL)
	ship.name = "TradeShip"
	ship.position = Space.to_3d(pad.global_position, terrain.height_at_px(pad.global_position))
	add_child(ship)
	_leaving = false
	_player = ModelLoader.find_animation_player(ship)
	_player.play(CLIP)
	var since := GameClock.time_of_day() * 24.0 - Trade.ARRIVAL_HOUR
	if since > ARRIVING_HOURS:
		_player.seek(_player.current_animation_length, true)
	else:
		landed.emit()
