class_name FakeSteam
extends RefCounted
## Stands in for the GodotSteam plug-in (#603): one lobby in memory, and WebSocket peers on loopback for Valve's network.
## Host and client share it, as they share Steam. Answers come a frame later, as Steam's do.

signal lobby_created(result: int, lobby: int)
signal lobby_joined(lobby: int, permissions: int, locked: bool, response: int)
signal join_requested(lobby: int, friend: int)

const LOBBY := 7001
const HOST_ID := 501
const FAILED := 2
const FRIENDS := {601: "Mira", 602: "Bo", 603: "Ann"}
const AWAY := 603  # the friend who is offline

var lobby_works := true
var lobby_type := -1
var lobby_data := {}
var members := 0
var invited: Array[int] = []


func createLobby(type: int, _max_members: int) -> void:
	lobby_type = type
	members += 1 if lobby_works else 0
	lobby_created.emit.call_deferred(SteamTransport.RESULT_OK if lobby_works else FAILED, LOBBY if lobby_works else 0)


func joinLobby(lobby: int) -> void:
	var there := lobby == LOBBY and members > 0
	members += 1 if there else 0
	lobby_joined.emit.call_deferred(lobby, 0, false, SteamTransport.ENTERED if there else FAILED)


func leaveLobby(_lobby: int) -> void:
	members -= 1


func setLobbyData(_lobby: int, key: String, value: String) -> void:
	lobby_data[key] = value


func getLobbyData(_lobby: int, key: String) -> String:
	return lobby_data.get(key, "")


func getLobbyOwner(_lobby: int) -> int:
	return HOST_ID


func inviteUserToLobby(_lobby: int, friend: int) -> bool:
	invited.append(friend)
	return true


func getFriendCount(_flags: int) -> int:
	return FRIENDS.size()


func getFriendByIndex(index: int, _flags: int) -> int:
	return FRIENDS.keys()[index]


func getFriendPersonaState(friend: int) -> int:
	return SteamTransport.OFFLINE if friend == AWAY else 1


func getFriendPersonaName(id: int) -> String:
	return "Host Ada" if id == HOST_ID else str(FRIENDS[id])


## WebSocket peers on loopback for Valve's network.
class LoopbackSockets extends SteamTransport.Sockets:
	const LOOPBACK := "127.0.0.1"
	const BUFFER_BYTES := 1 << 20  # a run does not fit the default 64 kB

	var port := 0
	var handshake_seconds := 3.0  # the engine's own default

	func make() -> MultiplayerPeer:
		var socket := WebSocketMultiplayerPeer.new()
		socket.inbound_buffer_size = BUFFER_BYTES
		socket.outbound_buffer_size = BUFFER_BYTES
		socket.handshake_timeout = handshake_seconds
		return socket

	func listen(peer: MultiplayerPeer) -> Error:
		return (peer as WebSocketMultiplayerPeer).create_server(port, LOOPBACK)

	func reach(peer: MultiplayerPeer, _host_id: int) -> Error:
		return (peer as WebSocketMultiplayerPeer).create_client("ws://%s:%d" % [LOOPBACK, port])
