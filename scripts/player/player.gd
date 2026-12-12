class_name Player
extends CharacterBody2D
## A colonist controlled by one player. Input comes from actions with this
## player's prefix ("p1_up", "p2_use" ...), so two players can share a screen.

signal message(text: String)
signal passed_out

## NONE: walking and mining. MENU: the build panel is open (the player stands still).
## PLACING: a building is chosen and follows the cursor.
enum BuildState { NONE, MENU, PLACING }

const SPEED := 240.0
const ACCEL := 1800.0
const REACH := 56.0  # how far in front of the feet the target cell is picked
const SWING_IMPACT := 5.5 / 8.0  # swing phase of the pick hitting the ground
const TANK := 100.0
const TANK_SECONDS := 150.0  # game seconds a full tank lasts
const REFILL_RATE := 25.0  # per game second
const PASS_OUT_AFTER := 60.0  # game seconds with an empty tank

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
var build_state := BuildState.NONE
var placing_id := ""
var menu: BuildMenu  # set by the HUD
var sprite: ColonistSprite
var oxygen := TANK
var empty_time := 0.0
var refilling := false
var build_mode: bool:
	get:
		return build_state != BuildState.NONE
	set(v):
		build_state = BuildState.MENU if v else BuildState.NONE
var _prefix := "p1_"
var _marker: Node2D
var _steps: Footsteps


func _ready() -> void:
	_prefix = "p%d_" % player_index
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 14
	shape.shape = circle
	add_child(shape)
	var shadow := preload("res://scripts/player/contact_shadow.gd").new()
	shadow.show_behind_parent = true
	add_child(shadow)
	sprite = ColonistSprite.new()
	sprite.scale = Vector2.ONE * ColonistSprite.GAME_SCALE
	sprite.show_behind_parent = true  # keep the mining bar drawn on top
	sprite.suit_color = suit_color
	sprite.accent_color = accent_color
	add_child(sprite)
	_steps = Footsteps.new()
	add_child(_steps)
	_marker = preload("res://scripts/player/target_marker.gd").new()
	_marker.player = self
	add_child(_marker)


func _physics_process(delta: float) -> void:
	var dir := Vector2.ZERO
	if build_state != BuildState.MENU:  # in the menu the movement keys move the focus instead
		dir = Input.get_vector(_prefix + "left", _prefix + "right", _prefix + "up", _prefix + "down")
	if dir.length() > 0.1:
		facing = _snap_facing(dir)
	_process_oxygen(GameClock.scaled(delta))
	var speed := SPEED * (0.4 if oxygen <= 0.0 else 1.0)
	velocity = velocity.move_toward(dir * speed, ACCEL * delta)
	var before := global_position
	move_and_slide()
	var moved := global_position.distance_to(before)
	if world and moved > 0.5:
		_steps.walk(moved, world.gen.region_at(world.cell_of(global_position)))
	if dir.length() > 0.1:
		sprite.face(dir)
	target_cell = world.cell_of(global_position + facing * REACH) if world else Vector2i.ZERO
	_process_build_input(delta)
	if is_swinging():
		# Impact (frame 5 of 8) lands exactly when a hit completes.
		sprite.swing(fposmod(mine_progress + SWING_IMPACT, 1.0), facing)
	else:
		sprite.move(moved if moved > 0.5 else 0.0)
	queue_redraw()


## True while the pickaxe is out: mining a deposit (not collecting water).
func is_swinging() -> bool:
	return not build_mode and mine_progress > 0.0 and world != null \
		and not world.deposit_at(target_cell).is_empty()


func _process_oxygen(dt: float) -> void:
	if world == null or dt <= 0.0:
		return
	refilling = false
	for b in world.buildings.values():
		if b.has_method("refills_oxygen_at") and b.refills_oxygen_at(global_position):
			var want: float = min(REFILL_RATE * dt, TANK - oxygen)
			oxygen += b.draw_oxygen(want) if b.has_method("draw_oxygen") else want
			refilling = true
			break
	if not refilling:
		oxygen = max(0.0, oxygen - TANK / TANK_SECONDS * dt)
	if oxygen > 0.0:
		empty_time = 0.0
		return
	empty_time += dt
	if empty_time >= PASS_OUT_AFTER:
		pass_out()


## Out of oxygen for too long: lose what you carry and wake up at the crash pod.
func pass_out() -> void:
	for i in inventory.slots.size():
		inventory.slots[i] = null
	inventory.changed.emit()
	oxygen = TANK
	empty_time = 0.0
	velocity = Vector2.ZERO
	var pod := world.find_building("crash_pod")
	if pod:
		global_position = pod.global_position + Vector2(0, World.TILE)
	message.emit("You passed out and woke up at the crash pod")
	passed_out.emit()


## Opens the build panel (and stops mining).
func open_menu() -> void:
	build_state = BuildState.MENU
	mine_progress = 0.0


## Closes the panel or ends placement; back to walking and mining.
func close_build() -> void:
	build_state = BuildState.NONE
	placing_id = ""


## Starts placing `id` (chosen from the panel).
func start_placing(id: String) -> void:
	placing_id = id
	build_state = BuildState.PLACING
	mine_progress = 0.0


## One frame of build input: B and cancel, the panel, placing and removing, or normal use and mining.
func _process_build_input(delta: float) -> void:
	var was := build_state
	if Input.is_action_just_pressed(_prefix + "build"):
		if was == BuildState.NONE:
			open_menu()
		else:
			close_build()
		return
	if build_state != BuildState.NONE and Input.is_action_just_pressed(_prefix + "cancel"):
		close_build()
		return
	match build_state:
		BuildState.MENU:
			if menu != null:
				var id := menu.handle_input(_prefix)
				if id != "":
					start_placing(id)
		BuildState.PLACING:
			_process_placing()
		_:
			_process_normal(delta)


func _process_normal(delta: float) -> void:
	if Input.is_action_just_pressed(_prefix + "demolish"):
		demolish_at(target_cell)
	if world and world.building_at(target_cell) != null:
		mine_progress = 0.0
		if Input.is_action_just_pressed(_prefix + "use"):
			var msg := world.building_at(target_cell).interact(self)
			if msg != "":
				message.emit(msg)
	else:
		_process_use(delta)


func _process_placing() -> void:
	if Input.is_action_just_pressed(_prefix + "demolish"):
		demolish_at(target_cell)
	if Input.is_action_just_pressed(_prefix + "use"):
		place_here()


## Removes the building covering `cell` with a full refund (the crash pod stays).
func demolish_at(cell: Vector2i) -> void:
	var b := world.building_at(cell)
	if b and b.id == "crash_pod":
		message.emit("The crash pod stays")
	elif b:
		var refund_left := 0
		for item in Buildings.def(b.id).cost:
			refund_left += inventory.add(item, Buildings.def(b.id).cost[item])
		world.remove_building(cell)
		message.emit("Removed %s%s" % [b.display_name(), " (some refund lost, inventory full)" if refund_left else ""])


## Places the chosen building at the target cell if it is allowed and paid for.
func place_here() -> void:
	var id := placing_id
	var err := world.placement_error(id, target_cell)
	if err == "":
		err = Buildings.missing_text(id, inventory)
	if err != "":
		message.emit(err)
		return
	Buildings.pay(id, inventory)
	world.place_building(id, target_cell)
	message.emit("Built " + Buildings.def(id).name)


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
		draw_rect(Rect2(-20, -92, 40, 5), Color(0, 0, 0, 0.5))
		draw_rect(Rect2(-20, -92, 40 * mine_progress, 5), accent_color)
