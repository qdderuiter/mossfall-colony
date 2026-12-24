extends "res://tests/features/test_net_session.gd"
## Steam invites (#603) with a stand-in for Steam: the lobby, the join and the menus are the game's own, the sockets are
## not Valve's. Two real accounts are a manual check.


func _run_tests() -> bool:
	print("Steam invites (#603)")
	var real_sockets := SteamTransport.sockets
	var real_api := SteamTransport.api
	SteamTransport.api = null
	await _test_without_steam()
	await _test_menu_choice()
	await _test_steam_invite()
	await _test_steam_refusals()
	await _test_steam_silence()
	SteamTransport.sockets = real_sockets
	SteamTransport.api = real_api
	SteamTransport.accepted_invite = 0
	GameSession.host_on_steam = false
	return true


## Without the plug-in or Steam: Multiplayer says so and hosts nothing, and hosting by address still works. test_net_session and
## test_lan_beacon cover the join and the network list, which run without Steam too.
func _test_without_steam() -> void:
	if SteamTransport.start():
		print("  skip  Steam is running on this computer, so the game without it can't be checked")
		SteamTransport.api = null
		return
	await get_tree().process_frame  # the session node can't join the root while the runner is being set up
	var panel := MultiplayerPanel.new(true)
	add_child(panel)
	var offered := not (panel.host_new_button.disabled and panel.host_saved_button.disabled)
	panel.queue_free()
	var main := await _fresh_run()
	var session := NetSession.of(get_tree())
	var problem: String = await session.host_steam(main)
	main._open_to_network(0, LOOPBACK)
	check(not offered and problem == SteamTransport.NOT_RUNNING and session.bound_port() > 0 and session.steam_host() == null,
		"without Steam, Multiplayer offers no hosting, and a run still opens to the network (%s)" % [[offered, problem]])
	await _end_run(main)


## Co-op or Multiplayer on the main menu decides who a hosted colony is for; there is no switch on the panel.
func _test_menu_choice() -> void:
	_use_fake_steam()
	var menu: Control = load("res://scenes/menu/main_menu.tscn").instantiate()
	add_child(menu)
	await _frames_pass()
	var hosts_on_steam: Array[bool] = []
	var lists_network: Array[bool] = []
	for choice: String in ["coop", "multi", "coop"]:
		menu.buttons[choice].pressed.emit()
		await _frames_pass()
		hosts_on_steam.append(GameSession.host_on_steam and not menu._multiplayer.host_new_button.disabled)
		lists_network.append(_button_named(menu, "JOIN BY ADDRESS") != null)
		menu._close_panel()
		await _frames_pass()
	menu.free()
	check(hosts_on_steam == ([false, true, false] as Array[bool]) and lists_network == ([true, false, true] as Array[bool]),
		"Co-op hosts for the network and Multiplayer for Steam friends (%s, %s)" % [hosts_on_steam, lists_network])


## The whole way: open, invite from the pause menu, accept, join, leave.
func _test_steam_invite() -> void:
	var steam := _use_fake_steam()
	var main := await _fresh_run()
	var coop: Coop = main.coop
	var session := NetSession.of(get_tree())
	await main._open_to_steam()
	var toast: String = main.hud.message_toast()
	check(session.steam_host() != null and steam.lobby_type == SteamTransport.LOBBY_PRIVATE and toast.contains("Invite friends"),
		"a run hosted for Steam friends opens an invite-only lobby and says where to invite (%s)" % toast)

	main.pause_menu.open()
	_button_named(main.pause_menu, PauseMenu.INVITE_TEXT).pressed.emit()
	var listed: Array = FakeSteam.FRIENDS.values().filter(func(who: String) -> bool: return _button_named(main.pause_menu, who) != null)
	var bo := _button_named(main.pause_menu, "Bo")
	bo.pressed.emit()
	check(listed == ["Mira", "Bo"] and steam.invited == ([602] as Array[int]) and bo.tag == PauseMenu.INVITED_TAG,
		"the pause menu lists the friends who are online and invites the one picked (%s, %s)" % [listed, steam.invited])
	main.pause_menu.close()

	var joined: Array[bool] = []  # was the client's colonist there when it joined?
	var guest := _stub_client(main)
	guest.joined.connect(func() -> void:
		joined.append(coop.player(2) != null)
		guest.close())
	steam.join_requested.emit(FakeSteam.LOBBY, FakeSteam.HOST_ID)
	guest.join_steam(SteamTransport.accepted_invite)
	await _until(func() -> bool: return not joined.is_empty() and coop.player(2) == null)
	check(joined == ([true] as Array[bool]) and guest.loaded and steam.members == 1,
		"a friend who accepts the invite joins as player 2, and leaving also leaves the lobby (%d left)" % steam.members)
	_free_stub_client(guest)
	await _end_run(main)
	check(steam.members == 0 and session.steam_host() == null, "the lobby closes with the run")


## Every reason a player reads, and that a try cancelled before Steam answered leaves nothing open.
func _test_steam_refusals() -> void:
	var steam := _use_fake_steam()
	var main := await _fresh_run()
	var session := NetSession.of(get_tree())
	steam.lobby_works = false
	var no_lobby: String = await session.host_steam(main)
	steam.lobby_works = true
	session.host_steam(main)
	session.close()  # before the lobby is there
	await _frames_pass()
	var dropped := steam.members == 0 and session.steam_host() == null
	check(no_lobby == SteamTransport.NO_LOBBY and dropped, "a lobby that fails or opens after the host stopped leaves nothing open (%s, %d in it)"
		% [no_lobby, steam.members])

	await session.host_steam(main)
	var told: Array[String] = []
	var guest := _stub_client(main)
	guest.closed.connect(func(reason: String) -> void: told.append(reason))
	await guest.join_steam(FakeSteam.LOBBY + 1)
	steam.lobby_data[SteamTransport.GAME_KEY] = "another game"
	await guest.join_steam(FakeSteam.LOBBY)
	steam.lobby_data[SteamTransport.GAME_KEY] = SteamTransport.GAME_NAME
	guest.info_changes = {"protocol": 0}
	guest.join_steam(FakeSteam.LOBBY)
	await _until(func() -> bool: return told.size() == 3)
	var expected: Array[String] = [SteamTransport.GONE, SteamTransport.OTHER_GAME, NetSession.CHECKS.protocol % [NetSession.PROTOCOL, 0]]
	check(told == expected and not guest.loaded and steam.members == 1,
		"a closed lobby, another game's lobby and a refusal by the host each tell the friend why (%s)" % [told])
	_free_stub_client(guest)
	await _end_run(main)


## Valve's peer stays "connecting" for ever when the host can't be reached, so the transport has to give up. Here the
## host takes the connection and never answers.
func _test_steam_silence() -> void:
	var steam := _use_fake_steam()
	var sockets := SteamTransport.sockets as FakeSteam.LoopbackSockets
	var mute := TCPServer.new()
	mute.listen(sockets.port, LOOPBACK)
	sockets.handshake_seconds = SteamTransport.CONNECT_SECONDS * 10.0  # so the socket does not give up first
	steam.members = 1
	steam.lobby_data[SteamTransport.GAME_KEY] = SteamTransport.GAME_NAME
	var told: Array[String] = []
	var guest := _stub_client(null)
	guest.closed.connect(func(reason: String) -> void: told.append(reason))
	guest.join_steam(FakeSteam.LOBBY)
	await _until(func() -> bool: return not told.is_empty())
	check(told == (["No answer from Host Ada"] as Array[String]) and steam.members == 1,
		"a host Steam can't reach ends the join with a reason instead of waiting for ever (%s)" % [told])
	_free_stub_client(guest)
	mute.stop()


func _use_fake_steam() -> FakeSteam:
	var steam := FakeSteam.new()
	var sockets := FakeSteam.LoopbackSockets.new()
	sockets.port = _free_tcp_port()
	SteamTransport.sockets = sockets
	SteamTransport.use(steam)
	return steam


func _button_named(menu: Node, text: String) -> NeonButton:
	for button: Button in menu.find_children("*", "Button", true, false):
		if button is NeonButton and button.text == text:
			return button
	return null


func _frames_pass() -> void:
	for frame in 5:  # Steam's stand-in answers one frame later
		await get_tree().process_frame
