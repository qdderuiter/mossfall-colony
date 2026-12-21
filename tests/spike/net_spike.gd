extends Node
## THROWAWAY (#522): host plus client on localhost over ENet. The host builds a colony, starts the client process,
## sends it the save as a join snapshot and then streams state; the client freezes its own Logic layer, sends inputs only,
## and applies what arrives. Both write a JSON report.
##   godot --headless --max-fps 60 --path . res://tests/spike/net_spike.tscn -- role=host out=h.json client_out=c.json size=typical seconds=30 mode=packed

const PORT := 47522
const BEACON_PORT := 47523
const PROTOCOL := 1
const LOAD_TIMEOUT_MS := 60000  # the client blocks for seconds while it loads; the default drops it
const LOOPBACK := "127.0.0.1"
const MOVER_HZ := 20.0
const STATE_HZ := 2.0
const SECTION_HZ := 1.0
const QUANT := 4.0  # quarter px: 256 cells * 64 px * 4 = 65536, so a map coordinate fits a u16
const RESEND_TICKS := 5  # a mover stays in the unreliable stream this many ticks after it last moved
const FULL_EVERY := 20  # ticks between full mover lists
const INTERP := 1.0 / MOVER_HZ
const CLOCKS := ["timer", "progress", "starve_timer", "charge", "left"]  # run on by themselves; not sent as changes
const INPUTS := ["up", "down", "left", "right", "use"]

var args := {"role": "host", "size": "typical", "seconds": "30", "mode": "packed", "speed": "1", "port": str(PORT), "bport": str(BEACON_PORT)}
var main: Node
var world: World
var peer := ENetMultiplayerPeer.new()
var bytes := {}  # what -> payload bytes sent while measuring
var packets := {}
var cost_us := {}
var measuring := false
var client_id := 0
var child := -1
var tick := 0
var report := {}
var _movers: Array = []
var _last := {}  # mover index -> packed value, and when it changed
var _changed_at := {}
var _known := {}  # building cell -> {field: text}
var _sections := {}
var _acc := {"m": 0.0, "s": 0.0, "g": 0.0}
var _proxies: Array[Node2D] = []
var _target := {}
var _seen := {"p1": 0.0, "p2": 0.0}
var _mask := 0
var _press_at := 0
var _delays: Array[float] = []
var _p2_ref := Vector2.ZERO
var _rtts: Array[float] = []
var _t0 := 0
var _load_ms := 0.0
var _finished := false
var _shot_done := false


func _ready() -> void:
	name = "NetSpike"
	for a in OS.get_cmdline_user_args():
		args[a.get_slice("=", 0)] = a.get_slice("=", 1)
	SaveSystem.dir = "user://spike_saves_" + str(args.role)
	multiplayer.peer_disconnected.connect(func(id: int) -> void: _note_line("peer %d disconnected" % id))
	multiplayer.server_disconnected.connect(func() -> void: _note_line("server disconnected"))
	get_tree().create_timer(float(args.seconds) + 45.0).timeout.connect(func() -> void:
		_note_line("SPIKE FAIL: watchdog")
		report["watchdog"] = true
		_write()
		_quit(1))
	if args.role == "host":
		await _host()
	else:
		await _client()


# --- Host ---------------------------------------------------------------------

func _host() -> void:
	main = SpikeColony.new_main(self)
	await get_tree().process_frame
	world = main.world
	report["placed"] = SpikeColony.build(main, args.size)
	GameClock.elapsed = GameClock.DAY_LENGTH * (10.0 / 24.0 - GameClock.START_TIME)
	GameClock.sync_day()
	GameClock.set_speed_index(int(args.speed))
	await get_tree().create_timer(8.0).timeout  # drones and settlers are busy before anyone joins
	peer.set_bind_ip(LOOPBACK)
	var err := peer.create_server(int(args.port), 1)
	assert(err == OK, "server port")
	multiplayer.multiplayer_peer = peer
	world.deposit_mined.connect(func(c: Vector2i, _i: String) -> void: _event("deposit_mined", c))
	world.item_picked_up.connect(func(p: Player, i: String, n: int) -> void: _event("picked_up", [p.player_index, i, n]))
	child = OS.create_process(OS.get_executable_path(), _client_cmd())
	var beacon := PacketPeerUDP.new()
	beacon.set_dest_address(LOOPBACK, int(args.bport))
	var info := JSON.stringify({"game": "pcs", "host": "spike", "version": GameVersion.text(), "protocol": PROTOCOL, "format": SaveSystem.FORMAT,
		"players": 1, "max": 2, "port": int(args.port)}).to_utf8_buffer()
	report["beacon_bytes"] = info.size()
	var waited := 0
	while client_id == 0 and waited < 60:
		beacon.put_packet(info)
		await get_tree().create_timer(0.5).timeout
		waited += 1
	if client_id == 0:
		printerr("SPIKE FAIL: nobody joined")
		_quit(1)


func _client_cmd() -> PackedStringArray:
	var cmd: PackedStringArray = ["--path", ".", "--max-fps", "60", "--log-file", str(args.client_out) + ".log"]
	if args.has("shot"):
		cmd.append_array(["--resolution", "1280x720"])
	else:
		cmd.append("--headless")
	cmd.append_array(["res://tests/spike/net_spike.tscn", "--", "role=client", "size=" + str(args.size), "seconds=" + str(args.seconds), "mode=" + str(args.mode),
		"port=" + str(args.port), "bport=" + str(args.bport), "out=" + str(args.client_out)])
	if args.has("shot"):
		cmd.append("shot=" + str(args.shot))
	return cmd


@rpc("any_peer", "call_remote", "reliable")
func hello(version: String, protocol: int, format: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if version != GameVersion.text() or protocol != PROTOCOL or format != SaveSystem.FORMAT:
		peer.disconnect_peer(id)
		return
	peer.get_peer(id).set_timeout(0, LOAD_TIMEOUT_MS, LOAD_TIMEOUT_MS)
	# A remote peer takes the slot local co-op uses: same spawn, no device.
	var c := GameSession.character_for(2)
	var p2: Player = main.spawn_player(2, c.suit, c.accent)
	var none: Array[String] = []
	InputSetup.bind_player(2, none)
	p2.global_position = world.center_of(SpikeColony.mining_spot(world) + Vector2i(2, 0))
	var t := Time.get_ticks_usec()
	var data: Dictionary = main.save_data()
	report["snapshot_build_ms"] = (Time.get_ticks_usec() - t) / 1000.0
	var raw := var_to_bytes(data)
	t = Time.get_ticks_usec()
	var packed := raw.compress(FileAccess.COMPRESSION_ZSTD)
	report["snapshot_compress_ms"] = (Time.get_ticks_usec() - t) / 1000.0
	report["snapshot_json_bytes"] = JSON.stringify(data).to_utf8_buffer().size()
	report["snapshot_raw_bytes"] = raw.size()
	report["snapshot_zstd_bytes"] = packed.size()
	_movers = _mover_list()
	for b: Building in world.buildings.values():
		_known[b.cell] = _fields(b)
	client_id = id
	welcome.rpc_id(id, packed, raw.size(), _movers.size())


@rpc("any_peer", "call_remote", "reliable")
func ready_to_play(load_ms: float) -> void:
	report["client_load_ms"] = load_ms
	_note_line("client ready")
	if args.mode == "sync":  # only now: a synchronizer whose twin does not exist yet on the peer never starts
		_make_proxies(_movers.size())
	await get_tree().create_timer(1.0).timeout
	bytes.clear()
	packets.clear()
	cost_us.clear()
	for s: int in [ENetConnection.HOST_TOTAL_SENT_DATA, ENetConnection.HOST_TOTAL_SENT_PACKETS, ENetConnection.HOST_TOTAL_RECEIVED_DATA, ENetConnection.HOST_TOTAL_RECEIVED_PACKETS]:
		peer.host.pop_statistic(s)
	measuring = true
	_t0 = Time.get_ticks_msec()
	begin.rpc_id(client_id)
	var frames := Engine.get_process_frames()
	await _drive_p1(float(args.seconds))
	measuring = false
	var secs := (Time.get_ticks_msec() - _t0) / 1000.0
	report["seconds"] = secs
	report["fps"] = (Engine.get_process_frames() - frames) / secs
	report["wire_sent_Bps"] = peer.host.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA) / secs
	report["wire_sent_pps"] = peer.host.pop_statistic(ENetConnection.HOST_TOTAL_SENT_PACKETS) / secs
	report["wire_recv_Bps"] = peer.host.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_DATA) / secs
	report["wire_recv_pps"] = peer.host.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_PACKETS) / secs
	report["enet_rtt_ms"] = peer.get_peer(client_id).get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)
	for k: String in bytes:
		report["bytes_per_s." + k] = bytes[k] / secs
		report["msgs_per_s." + k] = packets.get(k, 0) / secs
	for k: String in cost_us:
		report["host_us_per_s." + k] = cost_us[k] / secs
	report["movers"] = {"players": 2, "drones": SpikeColony.drones(world).size(), "settlers": world.colony.settlers.size(), "animals": world.fauna.animals.size(), "total": _movers.size()}
	report["buildings"] = world.buildings.size()
	report["node_count_logic"] = _count(main.get_node("Logic"))
	# Freeze, flush and let the client compare.
	GameClock.set_speed_index(0)
	await get_tree().create_timer(0.3).timeout
	if args.mode == "packed":
		_send_movers(true)
	_send_buildings()
	_send_clock()
	var inv := []
	for i in [1, 2]:
		inv.append((main.get_node("Logic/Objects/Player%d" % i) as Player).inventory.to_save())
	var all := {}
	for b: Building in world.buildings.values():
		all[b.cell] = _fields(b)
	finish.rpc_id(client_id, var_to_bytes({"positions": _positions(), "buildings": all, "inventories": inv, "deposits": world._deposit_changes()}))
	report["p2_inventory_on_host"] = inv[1]


@rpc("any_peer", "call_remote", "reliable")
func done(ok: bool) -> void:
	report["client_ok"] = ok
	if args.has("shot"):
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(str(args.shot) + "_host.png")
	_write()
	await get_tree().create_timer(1.0).timeout
	_quit(0)


## Player 1 walks a square through the normal input actions.
func _drive_p1(seconds: float) -> void:
	var dirs := ["right", "down", "left", "up"]
	for i in int(seconds):
		var a: String = "p1_" + dirs[i % 4]
		Input.action_press(a)
		await get_tree().create_timer(1.0).timeout
		Input.action_release(a)


@rpc("any_peer", "call_remote", "reliable")
func inputs(mask: int) -> void:
	for i in INPUTS.size():
		var a: String = "p2_" + INPUTS[i]
		if mask & (1 << i):
			Input.action_press(a)
		elif Input.is_action_pressed(a):
			Input.action_release(a)


@rpc("any_peer", "call_remote", "unreliable")
func ping(at: int) -> void:
	pong.rpc_id(client_id, at)


func _mover_list() -> Array:
	var out: Array = [main.get_node("Logic/Objects/Player1"), main.get_node("Logic/Objects/Player2")]
	out.append_array(SpikeColony.drones(world))
	out.append_array(world.colony.settlers)
	out.append_array(world.fauna.animals)
	return out


func _at(m: Variant) -> Vector2:
	return world.fauna.position_of(m) if m is Fauna.Animal else (m as Node2D).global_position


## One byte beside the position: facing (8 ways) and what the view needs to pick a clip.
func _flags(m: Variant) -> int:
	if m is Drone:
		return Items.ITEMS.keys().find((m as Drone).cargo_id) + 1 if (m as Drone).cargo > 0 else 0
	if m is Fauna.Animal:
		return ["idle", "grazing", "walk", "curious", "alert", "gallop", "rest"].find((m as Fauna.Animal).state)
	var f: Vector2 = m.facing
	var bits := int(round(f.angle() / (PI / 4.0))) & 7
	if m is Player:
		return bits | (8 if (m as Player).velocity.length() > 1.0 else 0) | (16 if (m as Player).is_swinging() else 0)
	return bits | (8 if (m as Settler).moving else 0) | (16 if (m as Settler).at_home else 0)


func _process(delta: float) -> void:
	if args.role == "client":
		_client_process(delta)
		return
	if client_id == 0 or not measuring:
		return
	for k: String in _acc:
		_acc[k] += delta
	if _acc.m >= 1.0 / MOVER_HZ:
		_acc.m -= 1.0 / MOVER_HZ
		if args.mode == "packed":
			_send_movers(false)
	if args.mode == "sync":
		for i in _movers.size():
			_proxies[i].position = _at(_movers[i])
			_proxies[i].set_meta("f", _flags(_movers[i]))
	if _acc.s >= 1.0 / STATE_HZ:
		_acc.s -= 1.0 / STATE_HZ
		_send_buildings()
		_send_clock()
	if _acc.g >= 1.0 / SECTION_HZ:
		_acc.g -= 1.0 / SECTION_HZ
		_measure_sections()


func _send_movers(all: bool) -> void:
	var t := Time.get_ticks_usec()
	tick += 1
	var buf := StreamPeerBuffer.new()
	buf.put_u32(tick)
	for i in _movers.size():
		var at := _at(_movers[i])
		var v := [clampi(roundi(at.x * QUANT), 0, 65535), clampi(roundi(at.y * QUANT), 0, 65535), _flags(_movers[i])]
		if _last.get(i) != v:
			_last[i] = v
			_changed_at[i] = tick
		if all or tick % FULL_EVERY == 0 or tick - int(_changed_at[i]) < RESEND_TICKS:
			buf.put_u16(i)
			buf.put_u16(v[0])
			buf.put_u16(v[1])
			buf.put_u8(v[2])
	_note_cost("movers", t)
	if all:
		movers_final.rpc_id(client_id, buf.data_array)
	else:
		movers.rpc_id(client_id, buf.data_array)
		_note("movers", buf.data_array.size())


func _fields(b: Building) -> Dictionary:
	var d := b.to_save()
	for k: String in CLOCKS:
		d.erase(k)
	return d


## Sends the fields of each building that changed since the last pass.
func _send_buildings() -> void:
	var t := Time.get_ticks_usec()
	var out := {}
	var whole := 0
	for b: Building in world.buildings.values():
		var now := _fields(b)
		var was: Dictionary = _known.get(b.cell, {})
		var diff := {}
		for k: String in now:
			if not was.has(k) or was[k] != now[k]:
				diff[k] = now[k]
		if not diff.is_empty():
			out[b.cell] = diff
			whole += var_to_bytes(b.to_save()).size()
			_known[b.cell] = now.duplicate(true)
	_note_cost("buildings", t)
	if not out.is_empty():
		var data := var_to_bytes(out)
		buildings.rpc_id(client_id, data)
		_note("buildings", data.size())
		_note("buildings_changed(count)", out.size())
		_note("buildings_whole_records(not sent)", whole)


func _send_clock() -> void:
	var nets := PackedFloat32Array()
	for n: PowerGrid.Net in world.power.nets:
		nets.append_array([n.supply, n.demand, n.stored, n.ratio])
	clock.rpc_id(client_id, GameClock.elapsed, GameClock.speed_index, nets)
	_note("clock_power", var_to_bytes([GameClock.elapsed, GameClock.speed_index, nets]).size())


## Everything else that is saved, once a second: only counted, to see what is worth streaming.
func _measure_sections() -> void:
	var t := Time.get_ticks_usec()
	var snap := {"colony": world.colony.to_save(), "goals": world.goals.to_save(), "stats": world.stats.to_save(), "daily": world.daily.to_save(),
		"letters": world.letters.to_save(), "forage": world.forage.to_save(), "finds": world.finds.to_save(), "forestry": world.forestry.to_save(),
		"seen": world.seen_items.keys(), "prospected": world.prospected.duplicate(), "weather": world.weather_seen.duplicate()}
	for i in [1, 2]:
		snap["inventory%d" % i] = (main.get_node("Logic/Objects/Player%d" % i) as Player).inventory.to_save()
	_note_cost("sections", t)
	for k: String in snap:
		var raw := var_to_bytes(snap[k])
		if _sections.get(k) != raw:
			if _sections.has(k):
				_note("section %s(not sent)" % k, raw.size())
			_sections[k] = raw


func _event(kind: String, data: Variant) -> void:
	if client_id == 0:
		return
	event.rpc_id(client_id, kind, data)
	_note("events", var_to_bytes([kind, data]).size())


func _note(what: String, size: int) -> void:
	if measuring:
		bytes[what] = int(bytes.get(what, 0)) + size
		packets[what] = int(packets.get(what, 0)) + 1


func _note_cost(what: String, since: int) -> void:
	cost_us[what] = int(cost_us.get(what, 0)) + Time.get_ticks_usec() - since


# --- Client -------------------------------------------------------------------

func _client() -> void:
	var listen := PacketPeerUDP.new()
	listen.bind(int(args.bport), LOOPBACK)
	var t := Time.get_ticks_msec()
	while listen.get_available_packet_count() == 0:
		await get_tree().process_frame
		if Time.get_ticks_msec() - t > 30000:
			printerr("SPIKE FAIL: no beacon")
			_quit(1)
			return
	var info: Dictionary = JSON.parse_string(listen.get_packet().get_string_from_utf8())
	report["discovery_ms"] = Time.get_ticks_msec() - t
	report["beacon"] = info
	listen.close()
	peer.create_client(LOOPBACK, int(info.port))
	multiplayer.multiplayer_peer = peer
	await multiplayer.connected_to_server
	_t0 = Time.get_ticks_msec()
	peer.get_peer(1).set_timeout(0, LOAD_TIMEOUT_MS, LOAD_TIMEOUT_MS)
	hello.rpc_id(1, GameVersion.text(), PROTOCOL, SaveSystem.FORMAT)


@rpc("authority", "call_remote", "reliable")
func welcome(packed: PackedByteArray, raw_size: int, mover_count: int) -> void:
	_note_line("welcome")
	report["snapshot_arrived_ms"] = Time.get_ticks_msec() - _t0
	var t := Time.get_ticks_msec()
	var data: Dictionary = bytes_to_var(packed.decompress(raw_size, FileAccess.COMPRESSION_ZSTD))
	GameSession.pending_load = data
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	world = main.world
	(main.get_node("Logic") as Node).process_mode = Node.PROCESS_MODE_DISABLED  # the host simulates; this side only draws
	(main.goals as Node).process_mode = Node.PROCESS_MODE_DISABLED
	(main.stats as Node).process_mode = Node.PROCESS_MODE_DISABLED
	await get_tree().process_frame
	_movers = _mover_list()
	report["movers_match"] = _movers.size() == mover_count
	if args.mode == "sync":
		_make_proxies(_movers.size())
	var cam: CameraRig = main.camera
	cam.player = _movers[1]
	cam.players = [_movers[1] as Player]
	cam.snap_to_target()
	report["load_ms"] = Time.get_ticks_msec() - t
	_p2_ref = _at(_movers[1])
	_note_line("loaded in %d ms" % report.load_ms)
	ready_to_play.rpc_id(1, float(report.load_ms))


@rpc("authority", "call_remote", "reliable")
func begin() -> void:
	measuring = true
	_drive_p2()
	if args.has("shot"):
		await get_tree().create_timer(float(args.seconds) * 0.5).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(str(args.shot) + "_client.png")


## The client's own colonist: right and left steps with pauses first (for the delay), then it mines what is on its left.
func _drive_p2() -> void:
	for i in 4:
		for a in ["right", "left"]:
			await get_tree().create_timer(0.6).timeout
			_p2_ref = (_movers[1] as Node2D).global_position
			_press_at = Time.get_ticks_usec()
			Input.action_press("p1_" + a)  # the client's player uses the client's own first device
			await get_tree().create_timer(0.4).timeout
			Input.action_release("p1_" + a)
	Input.action_press("p1_left")
	await get_tree().create_timer(1.0).timeout
	Input.action_release("p1_left")
	Input.action_press("p1_use")


func _client_process(delta: float) -> void:
	if not measuring or _finished:
		return
	var mask := 0
	for i in INPUTS.size():
		if Input.is_action_pressed("p1_" + INPUTS[i]):
			mask |= 1 << i
	if mask != _mask:
		_mask = mask
		inputs.rpc_id(1, mask)
	if Engine.get_process_frames() % 30 == 0:
		ping.rpc_id(1, Time.get_ticks_usec())
	if args.mode == "sync":
		for i in _proxies.size():
			_target[i] = _proxies[i].position
	for i: int in _target:  # ease over one send interval
		var m: Variant = _movers[i]
		if m is Node2D:
			var to: Vector2 = _target[i]
			var was: Vector2 = m.global_position
			m.global_position = was.lerp(to, clampf(delta / INTERP, 0.0, 1.0))
			if i < 2:
				_seen["p%d" % (i + 1)] += was.distance_to(m.global_position)
	if _press_at > 0 and (_movers[1] as Node2D).global_position.distance_to(_p2_ref) > 1.0:
		_delays.append((Time.get_ticks_usec() - _press_at) / 1000.0)
		_press_at = 0


@rpc("authority", "call_remote", "unreliable")
func pong(at: int) -> void:
	_rtts.append((Time.get_ticks_usec() - at) / 1000.0)


@rpc("authority", "call_remote", "unreliable_ordered", 1)
func movers(data: PackedByteArray) -> void:
	_apply_movers(data)


@rpc("authority", "call_remote", "reliable")
func movers_final(data: PackedByteArray) -> void:
	_apply_movers(data)


func _apply_movers(data: PackedByteArray) -> void:
	var buf := StreamPeerBuffer.new()
	buf.data_array = data
	buf.get_u32()
	while buf.get_available_bytes() >= 7:
		var i := buf.get_u16()
		_target[i] = Vector2(buf.get_u16(), buf.get_u16()) / QUANT
		var f := buf.get_u8()
		var m: Variant = _movers[i]
		if m is Drone:
			(m as Drone).cargo = 1 if f > 0 else 0
			(m as Drone).cargo_id = str(Items.ITEMS.keys()[f - 1]) if f > 0 else ""
		elif m is Settler:
			(m as Settler).facing = Vector2.from_angle((f & 7) * PI / 4.0)
			(m as Settler).moving = f & 8 != 0
			(m as Settler).at_home = f & 16 != 0
		elif m is Player:
			(m as Player).facing = Vector2.from_angle((f & 7) * PI / 4.0)
			(m as Player).velocity = (m as Player).facing * Player.SPEED if f & 8 else Vector2.ZERO


@rpc("authority", "call_remote", "reliable")
func buildings(data: PackedByteArray) -> void:
	var diff: Dictionary = bytes_to_var(data)
	for c: Vector2i in diff:
		var b: Building = world.buildings.get(c)
		if b == null:
			continue
		var full := b.to_save()
		full.merge(diff[c], true)
		b.from_save(full)


@rpc("authority", "call_remote", "unreliable_ordered", 2)
func clock(elapsed: float, speed: int, nets: PackedFloat32Array) -> void:
	var same_speed := speed == GameClock.speed_index
	if not same_speed:
		GameClock.set_speed_index(speed)
	var off := absf(GameClock.elapsed - elapsed) * 1000.0
	if not report.has("clock_catch_up_ms"):
		report["clock_catch_up_ms"] = off  # the host kept running while this side loaded
	elif same_speed:
		report["clock_error_ms_max"] = maxf(report.get("clock_error_ms_max", 0.0), off)
	GameClock.elapsed = elapsed
	report["power_nets"] = nets.size() / 4


@rpc("authority", "call_remote", "reliable")
func event(kind: String, data: Variant) -> void:
	report["events_" + kind] = int(report.get("events_" + kind, 0)) + 1
	if kind == "deposit_mined":
		world.hit_deposit(data)


@rpc("authority", "call_remote", "reliable")
func finish(data: PackedByteArray) -> void:
	var truth: Dictionary = bytes_to_var(data)
	await get_tree().create_timer(0.5).timeout  # the last eased positions land
	_finished = true
	var worst := 0.0
	var mine := _positions()
	for i in mine.size():
		worst = maxf(worst, (mine[i] as Vector2).distance_to(truth.positions[i]))
	report["worst_position_error_px"] = worst
	report["p1_on_host"] = truth.positions[0]
	report["p1_on_client"] = mine[0]
	report["p2_on_host"] = truth.positions[1]
	report["p2_on_client"] = mine[1]
	var same := 0
	for c: Vector2i in truth.buildings:
		if world.buildings.has(c) and var_to_str(_fields(world.buildings[c])) == var_to_str(truth.buildings[c]):
			same += 1
	report["buildings_equal"] = "%d of %d" % [same, truth.buildings.size()]
	report["deposits_equal"] = str(world._deposit_changes()) == str(truth.deposits)
	report["seen_path_px"] = _seen
	report["input_to_motion_ms"] = _delays
	_rtts.sort()
	report["app_rtt_ms_median"] = _rtts[_rtts.size() / 2] if not _rtts.is_empty() else -1.0
	_write()
	done.rpc_id(1, true)
	await get_tree().create_timer(0.5).timeout
	_quit(0)


# --- Shared -------------------------------------------------------------------

func _positions() -> Array:  # the nodes; the animals have no position setter on this side
	return _movers.filter(func(m: Variant) -> bool: return m is Node2D).map(_at)


## One MultiplayerSynchronizer per mover (mode=sync): what "just use the engine's replication" costs.
func _make_proxies(count: int) -> void:
	var root := Node.new()
	root.name = "Proxies"
	add_child(root)
	for i in count:
		var n := Node2D.new()
		n.name = "M%d" % i
		var s := MultiplayerSynchronizer.new()
		s.name = "Sync"
		var cfg := SceneReplicationConfig.new()
		cfg.add_property(^".:position")
		cfg.property_set_replication_mode(^".:position", SceneReplicationConfig.REPLICATION_MODE_ALWAYS)
		s.replication_config = cfg
		s.replication_interval = 1.0 / MOVER_HZ
		n.add_child(s)
		root.add_child(n)
		n.position = _at(_movers[i])
		_proxies.append(n)


func _count(n: Node) -> int:
	var c := 1
	for k in n.get_children():
		c += _count(k)
	return c


func _note_line(text: String) -> void:
	printerr("[%s %d ms] %s" % [args.role, Time.get_ticks_msec(), text])


func _write() -> void:
	report["args"] = args
	var f := FileAccess.open(args.out, FileAccess.WRITE)
	f.store_string(JSON.stringify(report, "  "))
	f.close()


func _quit(code: int) -> void:
	if child > 0 and OS.is_process_running(child):
		OS.kill(child)
	get_tree().quit(code)
