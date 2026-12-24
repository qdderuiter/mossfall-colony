class_name SteamTransport
extends NetTransport
## A connection between Steam friends (#603): the host opens an invite-only lobby, an invited friend enters it and then
## connects to the host through Valve's network, so nobody opens a router port. The GodotSteam plug-in is optional
## (tools/install_godotsteam.py) and only reached by name, so the game also loads and plays without it.
## Steam answers on a thread of its own while the game loads, so `allow_silence` has nothing to do here.

const APP_ID := 480  # Valve's shared test app, until the game has an id of its own
const PLUGIN := "Steam"
const PEER_CLASS := "SteamMultiplayerPeer"
## Every developer's test lobbies share app 480, so ours carry a mark.
const GAME_KEY := "game"
const GAME_NAME := "mossfall-colony"
const CONNECT_SECONDS := 20.0  # Valve's peer never reports a connection that fails to open
const HANG_UP_SECONDS := 2.0  # time for a last message to arrive and the other side to leave by itself
# Values of Steam's own enums; the names are only there when the plug-in is.
const INIT_OK := 0
const RESULT_OK := 1
const LOBBY_PRIVATE := 0  # only invited friends can enter
const ENTERED := 1
const REAL_FRIENDS := 4  # not blocked, requested or ignored ones
const OFFLINE := 0

const NOT_RUNNING := "Steam is not running"
const NO_LOBBY := "Steam could not open a lobby"
const GONE := "That Steam game is no longer open"
const OTHER_GAME := "That invite is for another game"

## The plug-in once Steam has answered, null without. Tests put a stand-in here.
static var api: Object
static var sockets := Sockets.new()  # tests replace it
## The lobby of an invite the player accepted in Steam, until the Multiplayer panel takes it; 0 when there is none.
static var accepted_invite := 0

var host_name := ""  # client: the host's Steam name
var _lobby := 0


func _init() -> void:
	super(sockets.make())


## Is the plug-in part of this build? Does not start Steam.
static func installed() -> bool:
	return api != null or (Engine.has_singleton(PLUGIN) and ClassDB.class_exists(PEER_CLASS))


## Connects to the Steam client if it is there; safe to call again. False without the plug-in or without Steam.
static func start() -> bool:
	if api != null:
		return true
	if not installed():
		return false
	var steam := Engine.get_singleton(PLUGIN)
	var answer: Dictionary = steam.call("steamInitEx", APP_ID, true)  # true: it delivers its own callbacks every frame
	if int(answer.status) != INIT_OK:
		return false
	use(steam)
	return true


## Takes `steam`, which is ready, as the plug-in.
static func use(steam: Object) -> void:
	api = steam
	api.connect("join_requested", func(lobby: int, _friend: int) -> void: accepted_invite = lobby)


## The player's friends who are online, by name: [{id, name}].
static func friends_online() -> Array[Dictionary]:
	var friends: Array[Dictionary] = []
	for i: int in int(api.call("getFriendCount", REAL_FRIENDS)):
		var id := int(api.call("getFriendByIndex", i, REAL_FRIENDS))
		if int(api.call("getFriendPersonaState", id)) != OFFLINE:
			friends.append({"id": id, "name": str(api.call("getFriendPersonaName", id))})
	friends.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.name).naturalnocasecmp_to(str(b.name)) < 0)
	return friends


## Host: opens a lobby for `members` people, itself included, and waits for them. Returns "" or what went wrong.
func host(members: int) -> String:
	api.call("createLobby", LOBBY_PRIVATE, members)
	var created: Array = await Signal(api, "lobby_created")  # [result, lobby id]
	if int(created[0]) != RESULT_OK:
		return NO_LOBBY
	_lobby = int(created[1])
	api.call("setLobbyData", _lobby, GAME_KEY, GAME_NAME)
	return "" if sockets.listen(peer) == OK else NO_LOBBY


## Client: enters `lobby` and starts connecting to its host. Returns "" or what went wrong.
func enter(lobby: int) -> String:
	api.call("joinLobby", lobby)
	var entered: Array = await Signal(api, "lobby_joined")  # [lobby id, permissions, locked, response]
	while int(entered[0]) != lobby:  # the answer to an earlier, cancelled try
		entered = await Signal(api, "lobby_joined")
	if int(entered[3]) != ENTERED:
		return GONE
	_lobby = lobby
	if str(api.call("getLobbyData", lobby, GAME_KEY)) != GAME_NAME:
		return OTHER_GAME
	# To the host only: the peer's own connect_to_lobby() would also connect the clients to each other.
	var owner := int(api.call("getLobbyOwner", lobby))
	host_name = str(api.call("getFriendPersonaName", owner))
	if sockets.reach(peer, owner) != OK:
		return GONE
	_after(CONNECT_SECONDS, _give_up)
	return ""


## Host: sends `friend` (a Steam id) an invite. False when Steam did not take it.
func invite(friend: int) -> bool:
	return bool(api.call("inviteUserToLobby", _lobby, friend))


## The other side hangs up once it has read the message. Closing the host right after disconnect_peer() would drop it.
func disconnect_after_sending(id: int) -> void:
	_after(HANG_UP_SECONDS, peer.disconnect_peer.bind(id))


func release() -> void:
	peer.close()
	if _lobby != 0:
		api.call("leaveLobby", _lobby)
		_lobby = 0


func _give_up() -> void:
	if peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTING:
		peer.close()  # the engine then reports a failed connection


func _after(seconds: float, action: Callable) -> void:
	(Engine.get_main_loop() as SceneTree).create_timer(seconds).timeout.connect(action)


## The plug-in's MultiplayerPeer, called by name because its class is not always there.
class Sockets:
	func make() -> MultiplayerPeer:
		return ClassDB.instantiate(PEER_CLASS)

	func listen(peer: MultiplayerPeer) -> Error:
		return peer.call("create_host")

	func reach(peer: MultiplayerPeer, host_id: int) -> Error:
		return peer.call("create_client", host_id)
