class_name RoverDrive
extends RefCounted
## One player's vehicle mode (#197). While driving, the rover is off the map and its saved record travels with the
## driver, so it is saved and streamed to co-op clients as part of the player. Getting out parks it as a building again.

const SPEED_MULT := 3.0  # driving speed against walking speed on the same ground
const BODY_RADIUS := 44.0  # collision circle in logic px: inside the 128 px footprint, wider than one cell
const WALK_RADIUS := 14.0  # the colonist's own collision circle
const PARK_REACH := 2  # cells around the driver's cell searched for a parking spot
const NO_SPOT := Vector2i(-1, -1)
const NO_ROOM := "No room to get out here"

var record := {}  # the driven rover's Building.to_save(), empty on foot


func is_driving() -> bool:
	return not record.is_empty()


## Takes over `saved` (empty = on foot) and gives `player` the matching body.
func set_record(player: Player, saved: Dictionary) -> void:
	record = saved.duplicate(true)
	apply_body(player)


## The rover blocks on water, deposits and buildings only; on foot, trees and bio plants block too.
func apply_body(player: Player) -> void:
	if player.body_shape == null:  # not in the tree yet; _ready applies it
		return
	player.body_shape.radius = BODY_RADIUS if is_driving() else WALK_RADIUS
	player.collision_mask = World.SOLID_LAYER if is_driving() else World.SOLID_LAYER | World.SOFT_LAYER


func enter(player: Player, rover: Rover) -> String:
	if is_driving():
		return ""
	var saved := rover.to_save()
	var centre := rover.global_position
	rover.boarding = true
	player.world.remove_building(rover.cell)
	player.close_build()
	player.fishing.stop()
	player.mine_progress = 0.0
	player.velocity = Vector2.ZERO
	set_record(player, saved)
	player.global_position = centre
	return InputSetup.with_keys("Driving the rover, {use} gets out", player)


## What the keys do while driving besides moving: use gets out. A co-op client asks the host to.
func handle_input(player: Player, frame: PlayerInput) -> void:
	if not frame.pressed.has("use") or GameClock.is_paused():
		return
	if player.world.requests != null:
		player.world.requests.ask(Requests.Act.KEYS, [PlayerInput.to_bits(["use"] as Array[String]), false], player)
	elif not park(player):
		player.message.emit(NO_ROOM)


## Parks the rover on the nearest free 2x2 spot and puts the driver beside it. False when there is no room.
func park(player: Player) -> bool:
	if not is_driving():
		return true
	var world := player.world
	var spot := _find_spot(player)
	if spot.is_empty():
		return false
	var saved := record
	set_record(player, {})
	var rover := world.place_building(Rover.ID, spot.anchor, _quarter_turns(player.facing))
	rover.from_save(saved)
	player.global_position = world.center_of(spot.seat)
	player.facing = Vector2(spot.toward)
	player.target_cell = spot.seat + spot.toward
	player.velocity = Vector2.ZERO
	return true


## {anchor, seat, toward}: the closest footprint the rover fits on with a free cell beside it, and which way the
## driver standing there faces to see it. Empty when there is none.
func _find_spot(player: Player) -> Dictionary:
	var here := player.world.cell_of(player.global_position)
	var anchors: Array[Vector2i] = []
	for dy in range(-PARK_REACH, PARK_REACH + 1):
		for dx in range(-PARK_REACH, PARK_REACH + 1):
			anchors.append(here + Vector2i(dx, dy))
	var from := player.global_position
	var half := Vector2.ONE * World.TILE / 2.0  # from the anchor's centre to the middle of a 2x2 footprint
	anchors.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return from.distance_squared_to(player.world.center_of(a) + half) < from.distance_squared_to(player.world.center_of(b) + half))
	for anchor in anchors:
		var cells := Buildings.footprint(Rover.ID, anchor, 0)
		if not cells.all(func(c: Vector2i) -> bool: return _is_free(player, c)):
			continue
		var best := {}
		var best_distance := INF
		for c in cells:
			for side: Vector2i in World.NEIGHBOURS:
				var seat := c + side
				var distance := from.distance_squared_to(player.world.center_of(seat))
				if (side.x == 0 or side.y == 0) and not cells.has(seat) and distance < best_distance and _is_free(player, seat):
					best = {"anchor": anchor, "seat": seat, "toward": -side}
					best_distance = distance
		if not best.is_empty():
			return best
	return {}


## Can the rover or its driver stand on `cell`? No water, building, deposit (trees too) or anything else in the way.
func _is_free(player: Player, cell: Vector2i) -> bool:
	var world := player.world
	if not world.gen.in_bounds(cell) or world.gen.is_water(cell) or world.building_at(cell) != null:
		return false
	if world.gen.deposits.has(cell) or world.poi.spots.has(cell) or world.forestry.saplings.has(cell):
		return false
	if world.sky_drops.blocks(cell) or world.fauna.animal_at(cell) != null:
		return false
	for other: Node2D in player.get_tree().get_nodes_in_group("players"):
		if other != player and world.cell_of(other.global_position) == cell:
			return false
	return true


## The building rotation whose front points along `heading`: 0 down, 1 left, 2 up, 3 right.
static func _quarter_turns(heading: Vector2) -> int:
	return posmod(roundi(-atan2(heading.x, heading.y) / (PI / 2.0)), 4)
