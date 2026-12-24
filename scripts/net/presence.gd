class_name Presence
extends Node
## Online co-op (#599, #841): who is still there. A client that has loaded the run says so twice a second and the host
## answers in kind; each side lets go of one that goes quiet, and a host that closes its game says so. ENet's own
## timeout can't promise the 10 s asked for: it only looks when it resends, and the waits between resends double.
## NetSession owns this node, at the same path on both sides.

const NODE_NAME := "Presence"
const BEAT_MS := 500  # often enough that lost beats don't show: saying WAITING_TEXT takes five lost in a row
const SILENCE_MS := 8000  # a killed client or host is noticed after this; a shorter stall is forgiven
const WAITING_MS := 3000  # a client says it is waiting after this much silence
const WAITING_TEXT := "Waiting for the host"
const HOST_ID := 1

var _beating := false  # client: the host's run is loaded
var _last_beat_ms := 0
var _heard := {}  # host: peer id -> when its last beat came, in ticks (ms)
var _host_heard_ms := 0  # client: when the host's last beat came, or the run finished loading
var _waiting := false  # client: WAITING_TEXT is up
@onready var _session := get_parent() as NetSession


func _init() -> void:
	name = NODE_NAME
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_session.joined.connect(_start_beating)
	multiplayer.peer_disconnected.connect(func(id: int) -> void: _heard.erase(id))


## Forgets the session's peers.
func reset() -> void:
	_beating = false
	_waiting = false
	_heard.clear()


# The engine polls the network before this runs, so after a stall of the host the waiting beats are counted first.
func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if now - _last_beat_ms >= BEAT_MS:
		_last_beat_ms = now
		for id: int in ([HOST_ID] if _beating else _heard.keys()):
			beat.rpc_id(id)
	if _beating:
		_watch_host(now - _host_heard_ms)
	for id: int in _heard.keys():
		if now - int(_heard[id]) >= SILENCE_MS:
			_heard.erase(id)
			(multiplayer as SceneMultiplayer).disconnect_peer(id)  # at once, but it tells nobody
			multiplayer.peer_disconnected.emit(id)  # so the session and the streams let go as for any other drop


## A client counts the host's silence from the end of its load, not through it: a loading client keeps ENet's limit.
func _start_beating() -> void:
	_beating = true
	_host_heard_ms = Time.get_ticks_msec()


## Client: says that the host is quiet, and leaves once it has been quiet too long.
func _watch_host(silent_ms: int) -> void:
	if silent_ms >= SILENCE_MS:
		_session.host_lost()
		return
	var waiting := silent_ms >= WAITING_MS
	if waiting == _waiting:
		return
	_waiting = waiting
	var hud: Node = _session.followed_run().hud
	if waiting:
		hud.call("show_message", WAITING_TEXT, SILENCE_MS / 1000.0)  # up until the host speaks or is given up
	elif hud.call("message_toast") == WAITING_TEXT:
		hud.call("show_message", "", 0.0)


## Still here: client to host, and the host back to each client that has loaded. Unreliable, because the next beat makes
## up for a lost one: a reliable beat queues behind one lost packet, and after a long load ENet can wait over 8 s to
## send that again, which dropped a client that was still there (#842).
@rpc("any_peer", "call_remote", "unreliable")
func beat() -> void:
	var id := multiplayer.get_remote_sender_id()
	if id == HOST_ID:
		_host_heard_ms = Time.get_ticks_msec()
		_session.host_heard()
	elif _session.is_remote_player(id):
		_heard[id] = Time.get_ticks_msec()


## Host to client: the host is closing its game.
@rpc("authority", "call_remote", "reliable")
func ended() -> void:
	_session.host_ended()
