class_name GameSession
## Choices made in the menus that the game scene reads when a run starts.

## Chosen character id per player, index 0 is player 1.
static var character_ids: Array[String] = []

## Custom display name per player (index 0 is player 1); empty uses the preset's first name (#478).
static var character_names: Array[String] = []

## Colony identity chosen at new game or updated in the pause menu (#245).
static var colony_name: String = ColonyIdentity.DEFAULT_NAME
static var colony_emblem: int = 0
static var colony_palette: int = 0

## Save data (see SaveSystem) the next run should start from. The menus fill it, `main.gd` consumes and clears it.
static var pending_load: Dictionary = {}

## The next run is a new game started from the menus, so it opens with the intro; `main.gd` consumes and clears it.
static var play_intro := false

## Why the last run ended without the player asking, for the title screen to show once; "" mostly.
static var menu_notice := ""

## The next run starts open to another player online (main menu, Co-op or Multiplayer); `main.gd` consumes and clears it.
static var host_online := false

## A run hosted online is for invited Steam friends instead of the network and addresses: the last of
## Multiplayer and Co-op to be opened on the main menu.
static var host_on_steam := false

## The next run seats a second player at this screen (main menu, Co-op, Same screen); `main.gd` consumes and clears it.
static var same_screen := false

## The next run is the tutorial level (see Tutorial); `main.gd` consumes and clears it.
static var tutorial := false

## A join failed after the menu was left, so the title screen opens that panel (see `host_on_steam`) again; consumed there.
static var reopen_multiplayer := false

## True while the pause menu is open: the players ignore input and the clock keys are off.
static var menu_open := false

## True while a text field (e.g. colonist/settler rename) has focus: game hotkeys do nothing (#478).
static var typing := false

## True while the full world map is open: players ignore movement/action keys (#372).
static var map_open := false

## True while photo mode is open (see PhotoMode): whatever sets its own visibility every frame stays out of the picture.
static var photo_open := false

## Active game rules for the next run (see GameRules). Defaults to Standard.
static var rules: Dictionary = GameRules.preset(GameRules.DEFAULT_PRESET)

## World seed chosen on the options screen (0 = random each run).
static var world_seed: int = 0


## What the run being set up is, for the headers of the new-game screens.
static func mode_title() -> String:
	if host_online:
		return "HOST A GAME"
	return "SAME SCREEN" if same_screen else "SINGLE PLAYER"


static func set_rules(raw: Dictionary) -> void:
	rules = GameRules.normalize(raw)


static func apply_preset(preset_id: String) -> void:
	rules = GameRules.preset(preset_id)


static func parse_seed(raw: String) -> int:
	var trimmed := raw.strip_edges()
	if trimmed.is_empty():
		return 0
	if trimmed.is_valid_int():
		return absi(trimmed.to_int())
	return absi(trimmed.hash())


static func set_world_seed(raw: String) -> void:
	world_seed = parse_seed(raw)


static func set_character(player_index: int, id: String) -> void:
	while character_ids.size() < player_index:
		character_ids.append(Characters.PRESETS[0].id)
	character_ids[player_index - 1] = id


static func set_character_name(player_index: int, raw: String) -> void:
	while character_names.size() < player_index:
		character_names.append("")
	var fallback := String(character_for(player_index).name).get_slice(" ", 0)
	character_names[player_index - 1] = Characters.sanitize_name(raw, fallback)


static func name_for(player_index: int) -> String:
	var fallback := String(character_for(player_index).name).get_slice(" ", 0)
	if player_index - 1 < character_names.size() and character_names[player_index - 1] != "":
		return character_names[player_index - 1]
	return fallback


static func character_for(player_index: int) -> Dictionary:
	if player_index - 1 < character_ids.size():
		return Characters.by_id(character_ids[player_index - 1])
	return Characters.PRESETS[(player_index - 1) % Characters.PRESETS.size()]


static func set_colony_identity(p_name: String, p_emblem: int, p_palette: int) -> void:
	var norm := ColonyIdentity.normalize({"name": p_name, "emblem": p_emblem, "palette": p_palette})
	colony_name = str(norm["name"])
	colony_emblem = int(norm["emblem"])
	colony_palette = int(norm["palette"])


static func colony_identity() -> Dictionary:
	return {"name": colony_name, "emblem": colony_emblem, "palette": colony_palette}


static func reset_colony_identity() -> void:
	colony_name = ColonyIdentity.DEFAULT_NAME
	colony_emblem = 0
	colony_palette = 0
