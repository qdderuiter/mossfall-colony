extends "res://tests/test_base.gd"
## Colony name, flag emblem/colour picker, save persistence and banner prop (#245).


func run() -> bool:
	await _test_validation_and_suggestions()
	await _test_save_slots_and_legacy()
	await _test_banner_and_menus()
	return true


func _test_validation_and_suggestions() -> void:
	print("Colony identity: validation & suggestions (#245)")
	check(ColonyIdentity.EMBLEMS.size() == 12, "12 flag emblems are defined")
	check(ColonyIdentity.PALETTES.size() == 6, "6 flag colour pairs are defined")
	check(not ColonyIdentity.is_valid_name(""), "empty name is invalid")
	check(not ColonyIdentity.is_valid_name("   "), "whitespace-only name is invalid")
	check(ColonyIdentity.is_valid_name("A"), "1-character name is valid")
	check(ColonyIdentity.is_valid_name("12345678901234567890"), "20-character name is valid")
	check(not ColonyIdentity.is_valid_name("123456789012345678901"), "21-character name is invalid")
	check(ColonyIdentity.sanitize_name("   ") == ColonyIdentity.DEFAULT_NAME, "sanitize_name falls back to default on empty")
	check(ColonyIdentity.sanitize_name("  12345678901234567890123  ").length() == ColonyIdentity.MAX_NAME_LEN,
		"sanitize_name trims and caps to 20 characters")
	var s0 := ColonyIdentity.suggest_name(0)
	var s3 := ColonyIdentity.suggest_name(3)
	check(s0 == ColonyIdentity.NAMES[0] and s3 == ColonyIdentity.NAMES[3]
		and ColonyIdentity.suggest_name(ColonyIdentity.NAMES.size() + 3) == s3
		and ColonyIdentity.suggest_name(-1) == ColonyIdentity.NAMES[ColonyIdentity.NAMES.size() - 1],
		"name suggestions are deterministic by index and wrap cleanly")


func _test_save_slots_and_legacy() -> void:
	print("Colony identity: save/load round trip & legacy (#245)")
	_clear_test_saves()
	GameSession.reset_colony_identity()
	var main := await _fresh_run()
	var world: World = main.world
	world.set_colony_identity("Solstice Vale", 5, 3)
	var snap := world.snapshot()
	check(snap.get("colony_name") == "Solstice Vale"
		and int((snap.get("colony_flag", {}) as Dictionary).get("emblem", -1)) == 5
		and int((snap.get("colony_flag", {}) as Dictionary).get("palette", -1)) == 3,
		"world snapshot stores colony name and flag")
	check(SaveSystem.write(1, main.save_data()) == OK, "save slot 1 writes colony identity")
	var info := SaveSystem.summary(1)
	check(info.get("colony_name") == "Solstice Vale"
		and int(info.get("colony_emblem", -1)) == 5
		and int(info.get("colony_palette", -1)) == 3,
		"save slot summary exposes colony name and flag")

	# Round-trip restore into world.
	world.set_colony_identity("Other", 0, 0)
	var loaded := SaveSystem.read(1)
	world.restore(loaded.world)
	check(world.colony_name == "Solstice Vale" and world.colony_emblem == 5 and world.colony_palette == 3,
		"world restore brings back saved colony name and flag")

	# Legacy save without colony_name / colony_flag gets default name and flag.
	var legacy_world: Dictionary = loaded.world.duplicate(true)
	legacy_world.erase("colony_name")
	legacy_world.erase("colony_flag")
	world.restore(legacy_world)
	check(world.colony_name == ColonyIdentity.DEFAULT_NAME and world.colony_emblem == 0 and world.colony_palette == 0,
		"old saves without colony name or flag get defaults")

	var legacy_save := {"world": {"seed": 42}, "players": [], "summary": {"day": 2, "minutes": 600, "buildings": 1, "settlers": 0}}
	SaveSystem.write(2, legacy_save)
	var legacy_info := SaveSystem.summary(2)
	check(legacy_info.get("colony_name") == ColonyIdentity.DEFAULT_NAME
		and int(legacy_info.get("colony_emblem", -1)) == 0
		and int(legacy_info.get("colony_palette", -1)) == 0,
		"legacy save slot summary shows default colony name and flag")

	main.queue_free()
	await get_tree().process_frame
	_clear_test_saves()
	GameSession.reset_colony_identity()


func _test_banner_and_menus() -> void:
	print("Colony identity: banner prop & menus (#245)")
	GameSession.reset_colony_identity()
	var sel: Control = load("res://scenes/menu/character_select.tscn").instantiate()
	add_child(sel)
	await get_tree().process_frame
	sel.colony_name_input.text = "Red Mesa"
	sel._on_colony_next_emblem()
	sel._on_colony_next_palette()
	sel._on_colony_dice()
	check(sel.colony_name_input.text == ColonyIdentity.suggest_name(1), "new game dice cycles deterministic name suggestions")
	sel.colony_name_input.text = "Amber Ridge"
	GameSession.set_colony_identity(sel.colony_name_input.text, sel._colony_emblem, sel._colony_palette)
	check(GameSession.colony_name == "Amber Ridge" and GameSession.colony_emblem == 1 and GameSession.colony_palette == 1,
		"character select updates GameSession colony identity")
	sel.queue_free()
	await get_tree().process_frame

	var main := await _fresh_run()
	var world: World = main.world
	var views: StopgapViews = main.views
	var pod := world.find_building("crash_pod")
	var banner := views.find_child("ColonyBanner", false, false) as Node3D
	check(pod != null and banner != null, "colony banner appears next to the crash pod")
	var cloth := banner.find_child("FlagCloth", false, false) as MeshInstance3D if banner != null else null
	check(cloth != null and cloth.material_override is StandardMaterial3D
		and (cloth.material_override as StandardMaterial3D).albedo_texture != null,
		"colony banner renders flag texture")
	var tex_before: Texture2D = (cloth.material_override as StandardMaterial3D).albedo_texture if cloth != null else null
	var pm: PauseMenu = main.pause_menu
	pm.open()
	pm._show_colony_editor()
	pm._colony_edit_name.text = "Cobalt Creek"
	pm._colony_edit_emblem = 4
	pm._colony_edit_palette = 2
	world.set_colony_identity(pm._colony_edit_name.text, pm._colony_edit_emblem, pm._colony_edit_palette)
	var tex_after: Texture2D = (cloth.material_override as StandardMaterial3D).albedo_texture if cloth != null else null
	check(world.colony_name == "Cobalt Creek" and world.colony_emblem == 4 and world.colony_palette == 2
		and tex_after != null and tex_after != tex_before,
		"updating colony identity refreshes the banner texture")
	pm.close()
	main.queue_free()
	await get_tree().process_frame
	GameSession.reset_colony_identity()
