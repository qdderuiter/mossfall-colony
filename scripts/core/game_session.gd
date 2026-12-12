class_name GameSession
## Choices made in the menus that the game scene reads when a run starts.

## Chosen character id per player, index 0 is player 1.
static var character_ids: Array[String] = []

## Save data (see SaveSystem) the next run should start from. The menus fill it, `main.gd` consumes and clears it.
static var pending_load: Dictionary = {}

## True while the pause menu is open: the players ignore input and the clock keys are off.
static var menu_open := false


static func set_character(player_index: int, id: String) -> void:
	while character_ids.size() < player_index:
		character_ids.append(Characters.PRESETS[0].id)
	character_ids[player_index - 1] = id


static func character_for(player_index: int) -> Dictionary:
	if player_index - 1 < character_ids.size():
		return Characters.by_id(character_ids[player_index - 1])
	return Characters.PRESETS[(player_index - 1) % Characters.PRESETS.size()]
