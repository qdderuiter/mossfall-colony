class_name Player
extends CharacterBody2D
## A colonist controlled by one player. Input comes from actions with this
## player's prefix ("p1_up", "p2_use" ...), so two players can share a screen.

signal message(text: String)

const SPEED := 240.0
const ACCEL := 1800.0
const REACH := 56.0  # how far in front of the feet the target cell is picked

@export var player_index := 1
@export var suit_color := Color(0.95, 0.92, 0.85):
	set(v):
		suit_color = v
		if sprite:
			sprite.suit_color = v
@export var accent_color := Color(0.25, 0.75, 0.85):
	set(v):
		accent_color = v
		if sprite:
			sprite.accent_color = v

var world: World
var inventory := Inventory.new(8)
var facing := Vector2.DOWN
var target_cell := Vector2i.ZERO
var mine_progress := 0.0  # 0..1 for the current hit
var build_mode := false
var build_index := 0
var sprite: ColonistSprite
var _prefix := "p1_"
var _marker: Node2D


func _ready() -> void:
	_prefix = "p%d_" % player_index
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 14
	shape.shape = circle
	add_child(shape)
	sprite = ColonistSprite.new()
	sprite.scale = Vector2.ONE * ColonistSprite.GAME_SCALE
	sprite.show_behind_parent = true  # keep the mining bar drawn on top
	sprite.suit_color = suit_color
	sprite.accent_color = accent_color
	add_child(sprite)
	_marker = preload("res://scripts/player/target_marker.gd").new()
	_marker.player = self
	add_child(_marker)


func _physics_process(delta: float) -> void:
	var dir := Input.get_vector(_prefix + "left", _prefix + "right", _prefix + "up", _prefix + "down")
	if dir.length() > 0.1:
		facing = _snap_facing(dir)
	velocity = velocity.move_toward(dir * SPEED, ACCEL * delta)
	var before := global_position
	move_and_slide()
	var moved := global_position.distance_to(before)
	if dir.length() > 0.1:
		sprite.face(dir)
	sprite.move(moved if moved > 0.5 else 0.0)
	target_cell = world.cell_of(global_position + facing * REACH) if world else Vector2i.ZERO
	if Input.is_action_just_pressed(_prefix + "build"):
		build_mode = not build_mode
		mine_progress = 0.0
	if build_mode:
		_process_build()
	elif world and world.building_at(target_cell) != null:
		mine_progress = 0.0
		if Input.is_action_just_pressed(_prefix + "use"):
			var msg := world.building_at(target_cell).interact(self)
			if msg != "":
				message.emit(msg)
	else:
		_process_use(delta)
	queue_redraw()


func selected_building() -> String:
	return Buildings.ORDER[build_index]


func _process_build() -> void:
	var n := Buildings.ORDER.size()
	if Input.is_action_just_pressed(_prefix + "next"):
		build_index = (build_index + 1) % n
	if Input.is_action_just_pressed(_prefix + "prev"):
		build_index = (build_index - 1 + n) % n
	if Input.is_action_just_pressed(_prefix + "demolish"):
		var b := world.building_at(target_cell)
		if b:
			var refund_left := 0
			for item in Buildings.DEFS[b.id].cost:
				refund_left += inventory.add(item, Buildings.DEFS[b.id].cost[item])
			world.remove_building(target_cell)
			message.emit("Removed %s%s" % [b.display_name(), " (some refund lost, inventory full)" if refund_left else ""])
	if Input.is_action_just_pressed(_prefix + "use"):
		var id := selected_building()
		var err := world.placement_error(id, target_cell)
		if err == "" and not Buildings.can_afford(id, inventory):
			err = "Need " + Buildings.cost_text(id, inventory)
		if err != "":
			message.emit(err)
			return
		Buildings.pay(id, inventory)
		world.place_building(id, target_cell)
		message.emit("Built " + Buildings.DEFS[id].name)


func _snap_facing(dir: Vector2) -> Vector2:
	if abs(dir.x) > abs(dir.y):
		return Vector2(sign(dir.x), 0)
	return Vector2(0, sign(dir.y))


func can_mine_target() -> bool:
	if world == null:
		return false
	return not world.deposit_at(target_cell).is_empty() or world.is_water(target_cell) \
		or world.building_at(target_cell) != null


func _process_use(delta: float) -> void:
	if not Input.is_action_pressed(_prefix + "use") or not can_mine_target():
		mine_progress = 0.0
		return
	var deposit := world.deposit_at(target_cell)
	var item: String = "water" if deposit.is_empty() else Items.DEPOSITS[deposit.type].item
	if not inventory.can_add(item):
		mine_progress = 0.0
		if Input.is_action_just_pressed(_prefix + "use"):
			message.emit("Inventory full")
		return
	var hit_time: float = Items.WATER_COLLECT_TIME if deposit.is_empty() else Items.DEPOSITS[deposit.type].hit_time
	mine_progress += delta / hit_time
	if mine_progress < 1.0:
		return
	mine_progress = 0.0
	if deposit.is_empty():
		inventory.add("water")
	else:
		var dropped := world.hit_deposit(target_cell)
		if dropped != "":
			_spawn_pickup(dropped, world.center_of(target_cell))


func _spawn_pickup(item: String, at: Vector2) -> void:
	var p := preload("res://scripts/world/pickup.gd").new()
	p.item_id = item
	p.global_position = at
	get_parent().add_child(p)


# --- Overlay: mining progress bar (the colonist itself is ColonistSprite) ---

func _draw() -> void:
	if mine_progress > 0.0:
		draw_rect(Rect2(-18, -72, 36, 5), Color(0, 0, 0, 0.5))
		draw_rect(Rect2(-18, -72, 36 * mine_progress, 5), accent_color)
