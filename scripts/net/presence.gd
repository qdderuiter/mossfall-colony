class_name Presence
extends Node
## Online co-op (#599): who is still there. A client that has loaded the run says so every second and the host drops
## one that goes quiet; a host that closes its game says so. ENet's own timeout can't promise the 10 s asked for:
## it only looks when it resends, and the waits between resends double.
## NetSession owns this node, at the same path on both sides.

const NODE_NAME := "Presence"
const BEAT_MS := 1000
const SILENCE_MS := 8000  # a killed client is noticed after this; a shorter stall is forgiven

var _beating := false  # client: the host's run is loaded
var _last_beat_ms := 0  # client
var _heard := {}  # host: peer id -> when its last beat came, in ticks (ms)
@onready var _session := get_parent() as NetSession


func _init() -> void:
	name = NODE_NAME
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_session.joined.connect(func() -> void: _beating = true)
	multiplayer.peer_disconnected.connect(func(id: int) -> void: _heard.erase(id))


## Forgets the session's peers.
func reset() -> void:
	_beating = false
	_heard.clear()


# The engine polls the network before this runs, so after a stall of the host the waiting beats are counted first.
func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if _beating and now - _last_beat_ms >= BEAT_MS:
		_last_beat_ms = now
		beat.rpc_id(1)
	for id: int in _heard.keys():
		if now - int(_heard[id]) >= SILENCE_MS:
			_heard.erase(id)
			(multiplayer as SceneMultiplayer).disconnect_peer(id)  # at once, but it tells nobody
			multiplayer.peer_disconnected.emit(id)  # so the session and the streams let go as for any other drop


## Client to host: still here.
@rpc("any_peer", "call_remote", "reliable")
func beat() -> void:
	var id := multiplayer.get_remote_sender_id()
	if _session.is_remote_player(id):
		_heard[id] = Time.get_ticks_msec()


## Host to client: the host is closing its game.
@rpc("authority", "call_remote", "reliable")
func ended() -> void:
	_session.host_ended()
