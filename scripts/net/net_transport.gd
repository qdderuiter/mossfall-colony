class_name NetTransport
extends RefCounted
## How a co-op session reaches the other side: Godot's MultiplayerPeer, plus what each kind of peer does in its own way.
## NetSession only talks to this. The defaults suit a peer that needs nothing special; `Enet` is a direct connection.

var peer: MultiplayerPeer


func _init(connection: MultiplayerPeer) -> void:
	peer = connection


## Keeps the connection to `id` through `ms` of silence. Nothing to do for a peer without a timeout of its own.
func allow_silence(_id: int, _ms: int) -> void:
	pass


## Disconnects `id` once it has what was sent to it. Override it for a peer whose disconnect_peer() drops queued messages.
func disconnect_after_sending(id: int) -> void:
	peer.disconnect_peer(id)


## The session is over and its peer closed: lets go of whatever else the connection holds.
func release() -> void:
	pass


## Host: the UDP port it listens on, 0 when others don't reach it by port.
func bound_port() -> int:
	return 0


## A direct connection by address (UDP).
class Enet extends NetTransport:
	var _enet := ENetMultiplayerPeer.new()

	func _init() -> void:
		super(_enet)

	## Host: opens `port`, 0 for any free one.
	func listen(port: int, max_peers: int, bind_ip: String) -> Error:
		_enet.set_bind_ip(bind_ip)
		return _enet.create_server(port, max_peers)

	## Client: starts connecting.
	func connect_to(address: String, port: int) -> Error:
		return _enet.create_client(address, port)

	func allow_silence(id: int, ms: int) -> void:
		_enet.get_peer(id).set_timeout(0, ms, ms)

	func disconnect_after_sending(id: int) -> void:
		_enet.get_peer(id).peer_disconnect_later()  # disconnect_peer() would drop what is still queued

	func bound_port() -> int:
		return _enet.host.get_local_port()
