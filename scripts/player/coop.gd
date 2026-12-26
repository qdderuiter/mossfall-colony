class_name Coop
extends Node
## Who is in the run: the devices of the player at this screen, a gamepad that drops out included, and the seats of
## players on other machines (see NetSession), who take a seat without a device. Player state stays on each Player;
## this node binds devices and keeps what a player on another machine had when they left.

signal joined(p: Player)
signal left(index: int)

const MAX_PLAYERS := 4  # in one run
const SPAWN_CELLS := 3.0  # a new player appears within this many cells of the pod, a returning one of player 1
const POD_ID := "crash_pod"

var main: Node  # main.gd: world, hud, views, camera, pause_menu, spawn_player
var overlay: CoopOverlay
var devices := {}  # player index -> Array[String] of InputSetup device ids
var pads: Array[int] = []  # connected gamepads, as far as this node has heard
var remotes := {}  # player index -> network peer id, for players on another machine
var waiting := {}  # player index -> true while their gamepad is gone (the reconnect banner shows)
var _installs := {}  # player index -> install id of the player on another machine (see GameSettings.install_id)
var _away := {}  # install id -> Player.to_save() of a player on another machine who left: theirs, whoever sits there next
var _paused_for_pad := false  # the pause menu was opened because a gamepad dropped out


## Wires the run in: player 1 gets the keyboard and a gamepad (see `_starting_pad`).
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


## The lowest player slot nobody holds, 0 when the run is full.
func free_index() -> int:
	for index in range(1, MAX_PLAYERS + 1):
		if player(index) == null:
			return index
	return 0


## Gives a player who entered the run (start, save, test) their devices: the keyboard and a gamepad for player 1, none
## for any other slot. A client's own colonist reads player 1's bindings (see Player.controls_index).
func adopt(p: Player) -> void:
	if devices.has(p.player_index):
		return
	var wanted: Array[String] = []
	if p.player_index == 1:
		wanted.append(InputSetup.KEYS_LEFT)
		var pad := _starting_pad()
		if pad != "":
			wanted.append(pad)
	_bind(p.player_index, wanted)


## The gamepad player 1 starts with, "" for none: gamepad 0, else the first one there is.
func _starting_pad() -> String:
	if pads.is_empty():
		return ""
	return InputSetup.pad_device(0 if pads.has(0) else pads[0])


## Seats network peer `id` in the next free slot: as the colonist their `install` left with, else as a colonist nobody
## wears. Returns the slot, or 0 when the run is full.
func join_remote(id: int, install := "") -> int:
	var index := free_index()
	if index == 0:
		return 0
	remotes[index] = id
	_installs[index] = install
	var none: Array[String] = []
	_bind(index, none)
	if _away.has(install):
		_respawn(index, install)
	else:
		_spawn_new(index, _first_free_preset(index))
	return index


## The slot network peer `id` sits in, 0 when it has none.
func remote_index(id: int) -> int:
	for index: int in remotes:
		if remotes[index] == id:
			return index
	return 0


## The player on another machine in slot `index` leaves. Their colonist waits under their install with all they carry:
## a dropped connection must not empty someone's pockets. Player 1 hosts the run.
func leave(index: int) -> void:
	var p := player(index)
	if index <= 1 or p == null:
		return
	p.fishing.stop()
	p.close_build()
	p.rover.park(p)  # so the others keep the rover; with no room it waits with them
	GameClock.clear_speed_override(index)  # not stand(): that also sets the speed index, which would end a pause
	var install: String = _installs.get(index, "")
	if not install.is_empty():
		_away[install] = p.to_save()
	_remove(p)
	main.hud.show_message("%s left" % p.colonist_name)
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
	main.views.remove_player(p)
	p.remove_from_group("players")
	p.queue_free()
	_unbind(index)
	remotes.erase(index)
	_installs.erase(index)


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


func _on_joy_connection_changed(id: int, connected: bool) -> void:
	var pad := InputSetup.pad_device(id)
	if connected:
		if not pads.has(id):
			pads.append(id)
		for index: int in waiting.keys():  # the player waiting for a pad gets this one
			_bind_also(index, pad)
			waiting.erase(index)
			_resume_if_reconnected()
			return
		if not _has_pad(1):
			_bind_also(1, pad)
		return
	pads.erase(id)
	var holder := owner_of(pad)
	if holder == 0:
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


## Brings the colonist who left with `install` back into slot `index`.
func _respawn(index: int, install: String) -> void:
	var saved: Dictionary = _away[install]
	_away.erase(install)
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
	if main.camera != null:
		(main.camera as CameraRig).snap_to_target()
	main.hud.show_message("%s joined" % p.colonist_name)
	joined.emit(p)
