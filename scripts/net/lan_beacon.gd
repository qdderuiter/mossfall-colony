class_name LanBeacon
extends Node
## Finding games on the local network (#600, docs/plan-online-coop.md): a host broadcasts a small JSON packet over UDP
## once a second, a listener keeps the games it has heard from lately. A node is used for one of the two. Anything on
## the network can send to the port, so a packet is checked before it is listed.

const BROADCAST := "255.255.255.255"
const PORT := 47523  # UDP, next to NetSession.DEFAULT_PORT
const INTERVAL_MS := 1000
const EXPIRY_MS := 5000  # how long a game stays listed after its last beacon
const MAX_PACKET_BYTES := 512  # a beacon is about 150 bytes
const TEXT_KEYS: Array[String] = ["name", "version"]
const NUMBER_KEYS: Array[String] = ["protocol", "format", "save_version", "players", "limit", "port"]
const MAX_GAME_PORT := 65535

var port := PORT  # where beacons are sent to and listened for; tests use a free one
var _udp: PacketPeerUDP  # null when neither announcing nor listening
var _info: Callable  # host: returns what the next beacon says; not valid on a listener
var _last_sent_ms := 0
var _games := {}  # listener: "address:port" -> the game as `games` returns it


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # a paused host is still there


## Host: sends `info()` (the TEXT_KEYS and NUMBER_KEYS) to `address` now and every INTERVAL_MS, until `stop`.
func announce(info: Callable, address := BROADCAST) -> void:
	stop()
	_udp = PacketPeerUDP.new()
	_udp.set_broadcast_enabled(true)
	_udp.set_dest_address(address, port)
	_info = info
	_send()


## Listener: collects beacons until `stop`. Fails when another program on this computer already listens.
func listen(bind_ip := "*") -> Error:
	stop()
	var udp := PacketPeerUDP.new()
	var err := udp.bind(port, bind_ip)
	if err == OK:
		_udp = udp
	return err


func stop() -> void:
	if _udp != null:
		_udp.close()
		_udp = null
	_info = Callable()
	_games.clear()


## Listener: the port it is bound to, for when `port` is 0.
func bound_port() -> int:
	return _udp.get_local_port()


## Listener: the games heard from in the last EXPIRY_MS. Each has the beacon's keys, `address` and `joinable`.
func games() -> Array[Dictionary]:
	var alive: Array[Dictionary] = []
	for key: String in _games.keys():
		if _now() - int(_games[key].seen_ms) >= EXPIRY_MS:
			_games.erase(key)
		else:
			alive.append(_games[key])
	return alive


func _process(_delta: float) -> void:
	if _udp == null:
		return
	if _info.is_valid():
		if _now() - _last_sent_ms >= INTERVAL_MS:
			_send()
		return
	while _udp.get_available_packet_count() > 0:
		var packet := _udp.get_packet()
		_receive(packet, _udp.get_packet_ip())


func _send() -> void:
	_last_sent_ms = _now()
	_udp.put_packet(JSON.stringify(_info.call()).to_utf8_buffer())  # no network now: the next one may get through


func _receive(packet: PackedByteArray, address: String) -> void:
	var game := _parse(packet)
	if game.is_empty():
		return
	game.address = address
	# The same check the host makes on a client that connects, over the keys a beacon has.
	game.joinable = NetSession.mismatch(NetSession.of(get_tree()).local_info(), game) == ""
	game.seen_ms = _now()
	_games["%s:%d" % [address, game.port]] = game


## The game a beacon describes, or {} when the packet is too big or not a beacon.
func _parse(packet: PackedByteArray) -> Dictionary:
	if packet.size() > MAX_PACKET_BYTES:
		return {}
	var json := JSON.new()  # parse_string would log an error for every stray packet
	if json.parse(packet.get_string_from_utf8()) != OK or not json.data is Dictionary:
		return {}
	var data: Dictionary = json.data
	var game := {}
	for key in TEXT_KEYS:
		if not data.get(key) is String:
			return {}
		game[key] = data[key]
	for key in NUMBER_KEYS:
		var number: Variant = data.get(key)
		if not number is float or not is_finite(number) or number < 0:  # JSON numbers are all floats
			return {}
		game[key] = int(number)
	if game.port < 1 or game.port > MAX_GAME_PORT:
		return {}
	game.name = Characters.sanitize_name(game.name, "Colonist")
	return game


func _now() -> int:
	return Time.get_ticks_msec()
