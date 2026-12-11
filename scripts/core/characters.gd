class_name Characters
## Preset colonists to pick from on the character select screen.
## Roles are flavor only for now; they don't change gameplay.

## Colonist model (suit, visor, accent slots are tinted per preset; see ModelLoader) and its clips.
const MODEL := "res://assets/models/characters/colonist.glb"
const ANIMATIONS: Array[String] = ["idle", "walk", "mine"]

const PRESETS: Array[Dictionary] = [
	{
		"id": "nova", "name": "Nova Reyes", "role": "Geologist",
		"bio": "Reads rock like a map.\nFirst out to the iron fields.",
		"suit": Color(0.95, 0.92, 0.85), "accent": Color(0.25, 0.75, 0.85),
	},
	{
		"id": "kael", "name": "Kael Okoro", "role": "Engineer",
		"bio": "Can build a drill out of a\ncrashed lander. Usually does.",
		"suit": Color(0.93, 0.55, 0.22), "accent": Color(1.0, 0.85, 0.35),
	},
	{
		"id": "mira", "name": "Mira Lindqvist", "role": "Botanist",
		"bio": "Talks to the jungle.\nSometimes it talks back.",
		"suit": Color(0.42, 0.68, 0.4), "accent": Color(0.75, 1.0, 0.45),
	},
	{
		"id": "juno", "name": "Juno Tak", "role": "Pilot",
		"bio": "Flew the lander down.\nMostly in one piece.",
		"suit": Color(0.62, 0.2, 0.26), "accent": Color(0.78, 0.55, 1.0),
	},
]


static func by_id(id: String) -> Dictionary:
	for c in PRESETS:
		if c.id == id:
			return c
	return PRESETS[0]
