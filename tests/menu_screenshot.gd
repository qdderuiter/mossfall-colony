extends Node
## Saves a screenshot of a menu screen. Needs a display (not --headless):
##   godot --path . res://tests/menu_screenshot.tscn -- scene=menu out=/tmp/menu.png
## scene: menu | tutorial_offer (SINGLE PLAYER without a played save) | settings | coop | multi (Steam running) | menu_steam (the menu with the Steam plug-in) | friends (the pause menu's invite page) | same_screen | characters | dossier | options | pause | load | loading (the logo, a tip and the planet)
## saves=1 writes two fake saves first (scene=load always does), so the menu shows Continue.

func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	var which: String = args.get("scene", "menu")
	SaveSystem.dir = "user://shot_saves"
	var fake_saves: bool = which == "load" or args.get("saves", "0") == "1"
	if fake_saves:
		_write_fake_saves()
	var path := "res://scenes/menu/main_menu.tscn"
	if which in ["characters", "dossier"]:
		path = "res://scenes/menu/character_select.tscn"
	elif which == "options":
		path = "res://scenes/menu/game_options.tscn"
	var screen: Node
	if which in ["multi", "menu_steam", "friends"]:
		SteamTransport.use(FakeSteam.new())
	if which in ["pause", "friends"]:  # the pause menu over the same backdrop as the main menu
		screen = Control.new()
		screen.add_child(SpaceBackground.new(SpaceBackground.Layout.HERO))
		screen.add_child(PauseMenu.new())
	else:
		screen = load(path).instantiate()
	add_child(screen)
	if which == "loading":
		var cover := Transition.cover(true)
		Transition.place(LoadingPlanet.new(), Transition.PLANET_HEIGHT, cover.get_child(0) as Control)
		add_child(cover)
	for i in 70:
		await get_tree().process_frame
	match which:
		"settings":
			screen._on_settings()
		"tutorial_offer":
			screen.buttons.single.pressed.emit()
		"coop":
			screen._on_coop()
		"multi":
			screen._on_multi()
		"same_screen":
			screen._on_coop()
			screen._multiplayer.screen_button.pressed.emit()
		"characters":
			screen.cards[1].grab_focus()
		"dossier":
			screen.cards[2].grab_focus()
			screen.open_dossier()
		"menu", "menu_steam":
			(screen.buttons.continue if screen.buttons.has("continue") else screen.buttons.single).grab_focus()
		"load":
			screen._on_load()
		"pause":
			screen.get_child(1).open()
		"friends":
			screen.get_child(1).open()
			screen.get_child(1)._show_friends()
	for i in 50:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(args.get("out", "/tmp/menu.png"))
	if fake_saves:
		for slot in range(SaveSystem.AUTOSAVE, SaveSystem.SLOTS + 1):
			SaveSystem.delete(slot)
	get_tree().quit()


func _write_fake_saves() -> void:
	var fakes := [[SaveSystem.AUTOSAVE, 6, 8 * 60 + 5, 31, 4], [1, 4, 14 * 60 + 20, 23, 3]]
	for f: Array in fakes:
		SaveSystem.write(f[0], {"world": {}, "players": [], "summary": {"day": f[1], "minutes": f[2], "buildings": f[3], "settlers": f[4]}})
