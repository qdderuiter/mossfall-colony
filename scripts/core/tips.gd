class_name Tips
## The gentle teacher: short hints for the pause menu, the loading screen and the Tips page. Pure data.
## Row: id, text (names keys as "{action}", see InputSetup.with_keys), icon (the item drawn beside it) and
## needs (the item the colony must have held or made before the tip unlocks, "" for always). All of the
## tips' strings live here.

const PAGE_TITLE := "TIPS"
const OPEN_BUTTON := "ALL TIPS"
const REPLAY_BUTTON := "REPLAY"
const BACK_BUTTON := "BACK"
const BACK_SUBTITLE := "Back to the pause menu"
const LOADING_PREFIX := "Tip: "
const LOCKED_NOTE := "%d more unlock as you find new things"

const SAVE_TIP := "save"  # the id of the tip about quick save and quick load

const TIPS: Array[Dictionary] = [
	{"id": "mine", "needs": "", "icon": "regolith", "text": "Face a rock and hold {use} to mine it."},
	{"id": "build", "needs": "", "icon": "regolith", "text": "Press {build} to build. {prev} and {next} switch groups, {cancel} leaves."},
	{"id": "keep_placing", "needs": "", "icon": "regolith", "text": "After placing, you keep the building in hand, so you can put down several."},
	{"id": "undo", "needs": "", "icon": "regolith", "text": "Placed something wrong? Press {undo} to undo the last build or removal."},
	{"id": "demolish", "needs": "", "icon": "regolith", "text": "Face a building and press {demolish} to remove it. What it cost comes back to you."},
	{"id": "log", "needs": "", "icon": "biomass", "text": "Press {toggle_log} for the colony log: your goals, with a hint under each."},
	{"id": "help", "needs": "", "icon": "biomass", "text": "Forgot a key? Press {toggle_help} for the full list of controls."},
	{"id": "zones", "needs": "", "icon": "water", "text": "Press {toggle_zones} to see veins, springs, fertile and sunny ground."},
	{"id": "map", "needs": "", "icon": "water", "text": "Press {toggle_world_map} to open the world map."},
	{"id": "slow", "needs": "", "icon": "biomass", "text": "Hold {slow} to walk slowly. Wild animals will let you come closer."},
	{"id": "save", "needs": "", "icon": "biomass", "text": "{quick_save} quick saves and {quick_load} quick loads."},
	{"id": "pause", "needs": "", "icon": "biomass", "text": "Press {game_pause} to pause the world and look around at your own pace."},
	{"id": "load", "needs": "iron_ore", "icon": "iron_ore", "text": "Face a machine, press {use} and pick a stack in your bag to load it."},
	{"id": "collect", "needs": "iron_plate", "icon": "iron_plate", "text": "Face a machine and press {use} to collect what it made."},
	{"id": "drill", "needs": "iron_plate", "icon": "iron_ore", "text": "A drill placed on a deposit mines it for you."},
	{"id": "drone_hub", "needs": "iron_plate", "icon": "iron_plate", "text": "Drone hubs haul goods between the buildings in their range."},
	{"id": "quick_stack", "needs": "iron_plate", "icon": "iron_plate", "text": "Press {quick_stack} near crates or silos to put matching items away."},
	{"id": "hotbar", "needs": "iron_plate", "icon": "iron_plate", "text": "{hotbar} picks up a building you placed recently."},
	{"id": "drag_row", "needs": "iron_plate", "icon": "iron_plate", "text": "Hold {use} while moving to place a row of crates, solar panels or lamps."},
	{"id": "stats", "needs": "iron_plate", "icon": "iron_plate", "text": "Press {toggle_stats} to see production and power over time."},
	{"id": "recipes", "needs": "iron_plate", "icon": "iron_plate", "text": "Press {toggle_recipe_book} to look up how things are made."},
	{"id": "night_power", "needs": "iron_plate", "icon": "iron_plate", "text": "Solar panels rest at night. A crystal battery keeps the lights on."},
	{"id": "power_link", "needs": "", "icon": "wood", "text": "\"No power link\"? Run a Power cable from a generator or the crash pod to the machine. 1 wood makes 4."},
	{"id": "wind", "needs": "crystal", "icon": "crystal", "text": "Wind turbines turn day and night, and work even better in a dust storm."},
	{"id": "storm", "needs": "crystal", "icon": "crystal", "text": "Storms dim solar power. Watch the forecast and fill your batteries first.",
		"harmless_text": "Dust storms slow nothing here. The forecast still tells you when one is coming."},
	{"id": "garden", "needs": "biomass", "icon": "moss_berry_seed", "text": "Wild plants give seeds. Plant them in a garden plot with {use}."},
	{"id": "fishing", "needs": "fishing_rod", "icon": "fishing_rod", "text": "At the shore, tap {use} to cast, or hold {fish} and let go to cast further."},
	{"id": "scanner", "needs": "scanner", "icon": "scanner", "text": "Press {scan} to send a scanner pulse. Press {scan_ore} to choose one ore for it to point to."},
	{"id": "settlers", "needs": "glass", "icon": "glass", "text": "A habitat with food in its pantry welcomes settlers in the morning."},
	{"id": "sleep", "needs": "glass", "icon": "glass", "text": "At night, press {use} twice at a habitat with a free bed to sleep until dawn."},
]


## The tips the colony can see; `seen` is World.seen_items. The save tip is left out where the run `can_save` not
## (the tutorial).
static func unlocked(seen: Dictionary, can_save := true) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for tip in TIPS:
		if tip.id == SAVE_TIP and not can_save:
			continue
		if tip.needs == "" or seen.has(tip.needs):
			out.append(tip)
	return out


static func random(seen: Dictionary, can_save := true) -> Dictionary:
	return unlocked(seen, can_save).pick_random()


## The tip's text with player 1's keys; `harmless_text` replaces it when storms slow nothing (Creative).
static func text_of(tip: Dictionary) -> String:
	var text: String = tip.text
	if not Weather.storm_slows():
		text = tip.get("harmless_text", text)
	return InputSetup.with_keys(text)
