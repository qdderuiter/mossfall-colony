class_name Characters
## Preset colonists to pick from on the character select screen. Each role has two perks, which apply to the
## player who picked it and are read from the saved character id (see Player.perk).

## Colonist model (suit, visor, accent slots are tinted per preset; see ModelLoader) and its clips.
const MODEL := "res://assets/models/characters/colonist.glb"
const ANIMATIONS: Array[String] = ["idle", "walk", "mine"]
const CARRY_ANIMATIONS: Array[String] = ["idle_pick", "walk_pick"]  # the player's, with the pick in both hands
const MAX_NAME_LEN := 12  # max length for custom colonist and settler names (#478)


## Trims whitespace and caps length to MAX_NAME_LEN; returns `fallback` if empty (#478).
static func sanitize_name(raw: String, fallback: String) -> String:
	var clean := raw.strip_edges().left(MAX_NAME_LEN)
	return clean if clean != "" else fallback

const PRESETS: Array[Dictionary] = [
	{
		"id": "nova", "name": "Nova Reyes", "role": "Geologist",
		"bio": "Reads rock like a map.\nFirst out to the iron fields.",
		"off_duty": "Labels pebbles. Every single one.",
		"suit": Color(0.95, 0.92, 0.85), "accent": Color(0.25, 0.75, 0.85),
		"perks": [
			{"id": "ore_sense", "name": "Ore sense", "value": 1.2,
				"short": "mines 20% faster", "text": "Mines rock and ore 20% faster. Trees and plants take the usual time."},
			{"id": "long_sweep", "name": "Long sweep", "value": 10.0,
				"short": "scans 10 cells further", "text": "The scanner reaches 10 cells further: 40, or 55 with a focus lens."},
		],
	},
	{
		"id": "kael", "name": "Kael Okoro", "role": "Engineer",
		"bio": "Can build a drill out of a\ncrashed lander. Usually does.",
		"off_duty": "Takes the radio apart to see why it works.",
		"suit": Color(0.93, 0.55, 0.22), "accent": Color(1.0, 0.85, 0.35),
		"perks": [
			{"id": "field_tune", "name": "Field tune", "value": 1.25,
				"short": "machines run 25% faster", "text": "A machine, drill or pump Kael stands beside runs 25% faster, unless a settler is already tending it."},
			{"id": "long_reach", "name": "Long reach", "value": 11.0,
				"short": "builds 11 cells away", "text": "Places and removes buildings up to 11 cells away instead of 8."},
		],
	},
	{
		"id": "mira", "name": "Mira Lindqvist", "role": "Botanist",
		"bio": "Talks to the jungle.\nSometimes it talks back.",
		"off_duty": "Sings to the seedlings after dark.",
		"suit": Color(0.42, 0.68, 0.4), "accent": Color(0.75, 1.0, 0.45),
		"perks": [
			{"id": "green_hands", "name": "Green hands", "value": 1.0,
				"short": "+1 per wild or garden pick", "text": "Picking a wild plant or harvesting a garden bed by hand gives 1 extra of each crop."},
			{"id": "seed_saver", "name": "Seed saver", "value": 1.0,
				"short": "trees always leave saplings", "text": "A felled tree always drops a sapling. Others get one only 40% of the time."},
		],
	},
	{
		"id": "juno", "name": "Juno Tak", "role": "Pilot",
		"bio": "Flew the lander down.\nMostly in one piece.",
		"off_duty": "Times every walk to the crash pod. Beats it.",
		"suit": Color(0.62, 0.2, 0.26), "accent": Color(0.78, 0.55, 1.0),
		"perks": [
			{"id": "light_step", "name": "Light step", "value": 1.1,
				"short": "walks 10% faster", "text": "Walks 10% faster, on top of any boots."},
			{"id": "hotshot", "name": "Hotshot", "value": 1.25,
				"short": "drives 25% faster", "text": "Drives the rover 25% faster."},
		],
	},
]


static func by_id(id: String) -> Dictionary:
	for c in PRESETS:
		if c.id == id:
			return c
	return PRESETS[0]


## The value of `perk_id` for the character `character_id`, `fallback` when that character does not have it.
static func perk(character_id: String, perk_id: String, fallback: float) -> float:
	for row: Dictionary in by_id(character_id).perks:
		if row.id == perk_id:
			return row.value
	return fallback


## Names of settlers who arrive later: original first names, picked in a fixed order per seed.
const SETTLER_NAMES: Array[String] = [
	"Ilya", "Tamsin", "Orrin", "Bexley", "Sorrel", "Dov", "Maren", "Quill", "Anouk", "Teo", "Lark", "Wren",
	"Fenna", "Joss", "Calla", "Rhys", "Odile", "Pip", "Nell", "Hale", "Yara", "Corin", "Sasha", "Bram",
]
const SETTLER_NAME_STEP := 5  # coprime with the 24 names, so no name repeats before all are used

## Name order is persistent. The step of five gives four different silhouettes per four arrivals.
const SETTLER_SPECIES: Array[String] = ["elf", "dwarf", "orc", "minotaur"]

## Legacy suit colours and accents remain part of the save and UI.
const SETTLER_TINTS: Array[Dictionary] = [
	{"suit": Color(0.55, 0.72, 0.86), "accent": Color(0.95, 0.80, 0.35)},
	{"suit": Color(0.86, 0.62, 0.70), "accent": Color(0.40, 0.80, 0.62)},
	{"suit": Color(0.78, 0.74, 0.48), "accent": Color(0.30, 0.55, 0.85)},
	{"suit": Color(0.60, 0.50, 0.78), "accent": Color(0.98, 0.70, 0.40)},
	{"suit": Color(0.50, 0.75, 0.60), "accent": Color(0.90, 0.45, 0.40)},
	{"suit": Color(0.88, 0.72, 0.52), "accent": Color(0.45, 0.70, 0.90)},
	{"suit": Color(0.70, 0.78, 0.78), "accent": Color(0.85, 0.55, 0.75)},
	{"suit": Color(0.82, 0.55, 0.45), "accent": Color(0.65, 0.88, 0.50)},
]


## Both visitors and residents already save their name. Unknown older names get a stable fallback.
static func settler_model(settler_name: String) -> String:
	var index := SETTLER_NAMES.find(settler_name)
	if index < 0:
		index = settler_name.hash()
	return "res://assets/models/characters/%s.glb" % SETTLER_SPECIES[index % SETTLER_SPECIES.size()]
