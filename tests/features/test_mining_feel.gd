extends "res://tests/test_base.gd"
## Mining by hand feels punchy and now and then lucky (#746). Every hit comes from holding the real use key.

const HITS := 3
const MAX_FRAMES := 60 * 8  # HITS on the slowest deposit take 4.5 s
const NUDGE_TOGGLE := "MINING CAMERA NUDGE"
const HUE_SLACK := 0.01
const PITCH_SLACK := 0.0001  # float noise on a pitch
const FELT_M := CameraRig.NUDGE_M / 2.0  # a nudge one frame after the hit is still more than this
const STILL_M := 0.001  # float noise in the camera position stays under this
const WALK_CELLS := 5  # how far out of reach the deposit of the walking test is
const STOP_FRAMES := 30  # half a second, ample for the colonist to brake

var _main: Node
var _world: World
var _player: Player
var _struck: Array[Vector2i] = []


func run() -> bool:
	await _test_mining_feel()
	return true


func _test_mining_feel() -> void:
	print("Mining feel")
	var had_nudge := GameSettings.camera_nudge
	_main = await _fresh_run()
	_world = _main.world
	_player = _main.get_node("Logic/Objects/Player1")
	GameClock.set_speed_index(1)
	for i in 2:
		await get_tree().process_frame  # the camera knows this screen's players from its first frame on

	_set_nudge(true)
	var copper := await _mine(_ordinary("copper"))
	_set_nudge(false)
	var still := await _mine(_ordinary("copper"))
	var chunky := (copper + still).all(func(hit: Dictionary) -> bool:
		return hit.chunks >= Juice.CHUNK_MIN and absf(hit.hue - Items.DEPOSITS.copper.color.h) < HUE_SLACK)
	check(copper.size() == HITS and still.size() == HITS and chunky
		and copper.all(func(hit: Dictionary) -> bool: return hit.nudge > FELT_M and hit.nudge <= CameraRig.NUDGE_M + STILL_M)
		and still.all(func(hit: Dictionary) -> bool: return hit.nudge < STILL_M),
		"each hit throws chunks in the resource's colour and nudges the camera slightly; the setting turns the nudge off")

	await _wait(HitSound.RESET_IDLE)
	var combo := (await _mine(_ordinary("iron"))).map(func(hit: Dictionary) -> float: return hit.pitch)
	await _wait(HitSound.RESET_IDLE)
	var after_pause: float = (await _mine(_ordinary("iron")))[0].pitch
	var iron := pow(2.0, HitSound.TOUGH_SEMITONES * HitSound.toughness("iron") / HitSound.SEMITONES_PER_OCTAVE)
	var slack := pow(2.0, HitSound.PITCH_VARIATION / HitSound.SEMITONES_PER_OCTAVE)
	var at_base := func(pitch: float) -> bool: return pitch >= iron / slack - PITCH_SLACK and pitch <= iron * slack + PITCH_SLACK
	check(at_base.call(combo[0]) and combo[1] > combo[0] and combo[2] > combo[1] and at_base.call(after_pause),
		"consecutive hits raise the hit sound's pitch and it resets after a pause %s, then %.2f" % [combo, after_pause])

	await _test_rare_vein()
	_test_client_sees_hits()
	await _test_hold_to_walk()
	GameSettings.camera_nudge = had_nudge
	GameSettings.save()
	_main.queue_free()
	await get_tree().process_frame


func _test_rare_vein() -> void:
	var gen := _world.gen
	var vein := _find(func(c: Vector2i) -> bool: return gen.rare_veins.has(c))
	var plain := _find(func(c: Vector2i) -> bool: return not gen.rare_veins.has(c) and gen.deposits[c].type == gen.deposits[vein].type)
	var sparkle: VeinSparkle = _main.vein_sparkle
	var all_glimmer := gen.rare_veins.keys().all(sparkle.has_glint) and sparkle.get_child_count() == gen.rare_veins.size()
	var on_stone: bool = sparkle.glint_mesh(vein) == _main.views.props.model_mesh(vein) and not sparkle.has_glint(plain)
	check(all_glimmer and on_stone, "every rare vein glimmers on its own deposit mesh and an ordinary deposit does not")
	var from_plain := await _yield_of(plain)
	var from_vein := await _yield_of(vein)
	await get_tree().process_frame  # the glimmer goes on the frame after
	check(not sparkle.has_glint(vein) and from_vein == from_plain * (1 + World.RARE_VEIN_BONUS),
		"rare sparkling veins give a bonus yield (%d items, %d from an ordinary deposit) and stop glimmering when mined out" % [from_vein, from_plain])

	var again := WorldGen.new().generate(gen.seed_value, gen.map_size)
	var minable := gen.purity.size()
	check(again.rare_veins == gen.rare_veins and again.deposits.size() > 0
		and gen.rare_veins.size() > 0 and gen.rare_veins.size() < minable / 10.0,
		"the seed alone decides which veins are rare (%d of %d)" % [gen.rare_veins.size(), minable])


## A co-op client's own hits are the host's: it only hears that the deposit has fewer hits left.
func _test_client_sees_hits() -> void:
	var rock := _ordinary("rock")
	var struck: Array[Vector2i] = []
	_world.deposit_struck.connect(func(cell: Vector2i, _item: String) -> void: struck.append(cell))
	_world.mirror_mode = true
	var state := _world.cell_state(rock).duplicate(true)
	_world.mirror_cell(rock, state)
	var unchanged := struck.size()
	state.deposit.hits -= 1
	_world.mirror_cell(rock, state)
	check(unchanged == 0 and struck == [rock], "a co-op client shows a hit the host reports, once")
	_world.mirror_mode = false


## Holding the left button walks to a deposit out of reach and mines it (#828).
func _test_hold_to_walk() -> void:
	var rocks := _walk_course()
	var start: Vector2i = rocks.first + Vector2i(-WALK_CELLS, 0)
	var wall: Vector2i = start + Vector2i(2, 0)
	_world.deposit_struck.connect(_note_struck)

	_player.global_position = _world.center_of(start)
	_player.velocity = Vector2.ZERO
	await _hold_on(rocks.first, func() -> bool: return _world.deposit_at(rocks.first).is_empty())
	check(_world.deposit_at(rocks.first).is_empty() and _world.building_at(wall) != null,
		"holding the left button on a deposit 5 cells away walks around what is in the way and mines it")

	await _hold_on(rocks.second, func() -> bool: return _struck.has(rocks.second))
	check(_struck.has(rocks.second), "still holding, moving onto the next deposit walks there and mines it")

	_player.global_position = _world.center_of(start)
	_player.velocity = Vector2.ZERO
	await _hold_on(rocks.second, func() -> bool: return _player.velocity != Vector2.ZERO, false)
	var walking := _player.velocity != Vector2.ZERO
	await _frames(Vector2.ZERO, true, 1, Vector2.UP)
	await _frames(Vector2.ZERO, true, STOP_FRAMES)
	var after_key := _player.velocity
	await _frames(Vector2.ZERO, false, 1)  # the button goes up, so the next press may walk again
	await _hold_on(rocks.second, func() -> bool: return _player.velocity != Vector2.ZERO, false)
	var walking_again := _player.velocity != Vector2.ZERO
	await _frames(Vector2.ZERO, false, STOP_FRAMES)
	check(walking and after_key == Vector2.ZERO and walking_again and _player.velocity == Vector2.ZERO,
		"releasing the button or pressing a movement key stops the walk at once")
	_world.deposit_struck.disconnect(_note_struck)


func _note_struck(cell: Vector2i, _item: String) -> void:
	_struck.append(cell)


## Two rocks on cleared ground, the first 5 cells from where the walk starts with a crate in the way.
func _walk_course() -> Dictionary:
	var cells: Array[Vector2i] = []
	for y in range(-2, 5):
		for x in range(-WALK_CELLS - 1, 2):
			cells.append(Vector2i(x, y))
	var first := _find(func(c: Vector2i) -> bool: return _world.gen.deposits[c].type == "rock" and cells.all(
		func(o: Vector2i) -> bool: return not _world.gen.is_water(c + o) and _world.building_at(c + o) == null))
	var second := first + Vector2i(-2, 3)
	for offset in cells:
		if offset != Vector2i.ZERO:
			_world.gen.deposits.erase(first + offset)
	_world.gen.deposits[second] = _world.gen.deposits[first].duplicate()
	_world.place_building("crate", first + Vector2i(-3, 0))
	return {"first": first, "second": second}


## Puts the mouse over `cell` and holds the left button, the mouse kept still on screen, until `done` answers true.
func _hold_on(cell: Vector2i, done: Callable, release := true) -> void:
	_main.camera.snap_to_target()
	var height := _world.terrain_view.height_at_px(_world.center_of(cell))
	var pointer: Vector2 = _main.camera.unproject_position(Space.to_3d(_world.center_of(cell), height))
	_player._mine_click = true
	for i in MAX_FRAMES:
		if done.call():
			break
		await _frames(pointer, true, 1)
	if release:
		await _frames(pointer, true, 1)


## The camera follows the colonist, so the cell under a still `pointer` changes along the way, as it does in play.
func _frames(pointer: Vector2, held: bool, count: int, keys := Vector2.ZERO) -> void:
	for i in count:
		var frame := PlayerInput.new()
		frame.mouse_left = held
		frame.pointer = pointer
		frame.cursor_cell = CameraRig.mouse_cell(_main.camera, _world, pointer, _player.global_position)
		frame.direction = keys
		_player.inject_input(frame)
		await get_tree().physics_frame


## Flips the switch the player uses, in the settings panel.
func _set_nudge(on: bool) -> void:
	var holder := VBoxContainer.new()
	add_child(holder)
	SettingsPanel.build_into(holder, func() -> void: pass, func(_tab: int) -> void: pass, 0)
	for toggle: CheckButton in holder.find_children("*", "CheckButton", true, false):
		if toggle.text == NUDGE_TOGGLE:
			toggle.button_pressed = on
	holder.free()


## Holds use on the deposit at `cell` for `hits` hits. Returns what each one looked and sounded like.
func _mine(cell: Vector2i, hits := HITS) -> Array:
	_player.global_position = _world.center_of(cell + Vector2i.LEFT)
	_player.velocity = Vector2.ZERO
	_player.facing = Vector2.RIGHT
	_main.camera.snap_to_target()
	var juice: Juice = _main.juice
	var felt := []
	var note := func(struck: Vector2i, _item: String) -> void:
		if struck == cell:
			felt.append({})
	_world.deposit_struck.connect(note)
	Input.action_press("p1_use")
	var seen := 0
	for frame in MAX_FRAMES:
		juice._chunk_active = 0  # so what flies after this frame came from this frame's hit
		await get_tree().process_frame
		if felt.size() > seen:
			seen = felt.size()
			felt[-1] = {"chunks": juice.active_chunk_count(), "hue": juice._chunk_color[0].h,
				"pitch": juice.hit_sound._voices[juice.hit_sound._voice_index - 1].pitch_scale}
			await get_tree().process_frame  # this signal comes before the camera's own _process, so it moves after it
			var camera: CameraRig = _main.camera
			var rest := camera._focus + camera.basis.z * CameraRig.DISTANCE
			felt[-1].nudge = camera.position.distance_to(rest)
		if seen >= hits:
			break
	Input.action_release("p1_use")
	await get_tree().process_frame
	_world.deposit_struck.disconnect(note)
	return felt


## Items lying about or picked up after mining out the deposit at `cell`.
func _yield_of(cell: Vector2i) -> int:
	_player.inventory.clear()
	for pickup in get_tree().get_nodes_in_group("pickups"):
		pickup.free()
	var item: String = Items.DEPOSITS[_world.deposit_at(cell).type].item
	await _mine(cell, _world.deposit_at(cell).hits)
	return _player.inventory.count(item) + get_tree().get_nodes_in_group("pickups").size()


func _wait(seconds: float) -> void:
	var until := GameClock.elapsed + seconds
	while GameClock.elapsed < until:
		await get_tree().process_frame


## An untouched deposit of `type` that is no rare vein.
func _ordinary(type: String) -> Vector2i:
	return _find(func(c: Vector2i) -> bool: return _world.gen.deposits[c].type == type and not _world.gen.rare_veins.has(c))


## The first untouched deposit `fits` accepts that has room to stand left of it.
func _find(fits: Callable) -> Vector2i:
	for c: Vector2i in _world.gen.deposits:
		var untouched: bool = _world.gen.deposits[c].hits == Items.DEPOSITS[_world.gen.deposits[c].type].hits
		if untouched and _world.colony.is_open(c + Vector2i.LEFT) and fits.call(c):
			return c
	return Vector2i(-1, -1)
