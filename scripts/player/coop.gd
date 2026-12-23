class_name Coop
extends Node
## Local co-op on one screen: which input device drives which player, joining (a press on an unused
## gamepad, or the pause menu), leaving and rejoining, a gamepad that drops out, and pulling back a player
## the shared camera can no longer fit. Nobody joins at this screen unless the run was opened for it (`same_screen`).
## Player state stays on each Player; this node only binds devices and keeps the slots of players who left. A player on
## another machine (see NetSession) takes a slot without a device.

signal joined(p: Player)
signal left(index: int)

const MAX_PLAYERS := 4  # in one run; more than LOCAL_PLAYERS only online
const LOCAL_PLAYERS := 2  # on one shared screen; split screen is #521
const SPAWN_CELLS := 3.0  # a joining player appears within this many cells of player 1, a new one online of the pod
const LEAVE_HOLD := 1.5  # seconds the leave button (cancel key or pad Back) is held to leave
const TOAST_SECONDS := 4.0
const ASIDE_TOAST_SECONDS := 8.0  # long enough to read where to find a player who was set aside
const NUDGE_RATE := 10.0  # 1/s: a player past the camera's reach is pulled back over about 0.1 s
const STORE_ID := "crate"  # where a leaving player's things go first, nearest first; then the crash pod
const POD_ID := "crash_pod"

var main: Node  # main.gd: world, hud, views, camera, pause_menu, spawn_player
var same_screen := false  # the run was opened from Multiplayer, Same screen; set by main before `setup`
var aside_note := ""  # says where player 2 of this run's save is, "" when nobody was set aside
var overlay: CoopOverlay
var devices := {}  # player index -> Array[String] of InputSetup device ids, for players in the run or choosing
var pads: Array[int] = []  # connected gamepads, as far as this node has heard
var remotes := {}  # player index -> network peer id, for players on another machine
var waiting := {}  # player index -> true while their gamepad is gone (the reconnect banner shows)
var toast_device := ""  # the unused device the join toast speaks to
var picker_index := 0  # the player choosing a colonist before they join; 0 = nobody
var _toast_left := 0.0
var _left := {}  # player index -> Player.to_save() of a player who left, restored when they rejoin
var _installs := {}  # player index -> install id of the player on another machine (see GameSettings.install_id)
var _away := {}  # install id -> Player.to_save() of a player on another machine who left: theirs, whoever sits there next
var _leave_held := {}  # player index -> seconds the leave button has been held
var _paused_for_pad := false  # the pause menu was opened because a gamepad dropped out


## Wires the run in: player 1 keeps the WASD half (and a gamepad, see `_starting_pad`); players
## loaded from a save get the next free gamepad, else the arrow keys.
func setup(m: Node) -> void:
	main = m
	pads.assign(Input.get_connected_joypads())
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	overlay = CoopOverlay.new()
	overlay.name = "CoopOverlay"
	overlay.coop = self
	add_child(overlay)
	for p in players():
		adopt(p)


func _exit_tree() -> void:
	InputSetup.reset_bindings()  # the menus and the next run start from the default bindings


## Every player in the run, in player order.
func players() -> Array[Player]:
	var out: Array[Player] = []
	if not is_inside_tree():
		return out
	for n in get_tree().get_nodes_in_group("players"):
		out.append(n as Player)
	out.sort_custom(func(a: Player, b: Player) -> bool: return a.player_index < b.player_index)
	return out


## The players who share this screen (the camera frames these); online that is only one's own colonist.
func screen_players() -> Array[Player]:
	var out: Array[Player] = []
	for p in players():
		if main.is_on_screen(p.player_index):
			out.append(p)
	return out


func player(index: int) -> Player:
	for p in players():
		if p.player_index == index:
			return p
	return null


## The player a device is bound to, 0 when it is unused.
func owner_of(device: String) -> int:
	for index: int in devices:
		if (devices[index] as Array).has(device):
			return index
	return 0


## The lowest player slot nobody holds (nor is choosing a colonist for), 0 when the screen is full.
func free_index() -> int:
	for index in range(1, MAX_PLAYERS + 1):
		if player(index) == null and index != picker_index:
			return index
	return 0


## An unused device for a pause-menu join: a free gamepad first, then the arrow keys; "" when none is free.
func free_device() -> String:
	for id in pads:
		if owner_of(InputSetup.pad_device(id)) == 0:
			return InputSetup.pad_device(id)
	return InputSetup.KEYS_RIGHT if owner_of(InputSetup.KEYS_RIGHT) == 0 else ""


## The free slot someone at this screen can take, 0 when the screen is full or the run is not a same-screen one.
func local_index() -> int:
	var index := free_index()
	return index if same_screen and index <= LOCAL_PLAYERS else 0


func can_join() -> bool:
	return local_index() != 0 and free_device() != ""


## Gives a player who entered the run (start, save, test) their devices and a place in the camera's frame.
func adopt(p: Player) -> void:
	if not devices.has(p.player_index):
		var wanted: Array[String] = []
		if p.player_index == 1:
			wanted.append(InputSetup.KEYS_LEFT)
			var pad := _starting_pad()
			if pad != "":
				wanted.append(pad)
		elif main.is_on_screen(p.player_index):  # another machine's colonist takes no device here
			var device := free_device()
			if device != "":
				wanted.append(device)
		_bind(p.player_index, wanted)
	_sync_camera()


## The gamepad player 1 starts with, "" for none. On a shared screen only gamepad 0: another one is player 2's to join with.
func _starting_pad() -> String:
	if pads.has(0):
		return InputSetup.pad_device(0)
	return "" if same_screen or pads.is_empty() else InputSetup.pad_device(pads[0])


## A run that was not opened for two on this screen: a player 2 its save brought back waits in their slot with all
## their things, until it is.
func set_aside_player_2() -> void:
	var second := player(LOCAL_PLAYERS)
	if same_screen or main.seat != 0 or second == null:  # with a seat this is a run joined online, whose players are all there
		return
	leave(LOCAL_PLAYERS, true)
	aside_note = "%s is waiting: open this colony from Multiplayer, Same screen to play together" % second.colonist_name
	main.hud.show_message(aside_note, ASIDE_TOAST_SECONDS)


## Starts a join from `device`: a returning player comes straight back, a new one picks a colonist first.
## `also` is a second device of the same player.
func join(device: String, also := "") -> void:
	var index := local_index()
	if index == 0 or device == "" or owner_of(device) != 0:
		return
	hide_toast()
	var bound: Array[String] = [device]
	if also != "" and owner_of(also) == 0:
		bound.append(also)
	_bind(index, bound)
	if _left.has(index):
		_respawn(index, _left, index)
		return
	picker_index = index
	overlay.open_picker(index, device, _first_free_preset(index))


## The pause menu's join. It is the only way in for the arrow keys, so it takes them even with a gamepad free, and
## that pad with them.
func join_from_menu() -> void:
	var pad := free_device()
	if owner_of(InputSetup.KEYS_RIGHT) != 0:
		join(pad)
	else:
		join(InputSetup.KEYS_RIGHT, "" if pad == InputSetup.KEYS_RIGHT else pad)


## Seats network peer `id` in the next free slot: as the colonist their `install` left with, else as a colonist nobody
## wears. A player who left at this screen keeps their things (`_left`), whoever sits in the slot meanwhile.
## Returns the slot, or 0 when the run is full.
func join_remote(id: int, install := "") -> int:
	var index := free_index()
	if index == 0:
		return 0
	remotes[index] = id
	_installs[index] = install
	var none: Array[String] = []
	_bind(index, none)
	if _away.has(install):
		_respawn(index, _away, install)
	else:
		_spawn_new(index, _first_free_preset(index))
	return index


## The slot network peer `id` sits in, 0 when it has none.
func remote_index(id: int) -> int:
	for index: int in remotes:
		if remotes[index] == id:
			return index
	return 0


## Player `picker_index` picked preset `id`: they step out of the pod beside player 1.
func finish_join(id: String) -> void:
	var index := picker_index
	if index == 0:
		return
	picker_index = 0
	overlay.close_picker()
	_spawn_new(index, id)


## Backs out of the colonist choice: the device is free again.
func cancel_join() -> void:
	if picker_index == 0:
		return
	_unbind(picker_index)
	picker_index = 0
	overlay.close_picker()


## Player `index` leaves: what they carry goes into the nearest crate, then the crash pod (anything that
## still does not fit waits in their slot), and the rest of them is kept for a rejoin. Player 1 hosts the run.
## With `keep_items` everything waits in their slot: a dropped connection must not empty someone's pockets.
func leave(index: int, keep_items := false) -> void:
	var p := player(index)
	if index <= 1 or p == null:
		return
	var stored := 0 if keep_items else drop_inventory(p)
	p.fishing.stop()
	p.close_build()
	p.rover.park(p)  # so the others keep the rover; with no room it waits with them
	GameClock.clear_speed_override(index)  # not stand(): that also sets the speed index, which would end a pause
	var install: String = _installs.get(index, "")
	if install.is_empty():
		_left[index] = p.to_save()
	else:
		_away[install] = p.to_save()
	_remove(p)
	main.hud.show_message("%s left" % p.colonist_name if keep_items else "%s left (%d items put in storage)" % [p.colonist_name, stored])
	left.emit(index)


## Client: the host's run has a player this side does not, as colonist `preset` called `display_name`.
func mirror_join(index: int, preset: String, display_name: String) -> Player:
	GameSession.set_character(index, preset)
	GameSession.set_character_name(index, display_name)
	_spawn(index, {})
	return player(index)


## Client: that player is gone from the host's run, which keeps what they had.
func mirror_leave(index: int) -> void:
	var p := player(index)
	if p == null:
		return
	_remove(p)
	main.hud.show_message("%s left" % p.colonist_name)
	left.emit(index)


## Takes `p` out of the run and frees their slot.
func _remove(p: Player) -> void:
	var index := p.player_index
	if p.buddy != null:
		p.buddy.queue_free()
	main.hud.remove_player(p)
	main.views.remove_player(p)
	p.remove_from_group("players")
	p.queue_free()
	_unbind(index)
	remotes.erase(index)
	_installs.erase(index)
	waiting.erase(index)
	_leave_held.erase(index)
	_sync_camera()
	_resume_if_reconnected()


## The players who left, as JSON-safe data: player index (as text, a JSON key) -> Player.to_save().
func left_to_save() -> Dictionary:
	var out := {}
	for index: int in _left:
		out[str(index)] = _left[index]
	return out


## Puts back the players who left, as `left_to_save` described them.
func left_from_save(d: Dictionary) -> void:
	_left.clear()
	for key: String in d:
		_left[int(key)] = d[key]


## `save` as it goes to a file: the colonist of a player on another machine waits for them in `away_players`
## instead of standing in `players`, so whoever loads the file plays on alone until they are back.
func park_remotes(save: Dictionary) -> Dictionary:
	var here: Array[Dictionary] = []
	var away := _away.duplicate()
	for p in players():
		var install: String = _installs.get(p.player_index, "")
		if install.is_empty():
			here.append(p.to_save())
		else:
			away[install] = p.to_save()
	save["players"] = here
	save["away_players"] = away
	return save


## Puts back the players on other machines who left, as `park_remotes` wrote them.
func away_from_save(d: Dictionary) -> void:
	_away = d.duplicate()


## Moves `p`'s inventory into the nearest crate, then the next, then the crash pod. Returns the items moved.
func drop_inventory(p: Player) -> int:
	var world: World = main.world
	var here: Array[Vector2i] = [world.cell_of(p.global_position)]
	var stores: Array[Building] = []
	for b in Logistics.build_storages(world, here):
		if b.id == STORE_ID:
			stores.append(b)
	var pod := world.find_building(POD_ID)
	if pod != null:
		stores.append(pod)
	var moved := 0
	for b in stores:
		moved += p.inventory.transfer_all_to(b.storage)
	return moved


## The walkable, empty cell nearest `near` (not `near` itself, nor one in `taken`) within SPAWN_CELLS, or `near`
## when there is none.
static func spawn_cell(world: World, near: Vector2i, taken: Array[Vector2i] = []) -> Vector2i:
	var reach := int(SPAWN_CELLS)
	var best := near
	var best_d := INF
	for dy in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var d := Vector2(dx, dy).length()
			var c := near + Vector2i(dx, dy)
			if d == 0.0 or d > SPAWN_CELLS or d >= best_d or taken.has(c):
				continue
			if world.gen.in_bounds(c) and world.gen.is_walkable(c) and world.building_at(c) == null:
				best = c
				best_d = d
	return best


func show_toast(device: String) -> void:
	toast_device = device
	_toast_left = TOAST_SECONDS


func hide_toast() -> void:
	toast_device = ""
	_toast_left = 0.0


## True while the join toast is up.
func toast_showing() -> bool:
	return _toast_left > 0.0 and toast_device != ""


## How far the leave button of player `index` is held, 0..1.
func leave_progress(index: int) -> float:
	return clampf(float(_leave_held.get(index, 0.0)) / LEAVE_HOLD, 0.0, 1.0)


func _input(event: InputEvent) -> void:
	if picker_index != 0:
		if _picker_input(event):
			get_viewport().set_input_as_handled()
		return
	if GameSession.menu_open or GameSession.typing or not InputSetup.is_wake(event):
		return
	if get_viewport().gui_get_focus_owner() != null:  # Enter or A belongs to a focused panel button
		return
	var dawn_card := main.get_node_or_null("DawnCard") as DawnCard
	if dawn_card != null and dawn_card.is_open():  # any key closes the card, so Enter or A joins nobody
		return
	var device := InputSetup.device_of(event)
	if device == "" or owner_of(device) != 0 or local_index() == 0:
		return
	if device == InputSetup.KEYS_RIGHT:  # joins from the pause menu only, so a stray arrow press adds nobody
		return
	if InputSetup.is_join_press(event):
		get_viewport().set_input_as_handled()
		join(device)
	else:
		show_toast(device)


## The joining device steers the colonist choice: left/right, use to join, cancel to back out.
func _picker_input(event: InputEvent) -> bool:
	if not (devices.get(picker_index, []) as Array).has(InputSetup.device_of(event)):
		return false
	var prefix := "p%d_" % picker_index
	if event is InputEventJoypadMotion:
		return overlay.picker_stick(event as InputEventJoypadMotion)
	if event.is_action_pressed(prefix + "left"):
		overlay.picker_step(-1)
	elif event.is_action_pressed(prefix + "right"):
		overlay.picker_step(1)
	elif event.is_action_pressed(prefix + "use"):
		finish_join(overlay.picker_choice())
	elif event.is_action_pressed(prefix + "cancel"):
		cancel_join()
	else:
		return false
	return true


func _process(delta: float) -> void:
	_toast_left = maxf(_toast_left - delta, 0.0)
	if local_index() == 0:
		hide_toast()
	for p in players():
		var index := p.player_index
		var is_online := p.world != null and p.world.requests != null  # a client's seat is the host's to clear
		if index > 1 and not is_online and not GameSession.menu_open and Input.is_action_pressed("p%d_%s" % [index, InputSetup.LEAVE]):
			var held: float = _leave_held.get(index, 0.0)
			_leave_held[index] = held + delta
			if held + delta >= LEAVE_HOLD:
				leave(index)
		else:
			_leave_held.erase(index)


## Pulls the player the camera can no longer fit back towards the others, so nobody walks off screen.
func _physics_process(delta: float) -> void:
	var cam: CameraRig = main.camera if main != null else null
	if cam == null or not is_instance_valid(cam.far_player) or GameSession.menu_open or GameClock.is_paused():
		return
	var far := cam.far_player
	var step := (cam.leash_target(far) - far.global_position) * (1.0 - exp(-NUDGE_RATE * delta))
	if step.length() > 0.01:
		far.move_and_collide(step)


func _on_joy_connection_changed(id: int, connected: bool) -> void:
	var pad := InputSetup.pad_device(id)
	if connected:
		if not pads.has(id):
			pads.append(id)
		for index: int in waiting.keys():  # the first player waiting for a pad gets this one
			_bind_also(index, pad)
			waiting.erase(index)
			_resume_if_reconnected()
			return
		if owner_of(pad) != 0:
			return
		if local_index() != 0:
			show_toast(pad)
		elif not same_screen and not _has_pad(1):
			_bind_also(1, pad)
		return
	pads.erase(id)
	if toast_device == pad:
		hide_toast()
	var holder := owner_of(pad)
	if holder == 0:
		return
	if holder == picker_index:
		cancel_join()
		return
	var rest: Array[String] = []
	for device: String in devices[holder]:
		if device != pad:
			rest.append(device)
	_bind(holder, rest)
	InputSetup.release_player(holder)  # a stick held as the pad went must not keep walking
	waiting[holder] = true
	var menu: PauseMenu = main.pause_menu
	if not menu.is_open:
		menu.open()
		_paused_for_pad = true


## Closes the pause menu a disconnect opened, once nobody is waiting for a pad any more.
func _resume_if_reconnected() -> void:
	if not waiting.is_empty() or not _paused_for_pad:
		return
	_paused_for_pad = false
	var menu: PauseMenu = main.pause_menu
	if menu.is_open:
		menu.close()


func _bind(index: int, list: Array[String]) -> void:
	devices[index] = list
	InputSetup.bind_player(index, list)


## Gives player `index` `device` on top of what they hold.
func _bind_also(index: int, device: String) -> void:
	var kept: Array[String] = []
	kept.assign(devices.get(index, []))
	kept.append(device)
	_bind(index, kept)


func _has_pad(index: int) -> bool:
	return (devices.get(index, []) as Array).any(func(device: String) -> bool: return device.begins_with(InputSetup.PAD_PREFIX))


func _unbind(index: int) -> void:
	devices.erase(index)
	var none: Array[String] = []
	InputSetup.bind_player(index, none)
	InputSetup.release_player(index)


func _sync_camera() -> void:
	var cam: CameraRig = main.camera if main != null else null
	if cam != null:
		cam.players = screen_players()
		if cam.far_player != null and not cam.players.has(cam.far_player):
			cam.far_player = null


## The preset this slot shows first: its own default, or the next one nobody in the run wears.
func _first_free_preset(index: int) -> String:
	var taken: Array[String] = []
	for p in players():
		taken.append(String(GameSession.character_for(p.player_index).id))
	var own := String(GameSession.character_for(index).id)
	var start := 0
	for i in Characters.PRESETS.size():
		if Characters.PRESETS[i].id == own:
			start = i
	for i in Characters.PRESETS.size():
		var id := String(Characters.PRESETS[(start + i) % Characters.PRESETS.size()].id)
		if not taken.has(id):
			return id
	return String(Characters.PRESETS[0].id)


func _spawn_new(index: int, preset: String) -> void:
	GameSession.set_character(index, preset)
	GameSession.set_character_name(index, "")  # the preset's first name
	_spawn(index, {})


## Brings the colonist kept under `key` in `kept` (`_left` or `_away`) back into slot `index`.
func _respawn(index: int, kept: Dictionary, key: Variant) -> void:
	var saved: Dictionary = kept[key]
	kept.erase(key)
	GameSession.set_character(index, str(saved.get("character", GameSession.character_for(index).id)))  # a loaded run has not set it
	_spawn(index, saved)


func _spawn(index: int, saved: Dictionary) -> void:
	var c := GameSession.character_for(index)
	var p: Player = main.spawn_player(index, c.suit, c.accent)
	p.remote = remotes.has(index)
	if not saved.is_empty():
		p.from_save(saved)
	var host := player(1)
	if host != null:
		var pod: Building = main.world.find_building(POD_ID) if p.remote and saved.is_empty() else null
		var near: Vector2i = pod.cell if pod != null else main.world.cell_of(host.global_position)
		var taken: Array[Vector2i] = []
		for other in players():
			if other != p:
				taken.append(main.world.cell_of(other.global_position))
		p.global_position = main.world.center_of(spawn_cell(main.world, near, taken))
	_sync_camera()
	if main.camera != null:
		(main.camera as CameraRig).snap_to_target()
	main.hud.show_message("%s joined" % p.colonist_name)
	joined.emit(p)
