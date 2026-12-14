class_name Pickup
extends Node2D
## A dropped item in the 2D logic layer. Spawns with a 0.3 s parabolic pop arc, then magnet-flies
## to the nearest player within 2.5 cells who has inventory space. Drawn in 3D by `Juice`.

const MAGNET_CELLS := 2.5  # magnet pull radius in grid cells
const MAGNET_RANGE := MAGNET_CELLS * World.TILE  # 160.0 logic px (2.5 cells)
const ARC_TIME := 0.3  # game seconds of the spawn pop arc before magnet pull can engage
const ARC_EPS := 1.0e-5  # float tolerance so frame steps land cleanly at ARC_TIME
const ARC_HEIGHT_MIN := 18.0  # minimum peak height (logic px) of the spawn arc
const ARC_HEIGHT_MAX := 26.0  # maximum peak height (logic px) of the spawn arc
const POP_SPEED_MIN := 44.0  # minimum outward ground speed (px/s) during the pop arc
const POP_SPEED_MAX := 84.0  # maximum outward ground speed (px/s) during the pop arc
const FLY_SPEED := 520.0  # magnet flight speed toward the player (px/s)
const COLLECT_DIST := 14.0  # distance (px) at which a magnetised pickup enters inventory
const DRAW_RADIUS := 6.0  # circle radius for fallback 2D debug draw
const HIGHLIGHT_RADIUS := 2.0  # highlight dot radius for fallback 2D debug draw

var item_id := ""
var height := 0.0  # current pop height above ground in logic px
var age := 0.0  # game seconds elapsed since spawn
var magnet_target: Player = null
var _vel := Vector2.ZERO
var _arc_peak := 22.0
var _settled := false


func _ready() -> void:
	add_to_group("pickups")
	if not _settled:
		var a := randf() * TAU
		_vel = Vector2.from_angle(a) * randf_range(POP_SPEED_MIN, POP_SPEED_MAX)
		_arc_peak = randf_range(ARC_HEIGHT_MIN, ARC_HEIGHT_MAX)


## What a save needs to drop this item again: its id and ground position (px).
func to_save() -> Dictionary:
	return {"item": item_id, "x": global_position.x, "y": global_position.y}


## Lies still on the ground instead of popping out of a deposit (used when a save is loaded).
func settle() -> void:
	_settled = true
	_vel = Vector2.ZERO
	height = 0.0
	age = ARC_TIME
	magnet_target = null


## True while the pickup is still travelling along its initial 0.3 s pop arc.
func is_in_arc() -> bool:
	return age < ARC_TIME - ARC_EPS


func _physics_process(delta: float) -> void:
	if GameSession.menu_open:
		return
	step(GameClock.scaled(delta))
	if is_visible_in_tree():
		queue_redraw()


## Advances the pop arc and magnet flight by `dt` game seconds.
func step(dt: float) -> void:
	if dt <= 0.0:
		return
	var prev_age := age
	age += dt
	var fly_dt := dt
	if prev_age < ARC_TIME - ARC_EPS:
		var arc_dt := minf(dt, ARC_TIME - prev_age)
		global_position += _vel * arc_dt
		if age < ARC_TIME - ARC_EPS:
			var u := clampf(age / ARC_TIME, 0.0, 1.0)
			height = 4.0 * _arc_peak * u * (1.0 - u)
			magnet_target = null
			return
		age = maxf(age, ARC_TIME)
		height = 0.0
		_vel = Vector2.ZERO
		fly_dt = maxf(0.0, age - ARC_TIME)
	magnet_target = _nearest_player()
	if magnet_target != null:
		var to := magnet_target.global_position - global_position
		var dist := to.length()
		if dist <= COLLECT_DIST or FLY_SPEED * fly_dt >= dist - COLLECT_DIST:
			if magnet_target.collect_pickup(item_id):
				queue_free()
				return
		elif fly_dt > 0.0 and dist > 0.0:
			global_position += (to / dist) * (FLY_SPEED * fly_dt)


func _nearest_player() -> Player:
	if not is_inside_tree():
		return null
	var best: Player = null
	var best_d := MAGNET_RANGE
	for p: Player in get_tree().get_nodes_in_group("players"):
		var d := p.global_position.distance_to(global_position)
		if d <= best_d and p.inventory.can_add(item_id):
			best = p
			best_d = d
	return best


func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.4))
	draw_circle(Vector2.ZERO, DRAW_RADIUS, Color(0.0, 0.0, 0.0, 0.3))
	draw_set_transform(Vector2.ZERO)
	var col := Items.item_color(item_id)
	draw_circle(Vector2(0.0, -DRAW_RADIUS - height), DRAW_RADIUS, col)
	draw_circle(Vector2(-2.0, -8.0 - height), HIGHLIGHT_RADIUS, col.lightened(0.5))
