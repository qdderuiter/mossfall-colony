class_name Player
extends CharacterBody2D
## A colonist controlled by one player. Input comes from actions with this
## player's prefix ("p1_up", "p2_use" ...), so two players can share a screen.

signal message(text: String)
signal passed_out
signal machine_panel_changed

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
var build_mode := false
var build_index := 0
var panel_machine: Machine = null  # the machine whose recipe panel is open (blocks movement)
var panel_index := 0
var sprite: ColonistSprite
var oxygen := TANK
var empty_time := 0.0
var refilling := false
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
	var dir := Input.get_vector(_prefix + "left", _prefix + "right", _prefix + "up", _prefix + "down")
	if panel_machine != null:
		_process_panel()
		dir = Vector2.ZERO
	if world:
		for slot in inventory.slots:
			if slot != null:
				world.note_item(slot.id)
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
	if panel_machine != null:
		mine_progress = 0.0
	elif Input.is_action_just_pressed(_prefix + "build"):
		build_mode = not build_mode
		mine_progress = 0.0
	if panel_machine != null:
		pass
	elif build_mode:
		_process_build()
	elif world and world.building_at(target_cell) != null:
		mine_progress = 0.0
		if Input.is_action_just_pressed(_prefix + "use"):
			var b := world.building_at(target_cell)
			var msg := b.interact(self)
			if msg != "":
				message.emit(msg)
			elif b is Machine:
				open_panel(b)
	else:
		_process_use(delta)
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


## Opens the recipe panel of a machine; movement and use drive the panel until it closes.
func open_panel(m: Machine) -> void:
	panel_machine = m
	var list := m.available_recipes()
	panel_index = maxi(0, list.find(m.recipe))
	machine_panel_changed.emit()


func close_panel() -> void:
	panel_machine = null
	machine_panel_changed.emit()


func _process_panel() -> void:
	if not is_instance_valid(panel_machine) or panel_machine.world == null:
		close_panel()
		return
	var list := panel_machine.available_recipes()
	var n := list.size()
	if Input.is_action_just_pressed(_prefix + "next") or Input.is_action_just_pressed(_prefix + "down"):
		panel_index = (panel_index + 1) % n
	if Input.is_action_just_pressed(_prefix + "prev") or Input.is_action_just_pressed(_prefix + "up"):
		panel_index = (panel_index - 1 + n) % n
	if Input.is_action_just_pressed(_prefix + "use"):
		panel_machine.set_recipe(list[panel_index], self)
		message.emit("%s: %s" % [panel_machine.display_name(), Recipes.recipe_name(list[panel_index])])
		close_panel()
	elif Input.is_action_just_pressed(_prefix + "build") or Input.is_action_just_pressed(_prefix + "demolish"):
		close_panel()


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
		if b and b.id == "crash_pod":
			message.emit("The crash pod stays")
		elif b:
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
		draw_rect(Rect2(-20, -92, 40, 5), Color(0, 0, 0, 0.5))
		draw_rect(Rect2(-20, -92, 40 * mine_progress, 5), accent_color)
