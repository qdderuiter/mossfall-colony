class_name Player
extends CharacterBody2D
## A colonist controlled by one player. Local controls or an injected frame
## supply that player's movement and actions.

signal message(text: String)
signal machine_panel_changed
signal settler_card_requested(s: Settler)  # a settler was used: the HUD opens its card
signal name_requested(b: Building)  # the HUD opens the naming field for `b`
signal buddy_bag_requested(bot: BuddyBot)  # the buddy bot was used: hook for a bag panel
signal fish_caught(item: String, cm: int, first: bool)  # a fish was landed: the HUD shows the catch card
signal settler_bark_requested(s: Settler, text: String)  # sitting near a settler triggers a short bark
signal screen_requested(view: Requests.View, cell: Vector2i)  # host: what a co-op client's player opened, for their own screen

## NONE: walking and mining. MENU: the build panel is open (the player stands still).
## PLACING: a building is chosen and follows the cursor. PAINTING: a paint swatch is active.
enum BuildState { NONE, MENU, PLACING, PAINTING, PASTING }

const CRATE := preload("res://scripts/buildings/crate.gd")
const SPEED := 240.0
const ACCEL := 1800.0
const SLOW_SPEED := 96.0  # px/s while the slow-walk key is held: under Fauna.FAST_SPEED, so animals stay
const REACH := 56.0  # how far in front of the feet the target cell is picked
const BUILD_RANGE := 8.0  # cells from the colonist within which the mouse can place
## Metres above the ground at which a click may have hit an object, nearest first: rock body, ground, tree canopy.
const CLICK_LIFTS: Array[float] = [0.5, 0.0, 1.5]
const MOUSE_IDLE := 1.5  # seconds after the last mouse move during which the mouse picks the cell
const DAY_LIGHT_MIN := 0.5  # daylight above this counts as day for the power advice
const NO_CELL := Vector2i(-1, -1)
const PASTE_LEAD_MAX := 7  # cells; with the faced cell it stays inside BUILD_RANGE, which a co-op host checks
const NO_POINTER := Vector2.INF  # the mouse has not moved since this player last walked
const CHOP_TOOL := "tool"  # gear slot whose tool fells trees: the pick every colonist carries
const DRAG_MAX_CELLS := 64  # most cells one drag step walks over (a mouse flick across the screen)
const DRAG_FRAME_CELLS := 3  # most cells a held stroke walks in one frame; a longer cursor jump (a hitch) lays nothing
const HOTBAR_SIZE := 5  # recently placed buildings kept for keys 1..5
const SWING_IMPACT := 5.5 / 8.0  # phase of the "mine" clip where the pick hits (colonist_motion.py)
const SIT_TIME_SCALE := 4.0  # fast-forward speed while sitting at dusk (or toggled on)
const SIT_SOCIAL_RADIUS_CELLS := 4.0  # cells from the seat within which settlers react
const SIT_DUSK_HOUR_START := 17.0  # evening start, matching Barks.time_band
const SIT_DUSK_HOUR_END := 21.0
const TAP_CAST_SECONDS := 0.25  # a use press this short casts; a longer hold fills water (Items.WATER_COLLECT_TIME)
const QUEUE_MANY := 10  # batches that Shift adds to a machine's queue at once
const BUILDING_KEYS: Array[String] = ["use", "next", "prev", "load", "name"]  # first pressed wins: E is both use and next
## What a co-op client's player presses and holds while walking; the host does what it means there.
const PRESS_KEYS: Array[String] = ["use", "next", "prev", "load", "fish", "scan", "name"]
const HELD_KEYS: Array[String] = ["use", "fish", "slow"]
const REMOTE_TIMEOUT := 0.5  # seconds without a word from the client after which its held keys count as let go

## What one try at placing a building came to.
enum PlaceResult { PLACED, BLOCKED, BROKE }

@export var player_index := 1
@export var suit_color := Color(0.95, 0.92, 0.85)
@export var accent_color := Color(0.25, 0.75, 0.85)

var world: World
var inventory := Inventory.new(Gear.BASE_SLOTS)
var gear := Gear.base()  # slot -> tier worn (see Gear)
var facing := Vector2.DOWN
var target_cell := Vector2i.ZERO
var mine_progress := 0.0  # 0..1 for the current hit
var build_state := BuildState.NONE
var placing_id := ""
var placing_from_menu := false  # picked in the build bar: cancel goes back to it
var placing_rot := 0  # quarter turns of the building being placed
var paint_color := ""  # active paint swatch hex without '#', or "" to reset to default (#244)
var recent_buildings: Array[String] = []  # building ids placed, newest first, no duplicates
var paste_pieces: Array[Dictionary] = []  # the copied layout being pasted, turned as the player turned it (see Blueprint)
var select_from := NO_CELL  # where the Shift-drag selection started, NO_CELL when none is going on
var select_to := NO_CELL
var _pointer_at := NO_POINTER  # where the mouse last moved on screen; Q then means the building under it
var cursor_cell := Vector2i.ZERO  # the cell the placement cursor is on (mouse or facing)
var menu: BuildMenu  # set by the HUD
var panel_machine: Machine = null  # the machine whose recipe panel is open (blocks movement)
var panel_index := 0
var _card_turn := -1  # which resident of a habitat the next E shows
var log_open := false  # the colony log is open (the screen's own colonist only): blocks movement and mining
var owns_screen := false  # set by main: the colonist L and Esc act for at this screen (player 1, or a joined client's seat)
var board_open := false  # the colony log panel shows the bulletin board instead of the goals
var board_index := 0  # the task picked on the board
var mailbox_open := false  # the paper postcard reader is open (player 1 only)
var mailbox_index := 0  # index into world.letters.delivered
var screen: Screen = null  # the one open screen that has the keys, null when none; the panel, board and mailbox move here in #1066 to #1068
var trade_open: bool:  # the trade ship's offers are up
	get:
		return screen is TradeScreen
var fishing := Fishing.new()
var _water_tap := -1.0  # seconds use has been held since a press at the shore, -1 when not timing one
var buddy: BuddyBot  # null until this player crafts its kit
var travel := BeaconTravel.new()
var rover := RoverDrive.new()
var body_shape: CircleShape2D  # this colonist's collision circle, bigger while driving
var scanner := Scanner.new()
var sitting_on: Building = null  # the bench/bonfire/hot spring this player is sitting on
var sit_fast_forward := false  # true while sitting drives GameClock at SIT_TIME_SCALE
var _pre_sit_speed_index := 1  # GameClock.speed_index saved on sit so stand restores it
var remote := false  # host: played from another machine (see Coop.join_remote)
var _remote_frame := PlayerInput.new()  # host: the keys of that client
var _remote_age := 0.0  # seconds since that client was last heard
var _input_frame := PlayerInput.new()
var _injected_frame: PlayerInput
var _mine_click := false  # the left button went down on the world (not on the HUD) and is still held
var _click_walk := ClickWalk.new()
var colonist_name := ""  # custom display name from character select (#478)
var _mouse_age := MOUSE_IDLE  # seconds since the mouse last moved
var _steps: Footsteps
var _scan_ping: ScannerPing
var _undo: Dictionary = {}  # the last build or removal: {kind, epoch, entries}; one step deep, per player
var _stroke_open := false  # a drag-place stroke is going on (the place key or button is held)
var cable_from := NO_CELL  # the structure the cable being laid starts at, NO_CELL until one is picked
var _route: CableRoute  # the route to the cursor, planned again when _route_key changes
var _route_key := []
var _drag_cell := NO_CELL  # the cursor cell the stroke has handled up to
var removal_cell := NO_CELL  # the cell whose removal waits for an answer, NO_CELL when nothing is asked
var _removal_target := ""  # what stood there when asked, so an answer never removes something else


## A screen that has the colonist's keys while it is open. The player holds at most one, in `screen`.
class Screen extends RefCounted:
	var player: Player
	var walks := false  # the colonist may walk while it is open

	func _init(owner: Player) -> void:
		player = owner

	## What this frame's keys do.
	func process(_frame: PlayerInput) -> void:
		pass

	func close() -> void:
		player.screen = null


func _ready() -> void:
	if colonist_name == "":
		colonist_name = GameSession.name_for(player_index)
	if world:
		fishing.seed_rng(world.gen.seed_value + player_index)
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	var shape := CollisionShape2D.new()
	body_shape = CircleShape2D.new()
	shape.shape = body_shape
	add_child(shape)
	rover.apply_body(self)
	_steps = Footsteps.new()
	add_child(_steps)
	_scan_ping = ScannerPing.new()
	add_child(_scan_ping)
	scanner.pulsed.connect(_on_scanner_pulsed)
	scanner.deposit_pinged.connect(_on_scanner_deposit_pinged)


## The colonist as JSON-safe data (build state, panels and mining progress are not saved).
func to_save() -> Dictionary:
	return {"character": GameSession.character_for(player_index).id, "name": colonist_name, "x": global_position.x, "y": global_position.y,
		"facing": [facing.x, facing.y], "inventory": inventory.to_save(), "recent_buildings": recent_buildings.duplicate(),
		"gear": gear.duplicate(), "buddy": buddy.to_save() if buddy != null else {}, "scanner_upgraded": scanner.upgraded,
		"rover": rover.record.duplicate(true)}


## Puts the colonist back as `to_save` described it.
func from_save(d: Dictionary) -> void:
	var fallback_name := colonist_name if colonist_name != "" else GameSession.name_for(player_index)
	colonist_name = Characters.sanitize_name(str(d.get("name", "")), fallback_name)
	global_position = Vector2(float(d.get("x", global_position.x)), float(d.get("y", global_position.y)))
	var f: Array = d.get("facing", [facing.x, facing.y])
	facing = _snap_facing(Vector2(float(f[0]), float(f[1])))
	load_kit(d)
	_restore_buddy(d.get("buddy", {}))
	scanner.reset_active()
	fishing.stop()
	travel.stop()
	stand()
	velocity = Vector2.ZERO


## The gear, bag, hotbar and scanner of `to_save` data; a co-op client takes over the host's with it.
func load_kit(d: Dictionary) -> void:
	var worn: Dictionary = d.get("gear", {})  # older saves have none: base tier
	for slot: String in Gear.GEAR:
		wear(slot, clampi(int(worn.get(slot, 0)), 0, Gear.max_tier(slot)))  # before the inventory, so it has room
	inventory.from_save(d.get("inventory", []))
	recent_buildings.clear()
	var saved: Array = d.get("recent_buildings", [])  # older saves have none
	for id: String in saved:
		if Buildings.DEFS.has(id) and not recent_buildings.has(id) and recent_buildings.size() < HOTBAR_SIZE:
			recent_buildings.append(id)
	scanner.upgraded = bool(d.get("scanner_upgraded", false))
	rover.set_record(self, d.get("rover", {}))  # older saves have none: on foot


## Puts this player's buddy bot into the world (one per player).
func add_buddy() -> BuddyBot:
	if buddy == null:
		buddy = BuddyBot.new()
		buddy.setup(self, world)
		get_parent().add_child(buddy)
	return buddy


func _restore_buddy(d: Dictionary) -> void:
	if not d.is_empty():
		add_buddy().from_save(d)
	elif buddy != null:
		buddy.queue_free()
		buddy = null


## Supplies one frame for the next physics tick. Local input resumes after that tick.
func inject_input(frame: PlayerInput) -> void:
	_injected_frame = frame


## Which player's controls this one has at their own machine: 1 comes with the mouse, the hotbar keys and the panels.
## Someone who joined online has them too, whatever their slot.
func controls_index() -> int:
	if remote:
		return 1
	if world == null or world.requests == null:
		return player_index
	return 1 if world.requests.is_own(self) else 2


func _prefix() -> String:
	return "p%d_" % controls_index()


## Host: what the co-op client who plays this colonist holds now.
func hold_remotely(direction: Vector2, aim: Vector2, held: Array[String]) -> void:
	_remote_frame.direction = direction
	_remote_frame.aim = aim
	_remote_frame.held = held
	_remote_age = 0.0


## Host: what that client has pressed, for the next physics tick. It counts as held until the client says otherwise,
## because the message about held keys may come later.
func press_remotely(keys: Array[String], shift: bool) -> void:
	_remote_frame.pressed.append_array(keys)
	_remote_frame.held.append_array(keys)
	_remote_frame.shift = shift
	_remote_age = 0.0


func _next_frame(delta: float) -> PlayerInput:
	var frame := _injected_frame
	_injected_frame = null
	if frame != null:
		return frame
	return _next_remote_frame(delta) if remote else PlayerInput.capture(self, _prefix(), _mine_click or _mouse_age + delta < MOUSE_IDLE)


func _next_remote_frame(delta: float) -> PlayerInput:
	var frame := _remote_frame
	_remote_frame = PlayerInput.new()
	_remote_age += delta
	if _remote_age < REMOTE_TIMEOUT:
		_remote_frame.direction = frame.direction
		_remote_frame.aim = frame.aim
		_remote_frame.held = frame.held
	return frame


func _physics_process(delta: float) -> void:
	# A co-op client: only its own colonist takes keys, and only while it is connected.
	if world != null and world.mirror_mode and (world.requests == null or not world.requests.is_own(self)):
		return
	var injected := _injected_frame != null
	_input_frame = _next_frame(delta)
	# The pause menu, a text field or the world map of this machine: ignore keys. A player elsewhere keeps theirs.
	if not remote and (GameSession.menu_open or GameSession.typing or GameSession.map_open):
		if world != null and world.requests != null:
			_walk_ahead(false, delta)  # comes to a stop as it will on the host
		else:
			velocity = Vector2.ZERO
		return
	if removal_cell != NO_CELL:  # the question has the keys; the run goes on
		_process_removal(delta)
		return
	var click_target := _aim_click_mining()
	if injected and controls_index() == 1:
		if _input_frame.pressed.has("toggle_log"):
			_toggle_log()
			return
		for i in HOTBAR_SIZE:
			if _input_frame.pressed.has("hotbar_%d" % (i + 1)):
				use_hotbar(i)
				return
		if _input_frame.pressed.has("paste_layout"):
			start_paste()
			return
	if _input_frame.direction.length() > 0.1:
		_pointer_at = NO_POINTER
	if _input_frame.pressed.has("cancel"):
		if mailbox_open:
			close_mailbox()
			return
		if screen != null:
			screen.close()
			return
		if log_open:
			close_board()
			return
	if world != null and world.requests != null:
		_walk_to_click(click_target)
		scanner.tick(GameClock.scaled(delta), world)
		_walk_ahead(_process_in_place(delta), delta)
		return
	if GameClock.is_paused():  # nobody walks or mines, but planning works: recipes, the build dock, placing
		_process_in_place(delta)
		return
	travel.tick(self, delta)
	if travel.is_active():  # mid-trip: stand still and ignore every key
		velocity = Vector2.ZERO
		mine_progress = 0.0
		return
	if is_sleeping():
		if _input_frame.direction.length() > 0.1 or _input_frame.pressed.has("cancel"):
			world.sleep.wake()
		velocity = Vector2.ZERO
		mine_progress = 0.0
		return
	if sitting_on != null:
		if not is_instance_valid(sitting_on) or sitting_on.is_queued_for_deletion() \
				or sitting_on.world == null or world == null or world.building_at(sitting_on.cell) != sitting_on \
				or is_storm_warning():
			stand()
		else:
			var move_dir := _input_frame.direction
			if move_dir.length() > 0.1 or _input_frame.pressed.has("cancel"):
				stand()
			elif _input_frame.pressed.has("next"):  # E is bound to both next and use for player 1: 4x toggle wins
				toggle_sit_fast_forward()
			elif _input_frame.pressed.has("use"):
				stand()
		velocity = Vector2.ZERO
		mine_progress = 0.0
		return
	_walk_to_click(click_target)
	var panel_open := panel_machine != null  # a panel opened or closed this frame does not also trigger use
	var blocked := panel_open or log_open or mailbox_open or (screen != null and not screen.walks)
	if mailbox_open:  # checked before use can open it, so the opening press does not also claim
		_process_mailbox()
	elif board_open:  # checked before use can open it, so the opening press does not also claim
		_process_board()
	elif screen != null:  # likewise, so the press that opens a screen does not also act in it
		screen.process(_input_frame)
	var dir := Vector2.ZERO
	if build_state != BuildState.MENU and not blocked:  # in the menu the movement keys move the focus instead
		dir = _input_frame.direction
	if panel_open:
		_process_panel()
	if world:
		for slot in inventory.slots:
			if slot != null:
				world.note_item(slot.id)
		if buddy == null and inventory.remove(BuddyBot.KIT_ITEM, 1) > 0:
			message.emit("%s is online" % add_buddy().buddy_name)
	_face(dir, _input_frame.aim if build_state != BuildState.MENU and not blocked else Vector2.ZERO)
	_walk(dir, delta)
	target_cell = world.cell_of(global_position + facing * REACH) if world else Vector2i.ZERO
	if click_target != PlayerInput.NO_CELL:
		target_cell = click_target  # a diagonal neighbour is never the cell ahead
	_process_fishing(delta, dir.length() > 0.1 or blocked or build_state != BuildState.NONE)
	scanner.tick(GameClock.scaled(delta), world)
	if blocked:
		mine_progress = 0.0
	else:
		_process_build_input(delta)


## Holding the left button on a deposit next to the colonist turns to it and holds use. Returns its cell, or NO_CELL.
func _aim_click_mining() -> Vector2i:
	_mine_click = _mine_click and _input_frame.mouse_left and build_state == BuildState.NONE and not rover.is_driving()
	if not _mine_click or world == null:
		return PlayerInput.NO_CELL
	var here := world.cell_of(global_position)
	for cell in _click_walk.held_on(world, _clicked_cells(), _input_frame.pointer):
		var offset := cell - here
		# The host of a joined player only gets the keys and mines the cell its colonist faces, so skip any other.
		if world.requests != null and world.cell_of(global_position + _snap_facing(Vector2(offset)) * REACH) != cell:
			continue
		if maxi(absi(offset.x), absi(offset.y)) == 1 and not world.deposit_at(cell).is_empty():
			_input_frame.aim = Vector2(offset).normalized()
			_input_frame.held.append("use")
			return cell
	return PlayerInput.NO_CELL


## Holding the left button on a deposit out of reach walks there, as if the movement keys were held (#828).
func _walk_to_click(click_target: Vector2i) -> void:
	if not _mine_click or world == null:
		_click_walk.reset()
		return
	var held_on := _click_walk.held_on(world, _clicked_cells(), _input_frame.pointer)
	_input_frame.direction = _click_walk.steer(world, global_position, held_on, _input_frame.direction,
		click_target != PlayerInput.NO_CELL, _input_frame.pointer)


func _clicked_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var cam := get_viewport().get_camera_3d()
	for lift in CLICK_LIFTS:
		if lift == 0.0:
			cells.append(_input_frame.cursor_cell)
		elif cam != null:
			cells.append(CameraRig.mouse_cell(cam, world, _input_frame.pointer, global_position, lift))
	return cells


## What the keys do without moving the colonist: the open panel, else building. False while a panel has them.
func _process_in_place(delta: float) -> bool:
	if panel_machine != null:
		_process_panel()
	elif mailbox_open:
		_process_mailbox()
	elif board_open:
		_process_board()
	elif screen != null:
		screen.process(_input_frame)
		return screen != null and screen.walks
	elif not log_open:
		_process_build_input(delta)
		return true
	return false


func _face(dir: Vector2, aim: Vector2) -> void:
	if dir.length() > 0.1:
		facing = _snap_facing(dir)
	if aim.length() > 0.1:
		facing = _snap_facing(aim)  # aiming wins over walking, so you can strafe


## One step of walking towards `dir`. A co-op client takes the same step ahead of the host, so both must use this.
func _walk(dir: Vector2, delta: float) -> void:
	var speed := SLOW_SPEED if _input_frame.held.has("slow") else walk_speed()
	if rover.is_driving():
		speed *= RoverDrive.SPEED_MULT * perk("hotshot", 1.0)
	if world:
		speed *= world.roads.speed_mult(world.cell_of(global_position))
	velocity = velocity.move_toward(dir * speed, ACCEL * delta)
	var before := global_position
	move_and_slide()
	var moved := global_position.distance_to(before)
	if world and moved > 0.5 and not rover.is_driving():
		_steps.walk(moved, world.gen.region_at(world.cell_of(global_position)))


## Co-op client: tells the host what is held, as far as it moves the colonist or its pick, and walks without waiting for
## the answer. The host does the rest. `has_keys`: no panel or menu has them.
func _walk_ahead(has_keys: bool, delta: float) -> void:
	var is_moving := has_keys and build_state != BuildState.MENU  # there the movement keys move the focus
	var direction := _input_frame.direction if is_moving else Vector2.ZERO
	var aim := _input_frame.aim if is_moving else Vector2.ZERO
	var keys: Array[String] = []
	if has_keys:
		keys = HELD_KEYS if build_state == BuildState.NONE else (["slow"] as Array[String])
	world.requests.hold(direction, aim, PlayerInput.to_bits(keys.filter(_input_frame.held.has)))
	var prediction := world.requests.prediction()
	if not prediction.can_walk:
		velocity = Vector2.ZERO
	elif not GameClock.is_paused():
		_face(direction, aim)
		if direction != Vector2.ZERO or velocity != Vector2.ZERO:  # at rest a correction may cross a corner; don't push it back
			_walk(direction, delta)
	target_cell = world.cell_of(global_position + facing * REACH)
	prediction.note(self, direction != Vector2.ZERO or aim != Vector2.ZERO)


## True while the pickaxe is out: mining a deposit (not collecting water).
func is_swinging() -> bool:
	return build_state == BuildState.NONE and mine_progress > 0.0 and world != null \
		and not world.deposit_at(target_cell).is_empty()


## True while sitting on a valid bench, bonfire, or hot spring.
func is_sitting() -> bool:
	return sitting_on != null and is_instance_valid(sitting_on)


## True while this player is in bed and the night is passing.
func is_sleeping() -> bool:
	return world != null and world.sleep != null and world.sleep.sleeper == self


## True while a cancel ends something of this player's own. They read that press from `Input` in the physics step, so
## they act on it even when a panel has marked its event as handled.
func has_own_cancel() -> bool:
	return build_state != BuildState.NONE or panel_machine != null or screen != null or log_open or mailbox_open \
		or removal_cell != NO_CELL or select_from != NO_CELL \
		or ((is_sitting() or is_sleeping()) and not GameClock.is_paused())  # paused, they cannot get up


## True while a dust storm warning is active (or a storm is blowing).
static func is_storm_warning() -> bool:
	var w := Weather.warning(Weather.world_seed, GameClock.absolute_hours())
	return str(w.get("id", "")) == "dust_storm" or Weather.storm_now() > 0.0


## True during dusk/evening hours when sitting can fast-forward time at 4x.
static func is_dusk_hour(hour: float) -> bool:
	var h := fposmod(hour, 24.0)
	return h >= SIT_DUSK_HOUR_START and h < SIT_DUSK_HOUR_END


## Sits on `target` (a bench, bonfire, or hot spring) if allowed. Returns a short status message.
func try_sit(target: Building) -> String:
	if target == null or not is_instance_valid(target):
		return ""
	if is_sitting():
		stand()
		return ""
	if is_storm_warning():
		return "Storm warning: too windy to sit"
	sitting_on = target
	var seat := Decor.seat_world_transform(target.id, Vector3.ZERO, target.rot)
	if not seat.is_empty():
		var seat_facing: Vector2 = seat["facing_2d"]
		facing = _snap_facing(seat_facing)
	build_state = BuildState.NONE
	placing_id = ""
	mine_progress = 0.0
	velocity = Vector2.ZERO
	_pre_sit_speed_index = GameClock.speed_index
	if is_dusk_hour(GameClock.time_of_day() * 24.0):
		set_sit_fast_forward(true)
	_react_nearby_settlers(target)
	var toggle_key := _action_key_label("next")
	var suffix := " (4x time, %s toggles)" % toggle_key if sit_fast_forward else " (move to stand, %s for 4x)" % toggle_key
	return "Sitting by the %s%s" % [target.display_name().to_lower(), suffix]


## Keyboard label for `action` (e.g. "E" for `next`).
func _action_key_label(action: String) -> String:
	return InputSetup.key_name("p1_" + action)


## Enables or disables 4x time while sitting.
func set_sit_fast_forward(enabled: bool) -> void:
	if not is_sitting():
		return
	if enabled and not sit_fast_forward:
		_pre_sit_speed_index = GameClock.speed_index
		sit_fast_forward = true
		GameClock.set_speed_override(SIT_TIME_SCALE, player_index)
	elif not enabled and sit_fast_forward:
		sit_fast_forward = false
		if GameClock.clear_speed_override(player_index):
			GameClock.set_speed_index(_pre_sit_speed_index)


## Toggles 4x time fast-forward while sitting.
func toggle_sit_fast_forward() -> void:
	set_sit_fast_forward(not sit_fast_forward)
	if sit_fast_forward:
		message.emit("Passing time at 4x")
	else:
		message.emit("Back to normal time speed")


## Stands up from the current seat and restores the previous game speed. Safe to call when not sitting.
func stand() -> void:
	if sit_fast_forward:
		sit_fast_forward = false
		if GameClock.clear_speed_override(player_index):
			GameClock.set_speed_index(_pre_sit_speed_index)
	sitting_on = null
	velocity = Vector2.ZERO


func _react_nearby_settlers(target: Building) -> void:
	if world == null or world.colony == null:
		return
	var reach_sq := (SIT_SOCIAL_RADIUS_CELLS * float(World.TILE)) * (SIT_SOCIAL_RADIUS_CELLS * float(World.TILE))
	var barked := false
	for s: Settler in world.colony.settlers:
		if not is_instance_valid(s) or s.at_home:
			continue
		if s.global_position.distance_squared_to(target.global_position) > reach_sq:
			continue
		if s.apply_social_sit() and not barked:
			var ctx := Barks.context_for(s, world)
			var near: Array = ctx.get("near_buildings", [])
			if not near.has(target.id):
				near.append(target.id)
				ctx["near_buildings"] = near
			var row := Barks.pick_line(s.settler_name, GameClock.day_number(), world.gen.seed_value, ctx, 0)
			if not row.is_empty():
				settler_bark_requested.emit(s, str(row.text))
				barked = true


## Puts on `tier` of a gear slot; its numbers apply at once.
func wear(slot: String, tier: int) -> void:
	gear[slot] = tier
	if slot == "backpack":
		inventory.set_slot_count(Gear.BASE_SLOTS + int(Gear.value(slot, tier)))


func walk_speed() -> float:
	var on_foot := 1.0 if rover.is_driving() else perk("light_step", 1.0)  # the rover has its own perk
	return SPEED * Gear.value("boots", gear.boots) * on_foot


## What this player's colonist adds with `perk_id` (see Characters.PRESETS), `fallback` without it.
func perk(perk_id: String, fallback: float) -> float:
	return Characters.perk(GameSession.character_for(player_index).id, perk_id, fallback)


## Cells from the colonist within which the mouse can place.
func build_range() -> float:
	return perk("long_reach", BUILD_RANGE)


## Seconds of game time one hit on `deposit_type` takes with the tool worn.
func hit_time(deposit_type: String) -> float:
	var mineral := not Items.is_tree(deposit_type) and deposit_type != "plant"
	var sense := perk("ore_sense", 1.0) if mineral else 1.0
	return Items.DEPOSITS[deposit_type].hit_time / (Gear.value("tool", gear.tool) * sense)


## On a co-op client: asks the host to do `act` for this player, and returns true. The host then runs the same method.
func ask_host(act: Requests.Act, args: Array = []) -> bool:
	if world == null or world.requests == null:
		return false
	world.requests.ask(act, args, self)
	return true


## On the host, for a co-op client's player: has `view` opened on that client's screen, and returns true.
func show_on_client(view: Requests.View, cell := NO_CELL) -> bool:
	if not remote:
		return false
	screen_requested.emit(view, cell)
	return true


func sort_bag() -> void:
	if not ask_host(Requests.Act.SORT_BAG):
		inventory.sort()


## Moves the whole stack in bag slot `from` to slot `to`, trading places with another item there.
func drag_stack(from: int, to: int) -> void:
	var stack = inventory.slots[from]
	if stack != null and not ask_host(Requests.Act.DRAG_STACK, [from, stack.id, to]):
		inventory.move_stack(from, int(stack.count), inventory, to)


## A click on inventory slot `index`: uses a chart or flare up, else wears a piece of gear.
func use_slot(index: int) -> void:
	var stack = inventory.slots[index]
	if stack == null or not stack.id in Items.USABLE:
		equip(index)
		return
	if ask_host(Requests.Act.EQUIP, [index, stack.id]):
		return
	message.emit(_read_chart() if stack.id == Items.ORBITAL_CHART else _fire_flare())


## Marks the nearest site that is not on the map yet. The chart stays in the bag when there is none.
func _read_chart() -> String:
	var site := world.poi.nearest_unmapped(world.cell_of(global_position))
	if site == NO_CELL:
		return "Every site left is already on your map"
	inventory.remove(Items.ORBITAL_CHART, 1)
	world.poi.reveal(site)
	return "The chart shows a site, it is on your map now"


## Brings the colonist back beside the crash pod.
func _fire_flare() -> String:
	if rover.is_driving():
		return "Get out of the rover first"
	var pod := world.find_building("crash_pod")
	var landing := BeaconTravel.landing_beside(world, pod.cells()) if pod != null else NO_CELL
	if landing == NO_CELL:
		return "No room to arrive at the crash pod"
	if is_sitting():
		stand()
	if is_sleeping():
		world.sleep.wake()
	travel.stop()
	fishing.stop()
	inventory.remove(Items.RECALL_FLARE, 1)
	global_position = world.center_of(landing)
	travel.arrived.emit()
	return "Back at the crash pod"


## Wears the piece of gear in inventory slot `index`, handing the piece it replaces back to the inventory.
## Only an upgrade is put on. Returns false when the slot holds no gear or nothing changed (yet, on a client).
func equip(index: int) -> bool:
	var stack = inventory.slots[index]
	if stack == null or Gear.slot_of(stack.id) == "" or ask_host(Requests.Act.EQUIP, [index, stack.id]):
		return false
	var item: String = stack.id
	var slot := Gear.slot_of(item)
	var tier := Gear.tier_of(slot, item)
	var worn: int = gear[slot]
	if tier <= worn:
		message.emit("You already wear this or better")
		return false
	inventory.remove(item, 1)
	wear(slot, tier)
	var old: String = Gear.row(slot, worn).item
	if old != "" and inventory.add(old) != 0:  # a bigger backpack always has room, so this is a tool or boots
		wear(slot, worn)
		inventory.add(item)
		message.emit("Inventory full, no room for the %s" % Items.item_name(old))
		return false
	message.emit("Equipped %s: %s" % [Items.item_name(item), Gear.row(slot, tier).effect])
	if world != null:
		world.goal_event.emit(Gear.GOAL_EVENT + slot, 1)
	return true


## Opens the build panel (and stops mining).
func open_menu() -> void:
	build_state = BuildState.MENU
	mine_progress = 0.0


## Opens the recipe panel of a machine; movement and use drive the panel until it closes.
func open_panel(m: Machine) -> void:
	if show_on_client(Requests.View.RECIPES, m.cell):
		return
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
	var next := _input_frame.pressed.has("next")  # E is "next" and "use" for player 1: the move wins
	if next or _input_frame.pressed.has("down"):
		panel_index = (panel_index + 1) % n
	if _input_frame.pressed.has("prev") or _input_frame.pressed.has("up"):
		panel_index = (panel_index - 1 + n) % n
	if _input_frame.pressed.has("use") and not next:
		pick_recipe(panel_machine, list[panel_index])
		close_panel()
	elif _input_frame.pressed.has("load"):
		queue_recipe(panel_machine, list[panel_index], _input_frame.shift)
	elif _input_frame.pressed.has("fish"):
		toggle_crystal(panel_machine)
	elif _input_frame.pressed.has("demolish") and not panel_machine.queue.is_empty():
		clear_queue(panel_machine)
	elif _input_frame.pressed.has("build") or _input_frame.pressed.has("demolish") \
			or _input_frame.pressed.has("cancel"):
		close_panel()


func pick_recipe(m: Machine, recipe: String) -> void:
	if ask_host(Requests.Act.RECIPE, [m.cell, recipe]):
		return
	m.set_recipe(recipe, self)
	message.emit("%s: %s" % [m.display_name(), Recipes.recipe_name(recipe)])


## Adds one batch of `recipe` to the queue of `m`, or QUEUE_MANY.
func queue_recipe(m: Machine, recipe: String, many: bool) -> void:
	if ask_host(Requests.Act.QUEUE, [m.cell, recipe, many]):
		return
	var batches := QUEUE_MANY if many else 1
	if m.queue_recipe(recipe, batches):
		message.emit("Queued %d %s" % [batches, Recipes.recipe_name(recipe)])
	else:
		message.emit("Queue full (%d max)" % Machine.MAX_QUEUE)


func clear_queue(m: Machine) -> void:
	if ask_host(Requests.Act.CLEAR_QUEUE, [m.cell]):
		return
	m.cancel_queue(self)
	message.emit("Queue cleared")


## Slots the first held tuning crystal into `m`, or removes the slotted one (#243).
func toggle_crystal(m: Machine) -> void:
	if ask_host(Requests.Act.CRYSTAL, [m.cell]):
		return
	if m.crystal != "":
		var taken := m.remove_crystal(inventory)
		if taken != "":
			message.emit("Removed %s" % Items.item_name(taken))
		else:
			message.emit("Inventory full")
		return
	for c: String in Items.TUNING_CRYSTALS:
		if inventory.count(c) > 0 and m.slot_crystal(c, inventory):
			message.emit("Slotted %s (%s)" % [Items.item_name(c), Items.crystal_effect(c)])
			return
	message.emit("No tuning crystal in inventory")


## Shows the bulletin board in the log panel, on the first reward that can be claimed.
func open_board() -> void:
	if show_on_client(Requests.View.BOARD):
		return
	log_open = true
	board_open = true
	mine_progress = 0.0
	var waiting := world.daily.tasks.filter(DailyTasks.is_claimable)
	board_index = world.daily.tasks.find(waiting[0]) if not waiting.is_empty() else 0


func close_board() -> void:
	log_open = false
	board_open = false


## Up and down pick a task, use claims it; build or remove closes (Esc and L are handled with the log).
func _process_board() -> void:
	var n := world.daily.tasks.size()
	if n == 0:
		return
	if _input_frame.pressed.has("down"):
		board_index = (board_index + 1) % n
	if _input_frame.pressed.has("up"):
		board_index = (board_index - 1 + n) % n
	if _input_frame.pressed.has("use"):
		claim_task(board_index)
	elif _input_frame.pressed.has("build") or _input_frame.pressed.has("demolish"):
		close_board()


func claim_task(index: int) -> void:
	if world.requests != null:
		world.requests.ask(Requests.Act.CLAIM_TASK, [index])  # the rewards are the colony's, so whose panel it is does not matter
		return
	var thanks := world.daily.claim(index)
	if thanks != "":
		message.emit(thanks)


## Opens the paper postcard reader on the first unread letter (or the given index).
func open_mailbox(index := -1) -> void:
	if show_on_client(Requests.View.MAILBOX):
		return
	log_open = false
	board_open = false
	mailbox_open = true
	mine_progress = 0.0
	var delivered := world.letters.delivered
	if delivered.is_empty():
		mailbox_index = 0
		return
	if index >= 0 and index < delivered.size():
		mailbox_index = index
	else:
		var unread := world.letters.unread_ids()
		mailbox_index = delivered.find(unread[0]) if not unread.is_empty() else delivered.size() - 1
	_read_letter(delivered[mailbox_index])


func _read_letter(id: String) -> void:
	if not world.letters.read.has(id) and not ask_host(Requests.Act.READ_LETTER, [id]):
		world.letters.mark_read(id)


func close_mailbox() -> void:
	mailbox_open = false


func step_mailbox(dir: int) -> void:
	var n := world.letters.delivered.size()
	if n == 0:
		return
	mailbox_index = posmod(mailbox_index + dir, n)
	_read_letter(world.letters.delivered[mailbox_index])


func _process_mailbox() -> void:
	var n := world.letters.delivered.size()
	if _input_frame.pressed.has("right") or _input_frame.pressed.has("down"):
		step_mailbox(1)
	elif _input_frame.pressed.has("left") or _input_frame.pressed.has("up"):
		step_mailbox(-1)
	elif _input_frame.pressed.has("use") and n > 0:
		claim_letter_gift(world.letters.delivered[clampi(mailbox_index, 0, n - 1)])
	elif _input_frame.pressed.has("build") or _input_frame.pressed.has("demolish"):
		close_mailbox()


func claim_letter_gift(id: String) -> void:
	if world.requests != null:
		world.requests.ask(Requests.Act.CLAIM_GIFT, [id])  # the colony's too
		return
	var gift := world.letters.claim_gift(id)
	if not gift.is_empty():
		message.emit("Parcel claimed: %s" % Letters.gift_text(gift))


## Closes the panel or ends placement; back to walking and mining.
func close_build() -> void:
	build_state = BuildState.NONE
	placing_id = ""
	placing_from_menu = false
	select_from = NO_CELL
	_update_zone_hint()


## Cancel first drops the picked start of a cable, then goes back to the build bar the building came from, or leaves
## build mode.
func _cancel_placing() -> void:
	if cable_from != NO_CELL:
		cable_from = NO_CELL
	elif build_state == BuildState.PLACING and placing_from_menu:
		placing_id = ""
		_update_zone_hint()
		open_menu()
	else:
		close_build()


## Starts placing `id`. `from_menu`: picked in the build bar, so cancel goes back there.
func start_placing(id: String, from_menu := false) -> void:
	if rover.is_driving():
		return
	placing_id = id
	placing_from_menu = from_menu
	placing_rot = 0
	cable_from = NO_CELL
	build_state = BuildState.PLACING
	mine_progress = 0.0
	_update_zone_hint()


## Starts painting with swatch `hex` (or "" to reset buildings back to their default accent).
func start_painting(hex: String) -> void:
	paint_color = ModelLoader.normalize_paint_hex(hex)
	placing_id = ""
	build_state = BuildState.PAINTING
	mine_progress = 0.0
	_update_zone_hint()


## Moves `id` to the front of the recent buildings, dropping the oldest past HOTBAR_SIZE.
func remember_building(id: String) -> void:
	recent_buildings.erase(id)
	recent_buildings.push_front(id)
	if recent_buildings.size() > HOTBAR_SIZE:
		recent_buildings.pop_back()


## Starts placing the building in hotbar slot `slot` (0-based). One the player can't pay for still
## starts placing, as in the build dock, and says what is missing. A client starts when the host answers.
func use_hotbar(slot: int) -> void:
	if GameSession.menu_open or log_open or panel_machine != null or slot >= recent_buildings.size():
		return
	if ask_host(Requests.Act.HOTBAR, [slot]):
		return
	var id := recent_buildings[slot]
	start_placing(id)
	var missing := Buildings.missing_text(id, inventory, count_sources())
	if missing != "":
		message.emit(missing)


## The building the copy key picks, null when there is none: the one under the mouse if it moved since this player
## last walked, else, while placing or pasting, the one under the placement cursor.
func pipette_target() -> Building:
	if world == null or build_state == BuildState.MENU or build_state == BuildState.PAINTING:
		return null
	var cam := get_viewport().get_camera_3d()
	var cell := NO_CELL
	if _pointer_at != NO_POINTER and cam != null:
		cell = CameraRig.mouse_cell(cam, world, _pointer_at, global_position)
	if cell == NO_CELL and build_state != BuildState.NONE:
		# while placing, what is aimed at (mouse or faced cell), not the middle of a footprint shifted ahead of it
		cell = pick_cursor(_input_frame.cursor_cell) if build_state == BuildState.PLACING else cursor_cell
	return world.building_at(cell) if cell != NO_CELL else null


## Starts placing another `b`, turned the same way. A drill or home tier gives the building it grows from.
func pipette(b: Building) -> void:
	var id := Blueprint.base_id(b.id)
	if not Buildings.menu_ids().has(id):
		message.emit("The %s can't be built" % Buildings.def(b.id).name.to_lower())
		return
	start_placing(id)
	placing_rot = b.rot if Buildings.is_rotatable(id) else 0
	if id != b.id:
		message.emit("Placing a %s: %s is an upgrade" % [Buildings.def(id).name, Buildings.def(b.id).name])


## Shift-drag copying and the middle-click pipette. True when the frame belonged to one of them.
func _process_layout_mouse(frame: PlayerInput) -> bool:
	if select_from != NO_CELL:
		if (frame.mouse_moved or frame.mouse_left_released) and frame.cursor_cell != NO_CELL:
			select_to = frame.cursor_cell
		var let_go := not (frame.mouse_left or frame.mouse_left_pressed or frame.mouse_moved)
		if frame.mouse_right_pressed or frame.pressed.has("cancel"):
			select_from = NO_CELL
		elif frame.mouse_left_released or let_go:  # let go: the release itself may have gone to a panel
			_copy_selection()
		return true
	if world == null or build_state == BuildState.PAINTING or (build_state == BuildState.MENU and not frame.mouse_middle_pressed):
		return false
	if frame.mouse_left_pressed and frame.shift and frame.cursor_cell != NO_CELL:
		_stroke_open = false
		select_from = frame.cursor_cell
		select_to = frame.cursor_cell
		return true
	if frame.mouse_middle_pressed:
		var b := world.building_at(frame.cursor_cell)
		if b != null:
			pipette(b)
		return true
	return false


## Keeps the selected buildings as the copy to paste. It is saved with the settings, so it survives a restart.
func _copy_selection() -> void:
	var found := Blueprint.copy(world, Blueprint.rect_between(select_from, select_to))
	select_from = NO_CELL
	var pieces: Array[Dictionary] = found.pieces
	var skipped: Array[String] = found.skipped
	var lines: Array[String] = []
	if not pieces.is_empty():
		GameSettings.copied_layout = pieces
		GameSettings.save()
		lines.append(InputSetup.with_keys("Copied %d buildings, {paste_layout} pastes them" % pieces.size()))
	if found.left_out > 0:
		lines.append("%d more did not fit in one copy" % found.left_out)
	if not skipped.is_empty():
		lines.append("Skipped %s: one of a kind or tied to its spot" % ", ".join(skipped))
	message.emit("No buildings there to copy" if lines.is_empty() else "\n".join(lines))


## Ghosts of the copied layout follow the cursor until it is placed or cancelled.
func start_paste() -> void:
	if GameSession.menu_open or log_open or panel_machine != null or rover.is_driving():
		return
	var pieces := Blueprint.sanitize(GameSettings.copied_layout)
	if pieces.is_empty():
		message.emit("Nothing copied yet: Shift-drag over buildings to copy them")
		return
	close_build()
	paste_pieces = pieces
	cable_from = NO_CELL
	build_state = BuildState.PASTING
	mine_progress = 0.0


## Top-left cell of the pasted layout, so the cursor sits in the middle of it.
func paste_origin() -> Vector2i:
	return cursor_cell - (Blueprint.bounds(paste_pieces) - Vector2i.ONE) / 2


## How far past the faced cell the middle of a `size` footprint goes, so that it starts there instead of covering
## the player.
func _lead(size: Vector2i) -> Vector2i:
	var span := size - Vector2i.ONE
	var near := span / 2  # cells from the middle back to the top-left edge
	var far := span - near  # and on to the bottom-right edge
	var ahead := Vector2i(facing.round())
	var lead := Vector2i(near.x if ahead.x > 0 else -far.x if ahead.x < 0 else 0,
		near.y if ahead.y > 0 else -far.y if ahead.y < 0 else 0)
	return lead.clampi(-PASTE_LEAD_MAX, PASTE_LEAD_MAX)


func _process_pasting(delta: float) -> void:
	_mouse_age += delta
	cursor_cell = pick_cursor(_input_frame.cursor_cell)
	if cursor_cell != _input_frame.cursor_cell:  # keyboard or pad: the cursor is the faced cell, not the mouse's
		cursor_cell += _lead(Blueprint.bounds(paste_pieces))
	if _input_frame.pressed.has("rotate"):
		paste_pieces = Blueprint.rotated(paste_pieces)
	if _input_frame.pressed.has("use") or _input_frame.mouse_left_pressed:
		paste_here()


## Places every piece of the pasted layout that fits and can be paid for, as one undo step, and says what the
## layout costs, what is missing and what is in the way.
func paste_here() -> void:
	if world == null or paste_pieces.is_empty() or ask_host(Requests.Act.PASTE, [paste_pieces, cursor_cell]):
		return
	var cost := Blueprint.layout_cost(paste_pieces)
	var missing := Blueprint.missing(cost, count_sources())  # before anything is paid
	var entries: Array[Dictionary] = []
	var blocked := 0
	var reason := ""
	for piece in Blueprint.plan(world, paste_pieces, paste_origin(), count_sources()):
		var error: String = piece.error
		if error == "":
			error = _build_piece(piece)
		if error == "":
			entries.append({"id": piece.id, "anchor": piece.cell, "rot": piece.rot})
		elif error != Blueprint.SHORT:
			blocked += 1
			reason = error
	if not entries.is_empty():
		_set_undo("place", entries)
		world.power.update(world.buildings.values(), 0.0)  # so the new buildings count in the load
	var lines: Array[String] = ["Pasted %d of %d. Total cost: %s" % [entries.size(), paste_pieces.size(), Buildings.list_text(cost)]]
	if not missing.is_empty():
		lines.append("Missing: %s" % Buildings.list_text(missing))
	if blocked > 0:
		lines.append("%d blocked: %s" % [blocked, reason])
	message.emit("\n".join(lines))


## Pays for and places one planned piece; "" when done, else why not.
func _build_piece(piece: Dictionary) -> String:
	var error := world.placement_error(piece.id, piece.cell, piece.rot)
	if error != "":
		return error
	var storages := Logistics.build_storages(world, Buildings.footprint(piece.id, piece.cell, piece.rot))
	var sources := _pay_sources(storages)
	var cost := Blueprint.piece_cost(piece.id)
	if _short_text(cost, sources) != "":
		return Blueprint.SHORT
	var shares := _take_cost(cost, sources)
	var b := world.place_building(piece.id, piece.cell, piece.rot)
	_note_drawn(b, shares, storages)
	remember_building(Blueprint.base_id(piece.id))  # the hotbar places what the menu places, never a tier
	GameSettings.buildings_placed += 1
	PlacePulse.spawn(world, b)
	return ""


## Host: the paste a co-op client asked for, its pieces already checked.
func paste_for_client(pieces: Array[Dictionary], cell: Vector2i) -> void:
	paste_pieces = pieces
	cursor_cell = cell
	paste_here()
	paste_pieces = []


## Takes `cost` from `sources`, first making by hand what is made that way and runs short (spares go to the bag).
## Returns the shares taken, see Inventory.take_across.
func _take_cost(cost: Dictionary, sources: Array[Inventory]) -> Array[Dictionary]:
	var owed := cost.duplicate()
	var spares := {}
	for item: String in cost:
		if Recipes.RECIPES.get(item, {}).get("machine", "") != Recipes.HAND:
			continue
		var short := maxi(0, int(cost[item]) - Inventory.total_in(sources, item))
		spares[item] = _make_by_hand(item, short, sources) - short
		owed[item] = int(cost[item]) - short
	var shares := Inventory.take_across(sources, owed)
	for item: String in spares:
		for i in inventory.add(item, spares[item]):
			_spawn_pickup(item, global_position)
	return shares


## `shares` of a payment as {cell, item, count}: the storage that paid, NO_CELL for the player.
func _shares_by_cell(shares: Array[Dictionary], storages: Array[Building]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for share in shares:
		var cell: Vector2i = storages[share.source - 1].cell if share.source > 0 else NO_CELL  # source 0 is the player
		out.append({"cell": cell, "item": share.item, "count": share.count})
	return out


## Remembers on `b` what storage paid, so removing it returns it there.
func _note_drawn(b: Building, shares: Array[Dictionary], storages: Array[Building]) -> void:
	for share in shares:
		if share.source > 0:  # source 0 is the player
			b.drawn.append({"cell": storages[share.source - 1].cell, "item": share.item, "count": share.count})


## Fades the zone overlay in while placing a building that cares about zones, and out again after.
func _update_zone_hint() -> void:
	if world == null or world.terrain_view == null:
		return
	var zoned: bool = placing_id != "" and (Buildings.place_rule(placing_id) == "zone_vein" \
		or not Buildings.def(placing_id).get("zone_bonus", {}).is_empty())
	world.terrain_view.zone_overlay_hint = zoned


## One frame of build input: B and cancel, the panel, placing and removing, or normal use and mining.
func _process_build_input(delta: float) -> void:
	if rover.is_driving():  # no building, mining or using from the driver's seat
		rover.handle_input(self, _input_frame)
		return
	if _process_layout_mouse(_input_frame):
		return
	var was := build_state
	if _input_frame.pressed.has("build"):
		if was == BuildState.NONE:
			open_menu()
		else:
			close_build()
		return
	if build_state != BuildState.NONE and (_input_frame.pressed.has("cancel") or _input_frame.mouse_right_pressed):
		_cancel_placing()
		return
	if build_state != BuildState.MENU and _input_frame.pressed.has("undo"):
		undo_last()
		return
	if _input_frame.pressed.has("copy") and not _input_frame.pressed.has("item_prev"):  # a pad's bumper is both
		var target := pipette_target()
		if target != null:
			pipette(target)
			return
	match build_state:
		BuildState.MENU:
			if menu != null:
				var id := menu.handle_input(_input_frame)
				if id != "":
					start_placing(id, true)
		BuildState.PLACING:
			_process_placing(delta)
		BuildState.PAINTING:
			_process_painting(delta)
		BuildState.PASTING:
			_process_pasting(delta)
		_:
			if not GameClock.is_paused():  # walking up to use, mine or remove is part of the frozen world
				_process_normal(delta)


## Walking off, opening a panel or losing the rod pulls the line in; otherwise the bite timers run.
func _process_fishing(delta: float, interrupted: bool) -> void:
	if fishing.state == Fishing.State.IDLE:
		return
	if interrupted or inventory.count(Fishing.ROD) == 0:
		fishing.stop()
	elif GameClock.speed() > 0.0:  # pause freezes the line; game speed does not shorten the catch window
		var had_bite := fishing.has_bite()
		fishing.tick(delta)
		if fishing.has_bite() and not had_bite:
			message.emit("A bite! Reel in now")
		elif had_bite and not fishing.has_bite():
			message.emit("The fish got away")


## Use while the line is out: land the fish in the window, or cast again if pressed too early.
func _reel_in() -> void:
	var item := fishing.reel(world.gen.region_at(fishing.cell), Fishing.windows_now())
	if item == "":
		message.emit("Too soon, casting again")
	elif inventory.can_add(item):
		var first := not world.caught_fish.has(item)
		inventory.add(item)
		world.note_item(item)
		world.discover_fish(item)
		fish_caught.emit(item, fishing.catch_cm, first)
	else:
		message.emit("Inventory full, the fish got away")


## A quick tap of use at the shore with a rod casts a short line. True on the frame it casts.
func _tap_cast(delta: float) -> bool:
	if _input_frame.pressed.has("use") and inventory.count(Fishing.ROD) > 0 and world != null \
			and world.is_water_edge(target_cell) and world.building_at(target_cell) == null:
		_water_tap = 0.0
	if _water_tap < 0.0:
		return false
	if _input_frame.held.has("use"):
		_water_tap += delta
		return false
	var tapped := _water_tap <= TAP_CAST_SECONDS
	_water_tap = -1.0
	if not tapped or not world.is_water_edge(target_cell):
		return false
	_start_cast()
	_release_cast()
	return true


## The fish key was pressed: start charging a cast if there is a rod and water to throw it into.
func _start_cast() -> void:
	if inventory.count(Fishing.ROD) == 0:
		message.emit("You need a fishing rod")
	elif not world.is_water_edge(target_cell):
		message.emit("Face water at the shore to cast")
	else:
		fishing.start_charge()


## The fish key was let go: throw the float as far out as the bar was full.
func _release_cast() -> void:
	var step := Vector2i(facing.round())  # facing is 8-way, so a diagonal (0.71, 0.71) steps (1, 1)
	var reach := Fishing.cast_reach(target_cell, step, fishing.charge,
		func(c: Vector2i) -> bool: return world.gen.in_bounds(c) and world.is_water(c))
	fishing.cast(target_cell + step * (reach - 1), reach)
	message.emit("Line cast")


## Quick-stacks matching items from the bag into crates and silos within 3 cells.
func quick_stack() -> int:
	if world == null or ask_host(Requests.Act.QUICK_STACK):
		return 0
	var moved: int = CRATE.quick_stack_nearby(self)
	if moved > 0:
		message.emit("Quick-stacked %d items" % moved)
	else:
		var here: Array[Vector2i] = [world.cell_of(global_position)]
		var has_nearby := false
		for b: Building in Logistics.build_storages(world, here):
			if Logistics.cell_gap(here, b.cells()) <= CRATE.QUICK_STACK_RANGE:
				has_nearby = true
				break
		message.emit("Nothing matched nearby storage" if has_nearby else "No crate or silo within %d cells" % CRATE.QUICK_STACK_RANGE)
	return moved


func _process_normal(delta: float) -> void:
	if panel_machine != null:
		return
	if world != null and world.requests != null:
		_press_on_host()
		return
	if _input_frame.pressed.has("scan"):
		trigger_scan()
	if _input_frame.pressed.has("quick_stack"):
		quick_stack()
	if fishing.is_charging():
		mine_progress = 0.0
		if not _input_frame.held.has("fish"):
			_release_cast()
		return
	if fishing.is_active():
		mine_progress = 0.0
		if _input_frame.pressed.has("use") or _input_frame.pressed.has("fish"):
			_reel_in()
		return
	if world and _input_frame.pressed.has("fish"):
		_start_cast()
		return
	if _tap_cast(delta):
		return
	if _input_frame.pressed.has("demolish"):
		request_removal(target_cell)
		if removal_cell != NO_CELL:
			return
	if world and world.building_at(target_cell) != null:
		mine_progress = 0.0
		use_building(world.building_at(target_cell), _input_frame.pressed, _input_frame.shift)
	elif world and world.colony.settler_at(target_cell) != null and world.deposit_at(target_cell).is_empty():
		mine_progress = 0.0
		if _input_frame.pressed.has("use"):
			var who := world.colony.settler_at(target_cell)
			message.emit(who.status_text())
			settler_card_requested.emit(who)
	elif world and world.fauna.animal_at(target_cell) != null:
		mine_progress = 0.0
		if _input_frame.pressed.has("use"):
			var greeting := world.fauna.interact(world.fauna.animal_at(target_cell), self)
			if greeting != "":
				message.emit(greeting)
	elif _faces_buddy():
		mine_progress = 0.0
		_process_buddy_input()
	else:
		_process_use(delta, _input_frame)


## Co-op client: sends what was pressed while walking. A building is named, so that it is the one this side shows in
## front; for the rest the host looks at what its own copy of the colonist faces.
func _press_on_host() -> void:
	if _input_frame.pressed.has("quick_stack"):
		quick_stack()
	if _input_frame.pressed.has("demolish"):
		request_removal(target_cell)
		if removal_cell != NO_CELL:
			return
	var keys := PRESS_KEYS.filter(_input_frame.pressed.has)
	if keys.is_empty():
		return
	var bits := PlayerInput.to_bits(keys)
	var b := world.building_at(target_cell)
	if b != null and BUILDING_KEYS.any(keys.has):
		ask_host(Requests.Act.PRESS, [b.cell, bits, _input_frame.shift])
	else:
		ask_host(Requests.Act.KEYS, [bits, _input_frame.shift])


## Presses the first of BUILDING_KEYS in `keys` on `b`: says what it did, or opens the recipes or a resident's card
## when it did nothing by itself.
func use_building(b: Building, keys: Array[String], shift: bool) -> void:
	for key in BUILDING_KEYS:
		if not keys.has(key):
			continue
		var text := press_on(b, key, shift)
		if text != "":
			message.emit(text)
		elif key == "use" and b is Machine:
			open_panel(b)
			message.emit(InputSetup.with_keys("Pick a recipe, {cancel} closes"))
		elif key == "next" and b is Habitat and not (b as Habitat).residents.is_empty():
			_card_turn = (_card_turn + 1) % (b as Habitat).residents.size()
			settler_card_requested.emit((b as Habitat).residents[_card_turn])
		return


## What the `key` action ("use", "next", "prev", "load" or "name") does to `b`, as a short message ("" when it does nothing
## by itself, and on a co-op client, whose host sends the message).
func press_on(b: Building, key: String, shift := false) -> String:
	if ask_host(Requests.Act.PRESS, [b.cell, PlayerInput.to_bits([key]), shift]):
		return ""
	match key:
		"use":
			if b.can_name() and (shift or b is SignPost):
				open_name_editor(b)
				return ""
			return b.interact(self)
		"next":
			return b.request_interact(self) if shift else b.alt_interact(self)
		"prev":
			if shift and b is Machine:
				return (b as Machine).toggle_overdrive()
			return str(b.call("cycle_label")) if shift and b.has_method("cycle_label") else b.prev_interact(self)
		"load":
			return b.load_interact(self)
		"name":
			if b.can_name():
				open_name_editor(b)
	return ""


func open_name_editor(b: Building) -> void:
	if not show_on_client(Requests.View.NAME, b.cell):
		name_requested.emit(b)


## What the naming field was closed with.
func name_building(b: Building, text: String) -> void:
	if not ask_host(Requests.Act.NAME_BUILDING, [b.cell, text]):
		b.set_given_name(text)


## True when the buddy is in front and nothing to mine, pick or cast into is in the target cell.
func _faces_buddy() -> bool:
	return buddy != null and world != null and world.deposit_at(target_cell).is_empty() \
		and not world.is_water(target_cell) and not world.forage.can_pick(target_cell) and buddy.is_faced_by(self)


func _process_buddy_input() -> void:
	# next before use: E is bound to both for player 1
	if _input_frame.pressed.has("next"):
		message.emit(buddy.toggle_mode())
	elif _input_frame.pressed.has("prev"):
		message.emit(buddy.empty_into_crate())
	elif _input_frame.pressed.has("use"):
		message.emit(buddy.use_bag(self))
		buddy_bag_requested.emit(buddy)
	elif _input_frame.pressed.has("load"):
		message.emit(buddy.load_bag(self))


func _process_painting(delta: float) -> void:
	_mouse_age += delta
	cursor_cell = pick_cursor(_input_frame.cursor_cell)
	if _input_frame.pressed.has("use") or _input_frame.mouse_left_pressed:
		paint_at(cursor_cell, _input_frame.shift)


## Paints the building at `cell` (or every building of its type when `all_of_type` is true).
## No cost, no gameplay effect, and supports one-step undo (#244). Returns buildings changed.
func paint_at(cell: Vector2i, all_of_type := false) -> int:
	if world == null:
		return 0
	var target := world.building_at(cell)
	if target == null or ask_host(Requests.Act.PAINT, [cell, paint_color, all_of_type]):
		return 0
	if not target.can_paint():
		message.emit("%s can't be painted" % Buildings.def(target.id).name)
		return 0
	var next_hex := ModelLoader.normalize_paint_hex(paint_color)
	var targets: Array[Building] = []
	if all_of_type:
		for b: Building in world.buildings.values():
			if b.id == target.id and not targets.has(b):
				targets.append(b)
	else:
		targets.append(target)
	var entries: Array[Dictionary] = []
	for b: Building in targets:
		if b.paint_color == next_hex:
			continue
		entries.append({"cell": b.cell, "id": b.id, "old": b.paint_color, "new": next_hex})
		b.set_paint(next_hex)
	if entries.is_empty():
		return 0
	_set_undo("paint", entries)
	var label: String = Buildings.def(target.id).name
	var count_text := " x%d" % entries.size() if entries.size() > 1 else ""
	if next_hex == "":
		message.emit("Reset paint on %s%s" % [label, count_text])
	else:
		message.emit("Painted %s %s%s" % [label, ModelLoader.paint_name(next_hex), count_text])
	return entries.size()


func _process_placing(delta: float) -> void:
	_mouse_age += delta
	if menu != null and menu.visible:  # the bar still shows its number keys
		var picked := menu.pick_digit()
		if picked != "" and picked != placing_id:
			start_placing(picked, placing_from_menu)
	var aimed := pick_cursor(_input_frame.cursor_cell)
	var step := int(_input_frame.pressed.has("item_next")) - int(_input_frame.pressed.has("item_prev"))
	if step != 0:
		cycle_placing(step)
	if _input_frame.pressed.has("rotate"):
		rotate_placing()
	cursor_cell = aimed
	# keyboard or pad: build ahead of the faced cell; an upgrade goes on the faced building itself
	if aimed != _input_frame.cursor_cell and Buildings.upgrade_from(placing_id) == "":
		cursor_cell += _lead(Buildings.size_of(placing_id, placing_rot))
	if _input_frame.pressed.has("demolish"):
		request_removal(aimed)
		if removal_cell != NO_CELL:
			return
	var held := _input_frame.held.has("use") or _input_frame.mouse_left
	if _input_frame.pressed.has("use") or _input_frame.mouse_left_pressed:
		place_here()
	elif held and _stroke_open and cursor_cell != _drag_cell:
		_stroke_step(cursor_cell)  # holding the button and moving lays a row
	elif not held:
		_end_stroke()


## The mouse cell if it is on the map and within build range of the colonist, else the cell it faces.
func pick_cursor(mouse: Vector2i) -> Vector2i:
	if mouse != NO_CELL and world != null and Vector2(mouse - world.cell_of(global_position)).length() <= build_range():
		return mouse
	return target_cell


## Switches the placement to the unlocked build dock card `step` places on, wrapping at both ends.
func cycle_placing(step: int) -> void:
	if menu == null:
		return
	var unlocked := menu.card_ids().filter(func(id: String) -> bool: return not menu.is_locked(id))
	var at := unlocked.find(placing_id)
	if at >= 0:
		start_placing(unlocked[posmod(at + step, unlocked.size())], placing_from_menu)


## A quarter turn of the building being placed. An upgrade card has no preview facing: the standing building keeps its own.
func rotate_placing() -> void:
	if placing_id != "" and Buildings.is_rotatable(placing_id) and Buildings.upgrade_from(placing_id) == "":
		placing_rot = (placing_rot + 1) % 4


## Top-left cell of the building being placed, so the cursor sits in the middle of its footprint.
func ghost_anchor() -> Vector2i:
	if placing_id != "" and world != null and Buildings.place_rule(placing_id) == "vent":
		var vent: Variant = world.vents.anchor_at(cursor_cell)
		if vent != null:
			return vent  # a tap snaps onto the vent under the cursor
	return cursor_cell - (Buildings.size_of(placing_id, placing_rot) - Vector2i.ONE) / 2


## Why the building can't go at the cursor ("" when it can): the placement rule, then the cost.
func ghost_error() -> String:
	if world == null or placing_id == "":
		return "Nothing chosen"
	if Buildings.upgrade_from(placing_id) != "":
		return _upgrade_card_error()
	var err := cable_route().error if placing_id == Buildings.CABLE \
		else world.placement_error(placing_id, ghost_anchor(), placing_rot)
	return err if err != "" else _cost_error()


## The cells the thing being placed covers: a footprint, or the route of a cable (the cursor until it has one).
func ghost_cells() -> Array[Vector2i]:
	if placing_id == Buildings.CABLE:
		var cells := cable_route().cells
		if cells.is_empty():
			cells = [cursor_cell]
		return cells
	return Buildings.footprint(placing_id, ghost_anchor(), placing_rot)


## What placing at the cursor costs: a cable is paid per cell of its route.
func placing_cost() -> Dictionary:
	if placing_id == Buildings.CABLE:
		return Buildings.price({Buildings.CABLE: ghost_cells().size()})
	return Buildings.cost_of(placing_id)


## Why the chosen upgrade card does nothing at the cursor ("" when it can): it needs the building it grows from, then the cost.
func _upgrade_card_error() -> String:
	var base := Buildings.upgrade_from(placing_id)
	var b := world.building_at(ghost_anchor())
	if b == null or b.id != base:
		return "Point at a %s to upgrade it" % Buildings.def(base).name.to_lower()
	return _cost_error()


## The storages that may help pay for the chosen building at `anchor`, in paying order.
func _storages_for(anchor: Vector2i) -> Array[Building]:
	var footprint := Buildings.footprint(placing_id, anchor, placing_rot)
	return Logistics.build_storages(world, footprint)


## Where a cost is drawn from, in order: the player, then `storages`.
func _pay_sources(storages: Array[Building]) -> Array[Inventory]:
	var sources: Array[Inventory] = [inventory]
	for b in storages:
		sources.append(b.storage)
	return sources


## This player's inventory, then every crate and silo on the map, nearest to `footprint` first.
func stock_sources(footprint: Array[Vector2i]) -> Array[Inventory]:
	return _pay_sources(Logistics.build_storages(world, footprint))


## The same inventories as `stock_sources`, unsorted: enough for totals, and cheap enough to ask while drawing.
func count_sources() -> Array[Inventory]:
	return _pay_sources(world.storages())


## "Need 2 more Iron plate" for the first cost item the player and storage are short of,
## "" when the chosen building can be paid for.
func _cost_error() -> String:
	return _short_text(placing_cost(), count_sources())


func _short_text(cost: Dictionary, sources: Array[Inventory]) -> String:
	for item: String in cost:
		var short: int = cost[item] - Recipes.in_stock(item, sources)
		if short <= 0:
			continue
		return "Need %d more %s" % [short, Items.item_name(item)]
	return ""


## Pays `cost` for work on the standing building `b`, from this player first, then crates and silos.
## Storage shares are remembered on `b`, so removing it returns them there. "" when paid, else what is missing.
func pay_for(b: Building, cost: Dictionary) -> String:
	cost = Buildings.price(cost)
	var storages := Logistics.build_storages(world, b.cells())
	var sources := _pay_sources(storages)
	var short := _short_text(cost, sources)
	if short != "":
		return short
	_note_drawn(b, Inventory.take_across(sources, cost), storages)
	return ""


func ghost_valid() -> bool:
	return ghost_error() == ""


## Can this one cell of the ghost's footprint hold the building (water, other buildings, deposits in the way)?
## The ghost paints the blocked cells red, so the reason can be seen as well as read.
func ghost_cell_ok(c: Vector2i) -> bool:
	if world == null or placing_id == "":
		return false
	if placing_id == Roads.ID:
		return world.roads.placement_error(c) == ""
	if not world.gen.in_bounds(c) or world.gen.is_water(c) or world.building_at(c) != null:
		return false
	var rule := Buildings.place_rule(placing_id)
	if world.forestry.saplings.has(c):
		return false
	if rule == "vent" or world.vents.covers(c):
		return rule == "vent" and world.vents.covers(c)
	if world.gen.deposits.has(c):
		var tree := Items.is_tree(world.gen.deposits[c].type)
		return rule == "deposit" and not tree or rule == "zone_vein" and not tree
	return rule != "deposit"


func _toggle_log() -> void:
	log_open = not log_open
	board_open = false
	mailbox_open = false
	if screen != null:
		screen.close()
	mine_progress = 0.0


## 1..5 picks from the hotbar; V pastes, Shift-drag copies, middle click is the pipette; L toggles the colony log and Esc closes it (the screen's own colonist). While placing: move wakes the mouse cursor, left places, right cancels.
func _unhandled_input(event: InputEvent) -> void:
	if remote:  # the keys and mouse of this machine are not theirs
		return
	if is_sleeping():  # only moving or cancelling does anything, and _physics_process handles that
		return
	var event_frame := PlayerInput.capture_event(self, _prefix(), event)
	if removal_cell != NO_CELL and event is InputEventMouse:  # clicks on the world wait for the answer
		if event_frame.mouse_right_pressed:
			cancel_removal()
		return
	if owns_screen and not GameSession.menu_open and not GameSession.typing:
		# Esc is p1_cancel, also on a joined screen whose own colonist sits in another seat.
		var cancelled := event_frame.pressed.has("cancel") or event.is_action_pressed("p1_cancel")
		if event.is_action_pressed("toggle_log"):
			_toggle_log()
			get_viewport().set_input_as_handled()
			return
		if mailbox_open and cancelled:
			close_mailbox()
			get_viewport().set_input_as_handled()
			return
		if screen != null and cancelled:
			screen.close()
			get_viewport().set_input_as_handled()
			return
		if log_open and cancelled:
			close_board()
			get_viewport().set_input_as_handled()
			return
		var bar_open := build_state == BuildState.MENU or (build_state == BuildState.PLACING and menu != null and menu.visible)
		var dock_digit: bool = bar_open and event is InputEventKey \
				and (event as InputEventKey).physical_keycode in BuildMenu.DIGIT_KEYS
		for i in HOTBAR_SIZE:
			if not dock_digit and event_frame.pressed.has("hotbar_%d" % (i + 1)):
				use_hotbar(i)
				get_viewport().set_input_as_handled()
				return
		if event_frame.pressed.has("paste_layout"):
			start_paste()
			get_viewport().set_input_as_handled()
			return
	if controls_index() == 1:
		if event is InputEventMouseMotion:
			_pointer_at = event.position
		var busy := GameSession.menu_open or GameSession.typing or panel_machine != null or log_open or mailbox_open or screen != null
		if event is InputEventMouse and not busy and _process_layout_mouse(event_frame):
			get_viewport().set_input_as_handled()
			return
	if build_state == BuildState.NONE and controls_index() == 1 and event_frame.mouse_left_pressed:
		_mine_click = true
		return
	if build_state == BuildState.PAINTING and controls_index() == 1:
		if event_frame.mouse_moved:
			_mouse_age = 0.0
		elif event_frame.mouse_left_pressed:
			_mouse_age = 0.0
			_input_frame = event_frame
			_process_painting(0.0)
			get_viewport().set_input_as_handled()
		elif event_frame.mouse_right_pressed:
			close_build()
			get_viewport().set_input_as_handled()
		return
	if build_state != BuildState.PLACING and build_state != BuildState.PASTING or controls_index() != 1:
		return
	if event_frame.mouse_moved:
		_mouse_age = 0.0
	elif event_frame.mouse_left_pressed:
		_mouse_age = 0.0
		_input_frame = event_frame
		if build_state == BuildState.PASTING:
			_process_pasting(0.0)
		else:
			_process_placing(0.0)  # refresh the cursor under the click
		get_viewport().set_input_as_handled()
	elif event_frame.mouse_right_pressed:
		_cancel_placing()
		get_viewport().set_input_as_handled()
	elif event_frame.mouse_left_released:
		cursor_cell = pick_cursor(event_frame.cursor_cell)
		_end_stroke()  # the next click starts a new undo step


## A player's remove key: asks first when GameSettings.confirm_remove is on, else removes at once. A co-op client asks
## here too, so nothing is sent to the host before the answer.
func request_removal(cell: Vector2i) -> void:
	var target := _removal_target_at(cell)
	var b := world.building_at(cell)
	if target == "" or not GameSettings.confirm_remove or (b != null and Buildings.is_fixed(b.id)):
		demolish_at(cell)  # nothing to lose: demolish_at does nothing, or says the building stays
		return
	_end_stroke()
	removal_cell = cell
	_removal_target = target
	mine_progress = 0.0


## "" when there is nothing to remove on `cell`, else text that changes when something else stands there.
func _removal_target_at(cell: Vector2i) -> String:
	var b := world.building_at(cell)
	if b != null:
		return "%s@%s" % [b.id, b.cell]
	if world.forestry.saplings.has(cell):
		return Forestry.SAPLING_ITEM
	return Roads.ID if world.roads.has(cell) else ""


## The name of the structure the question is about.
func removal_name() -> String:
	var b := world.building_at(removal_cell)
	if b != null:
		return b.display_name()
	if world.forestry.saplings.has(removal_cell):
		return Items.item_name(Forestry.SAPLING_ITEM)
	return Buildings.def(Roads.ID).name


func confirm_removal() -> void:
	if removal_cell == NO_CELL:
		return
	var cell := removal_cell
	var unchanged := _removal_target_at(cell) == _removal_target
	removal_cell = NO_CELL
	if unchanged:
		demolish_at(cell)


func cancel_removal() -> void:
	removal_cell = NO_CELL


## One frame with the question up: use confirms; cancel, build or remove again keeps the structure. The colonist
## stands still.
func _process_removal(delta: float) -> void:
	if world.requests != null:
		_walk_ahead(false, delta)
	else:
		velocity = Vector2.ZERO
	var pressed := _input_frame.pressed
	# An event popup takes Space and Enter for its OK button, which must not also delete.
	if _removal_target_at(removal_cell) != _removal_target or GameClock.is_event_paused() \
			or pressed.has("cancel") or pressed.has("build") or pressed.has("demolish"):
		cancel_removal()
	elif pressed.has("use"):
		confirm_removal()


## Removes the building covering `cell` and refunds its cost to where it came from, as far as it fits
## (the crash pod stays). One undo step.
func demolish_at(cell: Vector2i) -> void:
	var b := world.building_at(cell)
	var sapling := b == null and world.forestry.saplings.has(cell)
	var road := b == null and not sapling and world.roads.has(cell)
	if (b != null or sapling or road) and ask_host(Requests.Act.DEMOLISH, [cell]):
		return
	if sapling:
		_take_sapling(cell)
	elif road:
		_take_road(cell)
	elif b and Buildings.is_fixed(b.id):
		message.emit("The %s stays" % b.display_name().to_lower())
	elif b:
		var state := b.to_save()
		var paid := _paid_for(b)
		world.remove_building(cell)  # first, so a removed crate is not refunded into itself
		var refund := _give_back(paid)
		_set_undo("remove", [{"id": b.id, "anchor": b.cell, "rot": b.rot, "state": state, "money": refund.given}])
		message.emit("Removed %s%s" % [b.display_name(), " (some refund lost, inventory full)" if refund.lost else ""])


## Lifts the road on `cell`, giving its cost back to the player. One undo step.
func _take_road(cell: Vector2i) -> void:
	var shares: Array[Dictionary] = []
	var cost := Buildings.cost_of(Roads.ID)
	for item: String in cost:
		shares.append({"cell": NO_CELL, "item": item, "count": cost[item]})
	world.roads.lift(cell)
	var refund := _give_back(shares)
	_set_undo("remove", [{"id": Roads.ID, "anchor": cell, "rot": 0, "money": refund.given}])
	message.emit("Removed Road%s" % (" (some refund lost, inventory full)" if refund.lost else ""))


## The cost of `b` as shares {cell, item, count}: what storage paid, the rest from the player (NO_CELL).
func _paid_for(b: Building) -> Array[Dictionary]:
	var shares: Array[Dictionary] = b.drawn.duplicate(true)
	var cost := b.build_cost()
	for item: String in cost:
		var rest: int = cost[item]
		for d in b.drawn:
			if d.item == item:
				rest -= d.count
		if rest > 0:
			shares.append({"cell": NO_CELL, "item": item, "count": rest})
	return shares


## The crate or silo anchored at `cell`, null when there is none (any more).
func _storage_at(cell: Vector2i) -> Building:
	var b := world.building_at(cell) if cell != NO_CELL else null
	return b if b != null and b.cell == cell and Logistics.BUILD_STORAGE_IDS.has(b.id) else null


## Returns shares to the storage they came from, and what does not fit there to the player.
## {given: the shares as they actually landed, lost: true when the player had no room either}.
func _give_back(shares: Array[Dictionary]) -> Dictionary:
	var given: Array[Dictionary] = []
	var lost := false
	for share in shares:
		var left: int = share.count
		var store := _storage_at(share.cell)
		if store != null:
			var spill := store.storage.add(share.item, left)
			if spill < left:
				given.append({"cell": share.cell, "item": share.item, "count": left - spill})
			left = spill
		if left > 0:
			var spill := inventory.add(share.item, left)
			if spill < left:
				given.append({"cell": NO_CELL, "item": share.item, "count": left - spill})
			lost = lost or spill > 0
	return {"given": given, "lost": lost}


## Takes refunded shares again, the player covering what a storage no longer holds. All or nothing:
## returns "" when done, else why not.
func _reclaim(shares: Array[Dictionary]) -> String:
	var from_player := {}  # item -> count
	var from_storage: Array[Dictionary] = []
	for share in shares:
		var store := _storage_at(share.cell)
		var taken := mini(share.count, store.storage.count(share.item)) if store != null else 0
		if taken > 0:
			from_storage.append({"inventory": store.storage, "item": share.item, "count": taken})
		if share.count > taken:
			from_player[share.item] = from_player.get(share.item, 0) + share.count - taken
	for item: String in from_player:
		if inventory.count(item) < from_player[item]:
			return "Need %d more %s" % [from_player[item] - inventory.count(item), Items.item_name(item)]
	for t in from_storage:
		(t.inventory as Inventory).remove(t.item, t.count)
	for item: String in from_player:
		inventory.remove(item, from_player[item])
	return ""


## Places the chosen building at the ghost if it is allowed and paid for; placement stays active.
## Pressing starts a drag stroke: holding and moving then lays more of the same.
func place_here() -> void:
	if placing_id == Buildings.CABLE:
		_press_cable()
		return
	_stroke_open = true
	_drag_cell = cursor_cell
	if ask_host(Requests.Act.PLACE, _place_args()):
		return
	if Buildings.upgrade_from(placing_id) != "":
		var err := ghost_error()
		message.emit(err if err != "" else world.building_at(ghost_anchor()).prev_interact(self))  # Q on it upgrades too
		return
	var res := _place_at(ghost_anchor(), true)
	if res == PlaceResult.PLACED:
		_announce_built(1)
	else:
		message.emit(ghost_error())


## What the host needs to know of a press of the place key: what, where the cursor is, and where a cable starts.
func _place_args() -> Array:
	return [placing_id, cursor_cell, placing_rot, cable_from]


## Host: the press of the place key a co-op client sent (`_place_args`). On this side its colonist is not placing.
func place_for_client(id: String, cell: Vector2i, rot: int, from: Vector2i) -> void:
	placing_id = id
	cursor_cell = cell
	placing_rot = rot
	cable_from = from
	place_here()
	_forget_client_placing()


## Host: a co-op client's held stroke moved from cell `from` to `cell`; see `_stroke_step`. True when it ran out of
## materials, which ends the stroke.
func drag_for_client(id: String, cell: Vector2i, rot: int, from: Vector2i) -> bool:
	placing_id = id
	placing_rot = rot
	_drag_cell = from
	_stroke_open = true
	_stroke_step(cell)
	var ran_out := not _stroke_open
	_forget_client_placing()
	return ran_out


func _forget_client_placing() -> void:
	placing_id = ""
	placing_rot = 0
	cable_from = NO_CELL
	_stroke_open = false


## Tries one placement at `anchor`: placement rule first, then the cost. Pays (own inventory first, then
## crates and silos), builds and records the undo step.
func _place_at(anchor: Vector2i, new_step: bool) -> PlaceResult:
	var id := placing_id
	if world == null or id == "" or world.placement_error(id, anchor, placing_rot) != "":
		return PlaceResult.BLOCKED
	if _cost_error() != "":
		return PlaceResult.BROKE
	var storages := _storages_for(anchor)  # found before placing, so a new crate never pays for itself
	var shares := Inventory.take_across(_pay_sources(storages), Buildings.cost_of(id))
	var entry := {"id": id, "anchor": anchor, "rot": placing_rot}
	var b: Building = null
	if id == Roads.ID:
		world.roads.lay(anchor)
		entry["money"] = _shares_by_cell(shares, storages)  # a road remembers no payer, its undo step does
	else:
		b = world.place_building(id, anchor, placing_rot)
		_note_drawn(b, shares, storages)
	remember_building(id)
	GameSettings.buildings_placed += 1
	if new_step or _undo.get("kind", "") != "place" or int(_undo.get("epoch", -1)) != world.restore_count:
		_set_undo("place", [entry])
	else:
		_undo.entries.append(entry)
	if b != null:
		PlacePulse.spawn(world, b)
	return PlaceResult.PLACED


## The route of the cable being laid, from the picked start to the cursor.
func cable_route() -> CableRoute:
	var key := [cable_from, cursor_cell, world.buildings.size(), world.gen.deposits.size(), world.forestry.saplings.size()]
	if _route == null or key != _route_key:
		_route_key = key
		_route = CableRoute.plan(world, world.building_at(cable_from), cursor_cell)
	return _route


## The place key on a cable: the first press picks the structure to start at, the next one lays the route.
func _press_cable() -> void:
	if world.building_at(cable_from) != null:
		_lay_cable()
		return
	var err := ghost_error()
	if err == "":
		cable_from = cursor_cell
		_stroke_open = true
	message.emit(err if err != "" else "Now pick what to connect it to")


## The place key or button was let go. A cable dragged onto another structure is laid; after a plain click the
## start stays picked and waits for the second click.
func _end_stroke() -> void:
	var was_open := _stroke_open
	_stroke_open = false
	if was_open and placing_id == Buildings.CABLE and cable_from != NO_CELL:
		var over := world.building_at(cursor_cell)
		if over != null and over != world.building_at(cable_from):
			_lay_cable()


## Pays for the planned route and lays it as one undo step. Cables that are short are made by hand on the spot.
func _lay_cable() -> void:
	if ask_host(Requests.Act.PLACE, _place_args()):
		cable_from = NO_CELL
		return
	_route = null  # plan again: an animal may have moved since
	var err := ghost_error()
	if err != "":
		message.emit(err)
		return
	var cells := cable_route().cells
	var storages := Logistics.build_storages(world, cells)
	var sources := _pay_sources(storages)
	var shares := _take_cost(placing_cost(), sources)  # {} when building is free
	var laid := world.lay_cable(cells)
	var next := 0
	for share in shares:
		for i: int in share.count:
			if share.source > 0:  # source 0 is the player
				laid[next].drawn.append({"cell": storages[share.source - 1].cell, "item": share.item, "count": 1})
			next += 1
	cable_from = NO_CELL
	remember_building(Buildings.CABLE)
	GameSettings.buildings_placed += 1
	_set_undo("place", cells.map(func(c: Vector2i) -> Dictionary: return {"id": Buildings.CABLE, "anchor": c, "rot": 0}))
	PlacePulse.spawn(world, laid.back())
	_announce_built(cells.size())


## Makes at least `need` of `item` with its hand recipe from what `sources` hold. Returns how many were made.
func _make_by_hand(item: String, need: int, sources: Array[Inventory]) -> int:
	if need <= 0:
		return 0
	var recipe: Dictionary = Recipes.RECIPES[item]
	var batches := Recipes.hand_batches(item, need)
	for input: String in recipe["in"]:
		Inventory.take_across(sources, {input: int(recipe["in"][input]) * batches})
	var made: int = batches * int(recipe.out[item])
	world.note_item(item)
	world.item_made.emit(item, made)
	return made


func _announce_built(count: int) -> void:
	world.power.update(world.buildings.values(), 0.0)  # so the new building counts in the load
	var warning := world.power.shortage_hint(GameClock.daylight() > DAY_LIGHT_MIN)
	var text: String = "Built " + Buildings.def(placing_id).name + (" x%d" % count if count > 1 else "")
	if count == 1 and _undo.get("kind", "") == "place" and not (_undo.entries as Array).is_empty():
		var e: Dictionary = _undo.entries.back()
		var placed := world.building_at(e.anchor)
		if placed is Drill:
			var drill := placed as Drill
			text += " on %s (%s)" % [Items.item_name(drill.item_id()), drill.purity()]
	message.emit(text + ("  " + warning if warning != "" else ""))


## The cells a drag walks from `from` (left out) to `to` (included): a straight 4-connected line, so fast
## mouse moves do not leave gaps.
static func drag_cells(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var d := to - from
	var nx := absi(d.x)
	var ny := absi(d.y)
	var ix := 0
	var iy := 0
	var at := from
	while (ix < nx or iy < ny) and out.size() < DRAG_MAX_CELLS:
		# step the axis that is less far along its way, so the line stays straight
		if iy >= ny or (ix < nx and (ix * 2 + 1) * ny <= (iy * 2 + 1) * nx):
			ix += 1
			at.x += signi(d.x)
		else:
			iy += 1
			at.y += signi(d.y)
		out.append(at)
	return out


## One frame of a held stroke: lays the cells the cursor crossed since the last frame, unless it jumped further than
## DRAG_FRAME_CELLS (#616: a frame hitch must not lay a row nobody aimed at). The stroke goes on from `cell` either way.
func _stroke_step(cell: Vector2i) -> void:
	var jump := cell - _drag_cell
	var lays := Buildings.is_draggable(placing_id) and maxi(absi(jump.x), absi(jump.y)) <= DRAG_FRAME_CELLS
	if lays and not ask_host(Requests.Act.PLACE_ROW, [placing_id, cell, placing_rot, _drag_cell]):
		drag_place_to(cell)
	else:
		_drag_cell = cell


## Drag step: builds on every free valid cell from the last handled cursor cell to `cell`, one per cell, and
## stops at the first one that cannot be paid for. Only buildings that opt in are dragged (Buildings.is_draggable):
## for any other one press places one. Returns how many were built.
func drag_place_to(cell: Vector2i) -> int:
	if not Buildings.is_draggable(placing_id):
		_drag_cell = cell
		return 0
	var built := 0
	var broke := false  # the stroke ran out of materials
	var from := _drag_cell if _drag_cell != NO_CELL else cell
	for c in drag_cells(from, cell):
		var anchor := c - (Buildings.size_of(placing_id, placing_rot) - Vector2i.ONE) / 2
		var res := _place_at(anchor, false)
		if res == PlaceResult.PLACED:
			built += 1
		elif res == PlaceResult.BROKE:
			broke = true
			break
	_drag_cell = cell
	if built > 0:
		_announce_built(_undo.entries.size() if _undo.get("kind", "") == "place" else built)
	if broke:
		message.emit(_cost_error())
		_stroke_open = false  # out of materials: the stroke ends until the key is pressed again
	return built


func _set_undo(kind: String, entries: Array) -> void:
	_undo = {"kind": kind, "entries": entries, "epoch": world.restore_count if world != null else 0}


## Is there a build or removal to take back?
func can_undo() -> bool:
	return not _undo.is_empty() and world != null and int(_undo.epoch) == world.restore_count


## Takes back the last placement (or whole drag stroke) or the last removal. A placement gives the exact cost
## back to where it came from (what the building held comes to the player when it fits); a removal builds the
## same building again with its contents and charges exactly what the removal refunded. Returns true when something was undone.
func undo_last() -> bool:
	if ask_host(Requests.Act.UNDO):
		return false
	if not can_undo():
		message.emit("Nothing to undo")
		return false
	var undo := _undo
	var count := 0
	var lost := false
	var name := ""
	var entries: Array = undo.entries
	if undo.kind == "place":
		for i in range(entries.size() - 1, -1, -1):
			var e: Dictionary = entries[i]
			if e.id == Roads.ID:
				if not world.roads.has(e.anchor):
					continue
				world.roads.lift(e.anchor)
				lost = _give_back(e.money).lost or lost
				name = "Road" if count == 0 or name == "Road" else "buildings"
				count += 1
				continue
			var b := world.building_at(e.anchor)
			if b == null or b.id != e.id or b.cell != e.anchor:
				continue  # changed since: leave it alone
			if b.storage != null:
				b.storage.transfer_all_to(inventory)
				lost = lost or b.storage.stacks().any(func(s): return s != null)
			var paid := _paid_for(b)
			world.remove_building(e.anchor)
			lost = _give_back(paid).lost or lost
			var label: String = Buildings.def(e.id).name
			name = label if count == 0 or name == label else "buildings"  # a pasted layout mixes them
			count += 1
		if count == 0:
			message.emit("Nothing left to undo")
			_undo = {}
			return false
		message.emit("Undid %s%s%s" % [name, " x%d" % count if count > 1 else "", " (some items lost, inventory full)" if lost else ""])
	elif undo.kind == "paint":
		for e: Dictionary in entries:
			var b := world.building_at(e.cell)
			if b == null or b.id != e.id or b.cell != e.cell:
				continue
			b.set_paint(str(e.old))
			name = Buildings.def(e.id).name
			count += 1
		if count == 0:
			message.emit("Nothing left to undo")
			_undo = {}
			return false
		message.emit("Undid paint on %s%s" % [name, " x%d" % count if count > 1 else ""])
	else:
		var e: Dictionary = entries[0]
		var err := world.placement_error(e.id, e.anchor, e.rot)
		if err == "":
			err = _reclaim(e.money)
		if err != "":
			message.emit("Can't undo: " + err)
			return false
		if e.id == Roads.ID:
			world.roads.lay(e.anchor)
		else:
			var b := world.place_building(e.id, e.anchor, e.rot)
			b.from_save(e.state)
			if b is Machine:
				(b as Machine).sparkle_left = 0.0  # another machine may sparkle by now, and only one does
			PlacePulse.spawn(world, b)
		message.emit("Restored %s" % Buildings.def(e.id).name)
	_undo = {}
	return true


func _snap_facing(dir: Vector2) -> Vector2:
	if abs(dir.x) > abs(dir.y):
		return Vector2(sign(dir.x), 0)
	return Vector2(0, sign(dir.y))


func can_mine_target() -> bool:
	if world == null:
		return false
	return not world.deposit_at(target_cell).is_empty() or world.is_water(target_cell) \
		or world.building_at(target_cell) != null or world.forage.can_pick(target_cell)


## Digs the sapling at `cell` back up, so a badly placed one never blocks building.
func _take_sapling(cell: Vector2i) -> void:
	if inventory.add(Forestry.SAPLING_ITEM) != 0:
		message.emit("Inventory full")
		return
	world.forestry.take(cell)
	message.emit("Dug up the sapling")


## Plants a carried sapling on the target cell. False when there is none or the ground does not take it.
func plant_sapling() -> bool:
	if world == null or inventory.count(Forestry.SAPLING_ITEM) == 0 or not world.forestry.can_plant(target_cell):
		return false
	inventory.remove(Forestry.SAPLING_ITEM, 1)
	world.forestry.plant(target_cell)
	message.emit("Planted a sapling")
	return true


func _process_use(delta: float, frame: PlayerInput = null) -> void:
	# Direct callers outside a physics tick still sample local controls.
	_input_frame = frame if frame != null else PlayerInput.capture(self, _prefix(), _mouse_age < MOUSE_IDLE)
	if _input_frame.pressed.has("use") and plant_sapling():
		mine_progress = 0.0
		return
	if _input_frame.pressed.has("use") and world != null and world.finds.is_visible_at(target_cell):
		_collect_find(target_cell)
		mine_progress = 0.0
		return
	if _input_frame.pressed.has("use") and world != null and world.poi.can_open(target_cell):
		_open_site(target_cell)
		mine_progress = 0.0
		return
	if not _input_frame.held.has("use") or not can_mine_target():
		mine_progress = 0.0
		return
	if world.forage.can_pick(target_cell):
		_process_pick(delta)
		return
	var deposit := world.deposit_at(target_cell)
	var tree: bool = not deposit.is_empty() and Items.is_tree(deposit.type)
	if tree and not gear.has(CHOP_TOOL):
		mine_progress = 0.0
		return
	var item: String = "water" if deposit.is_empty() else Items.DEPOSITS[deposit.type].item
	if not inventory.can_add(item):
		mine_progress = 0.0
		if _input_frame.pressed.has("use"):
			message.emit("Inventory full")
		return
	var seconds: float = Items.WATER_COLLECT_TIME if deposit.is_empty() else hit_time(deposit.type)  # the tool only speeds up mining
	var dt := GameClock.scaled(delta)
	if dt <= 0.0:
		return
	mine_progress += dt / seconds
	if mine_progress < 1.0:
		return
	mine_progress = 0.0
	if deposit.is_empty():
		collect_pickup("water")
	else:
		var was_meteor := bool(deposit.get("meteor", false))
		var was_crystal := String(deposit.get("type", "")) == "crystal"
		var count := world.hit_yield(target_cell)
		var dropped := world.hit_deposit(target_cell)
		for i in count if dropped != "" else 0:
			_spawn_pickup(dropped, world.center_of(target_cell))
		if world.deposit_at(target_cell).is_empty():
			if tree and (world.forestry.roll_sapling() or perk("seed_saver", 0.0) > 0.0):
				_spawn_pickup(Forestry.SAPLING_ITEM, world.center_of(target_cell))
			var tuning := world.roll_tuning_crystal(was_meteor, was_crystal)
			if tuning != "":
				_spawn_pickup(tuning, world.center_of(target_cell))


## One press of use on a hidden find collects it: its reward goes to the inventory and its note is shown.
func _collect_find(cell: Vector2i) -> void:
	var item := Finds.reward_of(world.finds.spots[cell])
	if not inventory.can_add(item):
		message.emit("Inventory full")
		return
	var kind := world.collect_find(cell)
	collect_pickup(item)
	var entry: Dictionary = Finds.KINDS[kind]
	message.emit("%s: %s" % [entry.name, entry.lore])


## One press of use on a site opens it: what does not fit in the bag drops beside it.
func _open_site(cell: Vector2i) -> void:
	var site: Dictionary = Poi.SITES[world.poi.open(cell)]
	var left := inventory.add(site.item, site.count)
	if left < site.count:
		world.item_picked_up.emit(self, site.item, site.count - left)
	for i in left:
		_spawn_pickup(site.item, world.center_of(cell))
	message.emit("%s: %s" % [site.name, site.lore])


## Holding use on a ripe wild plant picks it by hand, straight into the inventory.
func _process_pick(delta: float) -> void:
	if not inventory.can_add(world.forage.item_at(target_cell)):
		mine_progress = 0.0
		if _input_frame.pressed.has("use"):
			message.emit("Inventory full")
		return
	mine_progress += GameClock.scaled(delta) / Forage.PICK_TIME
	if mine_progress < 1.0:
		return
	mine_progress = 0.0
	var picked := world.pick_plant(target_cell)
	collect_pickup(picked)
	for i in int(perk("green_hands", 0.0)):
		if not collect_pickup(picked):
			_spawn_pickup(picked, world.center_of(target_cell))
	var seed_item := Crops.seed_for_forage(picked)
	if seed_item != "" and not collect_pickup(seed_item):
		_spawn_pickup(seed_item, world.center_of(target_cell))


## Stores a collected pickup in this player's inventory and announces it for chime and floating numbers.
func collect_pickup(item: String, count := 1) -> bool:
	if inventory.add(item, count) != 0:
		return false
	if world != null:
		world.item_picked_up.emit(self, item, count)
	return true


func _spawn_pickup(item: String, at: Vector2) -> void:
	var p := preload("res://scripts/world/pickup.gd").new()
	p.world = world
	p.item_id = item
	p.global_position = at
	get_parent().add_child(p)


## Fires the handheld resource scanner if carried and off cooldown (fitting a carried focus lens first).
func trigger_scan() -> bool:
	if world == null or inventory.count(Scanner.ITEM) <= 0:
		return false
	if scanner.cooldown_left > 0.0:
		message.emit("Scanner recharging (%d s)" % maxi(1, ceili(scanner.cooldown_left)))
		return false
	var fitted := not scanner.upgraded and inventory.count(Scanner.LENS_ITEM) > 0
	scanner.bonus_cells = int(perk("long_sweep", 0.0))
	var found := scanner.pulse(world, world.cell_of(global_position), inventory, global_position)
	if _scan_ping != null:
		_scan_ping.play_pulse()
	show_on_client(Requests.View.SCAN)
	if fitted:
		message.emit("Focus lens fitted (%d cells)  -  %d deposits pinged" % [scanner.pulse_range, found.size()])
	elif found.is_empty():
		message.emit("No deposits within %d cells" % scanner.pulse_range)
	else:
		message.emit("Pinged %d %s" % [found.size(), "deposit" if found.size() == 1 else "deposits"])
	return true


## Co-op client: draws the pulse the host has just fired for this player.
func show_scan() -> void:
	scanner.cooldown_left = 0.0  # the host has checked its own
	scanner.upgrade(inventory)  # a lens the host has just fitted is still in this bag, its record comes later
	scanner.bonus_cells = int(perk("long_sweep", 0.0))
	scanner.pulse(world, world.cell_of(global_position), null, global_position)
	_scan_ping.play_pulse()


func _on_scanner_pulsed(_origin: Vector2i, range_cells: int, _found: Array[Vector2i], _arrow: Vector2i) -> void:
	if world != null and world.terrain_view != null:
		world.terrain_view.spawn_scan_ring(scanner.pulse_pos_px, range_cells, Scanner.RING_DURATION)


func _on_scanner_deposit_pinged(_cell: Vector2i, deposit_type: String) -> void:
	if _scan_ping != null:
		_scan_ping.play_find(Scanner.is_rare_mineral(deposit_type))
