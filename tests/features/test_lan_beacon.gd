extends "res://tests/test_base.gd"
## Finding games on the local network (#600). Everything stays on 127.0.0.1 and on free ports.

const LOOPBACK := "127.0.0.1"
const LIST_MS := 2000  # a host must be listed this soon
const INTERVAL_SLACK_MS := 500  # frames on a busy machine are late
const WAIT_MS := 10000
const FRAME_WAIT_MS := 5  # --fixed-fps does not pace headless frames; see test_net_session.gd


## A listener on a clock the test sets, and packets handed to it without a network.
class ClockedBeacon extends LanBeacon:
	var now_ms := 0

	func _now() -> int:
		return now_ms


func run() -> bool:
	await _test_host_is_listed()
	_test_expiry_and_bad_packets()
	_test_other_version()
	return true


func _test_host_is_listed() -> void:
	var listener := _listener()
	var main := await _fresh_run()
	var session := NetSession.of(get_tree())
	session.beacon.port = listener.bound_port()
	var started := Time.get_ticks_msec()
	var err := session.host_run(main, 0, LOOPBACK)
	await _until(func() -> bool: return not listener.games().is_empty())
	var listed_ms := Time.get_ticks_msec() - started
	var found := listener.games()
	var game: Dictionary = found[0] if found.size() == 1 else {}
	var expected := {"name": main.coop.player(1).colonist_name, "version": GameVersion.text(), "protocol": NetSession.PROTOCOL,
		"save_version": World.SAVE_VERSION, "players": 1, "limit": Coop.MAX_PLAYERS, "port": session.bound_port() if err == OK else 0,
		"address": LOOPBACK, "joinable": true}
	var wrong := expected.keys().filter(func(key: String) -> bool: return game.get(key) != expected[key])
	var heard: Array[int] = [int(game.get("seen_ms", 0))]
	await _until(func() -> bool:
		var seen := int(listener.games()[0].seen_ms) if not listener.games().is_empty() else 0
		if seen > heard[-1]:
			heard.append(seen)
		return heard.size() == 3)
	var gaps: Array[int] = []
	for i in range(1, heard.size()):
		gaps.append(heard[i] - heard[i - 1])
	var on_time := gaps.size() == 2 and gaps.all(func(gap: int) -> bool:
		return absi(gap - LanBeacon.INTERVAL_MS) <= INTERVAL_SLACK_MS)
	check(err == OK and wrong.is_empty() and listed_ms <= LIST_MS and on_time,
		"a host is listed in %d ms with name, version, protocol, save version, players, limit and port, then every second (wrong: %s, gaps: %s ms)" % [listed_ms, wrong, gaps])
	session.close()
	session.beacon.port = LanBeacon.PORT
	listener.free()
	main.queue_free()
	await get_tree().process_frame


func _test_expiry_and_bad_packets() -> void:
	var listener := _clocked_listener()
	var oversized := _beacon({"port": 2, "padding": "x".repeat(LanBeacon.MAX_PACKET_BYTES)})
	var bad: Array[PackedByteArray] = [PackedByteArray(), "not json".to_utf8_buffer(), "[1, 2]".to_utf8_buffer(),
		"{}".to_utf8_buffer(), _beacon({"port": "47522"}), _beacon({"port": 0}), _beacon({"players": -1}),
		_beacon({"name": 7}), oversized]
	for packet in bad:
		listener._receive(packet, LOOPBACK)
	var ignored := listener.games().is_empty()
	listener._receive(_beacon({}), LOOPBACK)
	listener.now_ms = 3000
	listener._receive(_beacon({}), LOOPBACK)  # a later beacon starts the 5 s again
	listener.now_ms = 7999
	var kept := listener.games().size()
	listener.now_ms = 8000
	check(ignored and kept == 1 and listener.games().is_empty(),
		"malformed and oversized packets are ignored, and an entry disappears 5 s after its last beacon")
	listener.free()


func _test_other_version() -> void:
	var listener := _clocked_listener()
	listener._receive(_beacon({"version": "v0.0.0"}), LOOPBACK)
	var found := listener.games()
	check(found.size() == 1 and not found[0].joinable and found[0].version == "v0.0.0",
		"a game with another version is listed with its version and marked as not joinable")
	listener.free()


## A beacon packet like this game's own, with `changes` over it.
func _beacon(changes: Dictionary) -> PackedByteArray:
	var info := NetSession.of(get_tree()).local_info()
	info.merge({"name": "Nova Reyes", "players": 1, "limit": Coop.MAX_PLAYERS, "port": NetSession.DEFAULT_PORT})
	info.merge(changes, true)
	return JSON.stringify(info).to_utf8_buffer()


func _clocked_listener() -> ClockedBeacon:
	var listener := ClockedBeacon.new()
	add_child(listener)
	return listener


## A real listener on a free loopback port.
func _listener() -> LanBeacon:
	var listener := LanBeacon.new()
	add_child(listener)
	listener.port = 0
	var err := listener.listen(LOOPBACK)
	if err != OK:
		check(false, "the listener could not open a port (error %d)" % err)
	return listener


## Runs frames until `done` or WAIT_MS of real time have passed.
func _until(done: Callable) -> void:
	var deadline := Time.get_ticks_msec() + WAIT_MS
	while not done.call() and Time.get_ticks_msec() < deadline:
		OS.delay_msec(FRAME_WAIT_MS)
		await get_tree().process_frame
