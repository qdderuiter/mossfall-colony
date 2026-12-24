class_name SnapshotShape
## What a join snapshot must hold before a client loads it. The load (main.gd, World.restore and the `from_save`
## functions) reads these fields without a default, so one that is missing would stop it halfway. Add a field here
## when a reader starts to need it. Values are not judged, only their kind.

const NUMBER := &"number"
const TEXT := &"text"
const FLAG := &"flag"

const CELL := [NUMBER, NUMBER]
const TIMED_CELL := [NUMBER, NUMBER, NUMBER]  # x, y and a hit count, a time or a salt
const SLOT := {"id": TEXT, "count": NUMBER}  # an inventory slot, null when empty
const SETTLER := {"name": TEXT, "suit": TEXT, "accent": TEXT}

## A Dictionary lists keys ("key?" may be absent), [shape] is a list of any length, a longer Array is one row
## with at least those columns, {} and [] accept any Dictionary and any Array.
const SAVE := {
	"world": {
		"seed": NUMBER,
		"gen_version?": NUMBER,
		"rules?": {},
		"buildings?": [{"id": TEXT, "cell": CELL, "rot": NUMBER, "storage?": [SLOT],
			"drawn?": [{"cell": CELL, "item": TEXT, "count": NUMBER}], "partner?": [NUMBER]}],
		"colony?": {"settlers?": [{"name": TEXT, "suit": TEXT, "accent": TEXT, "home": CELL, "hungry": FLAG,
			"cargo?": {}, "route?": [NUMBER, NUMBER, NUMBER, NUMBER]}], "visitor?": SETTLER, "festival?": {},
			"milestones?": {"stage?": NUMBER, "arrivals_owed?": NUMBER}, "wish_rewards?": {}},
		"drone_cargo?": [[NUMBER, NUMBER, NUMBER, TEXT, NUMBER]],
		"deposits?": [TIMED_CELL],
		"pickups?": [{"item": TEXT, "x": NUMBER, "y": NUMBER}],
		"prospected?": [[NUMBER, NUMBER, TEXT]],
		"drilled?": [[NUMBER, NUMBER, NUMBER]],
		"seen_items?": [TEXT],
		"first_built?": {},
		"caught_fish?": [TEXT],
		"weather?": {"seen?": {}, "dialog_seen?": [], "meteors?": [[NUMBER, NUMBER, TEXT, NUMBER, NUMBER]], "craters?": [TIMED_CELL], "comet_reward?": NUMBER,
			"sky_drops?": [[NUMBER, NUMBER, TEXT, NUMBER, NUMBER]], "sky_fallen?": {}},
		"forage?": [TIMED_CELL],
		"finds?": [CELL],
		"poi?": {"seen?": [CELL], "opened?": [CELL]},
		"forestry?": {"trees?": [[NUMBER, NUMBER, TEXT, NUMBER]], "saplings?": [TIMED_CELL], "stumps?": [TIMED_CELL]},
		"fauna?": [{"home?": CELL}],
		"roads?": [CELL],
		"vents?": {"seen?": [CELL]},
		"trucks?": [{"home": CELL, "away": CELL, "x": NUMBER, "y": NUMBER, "facing": CELL, "target": NUMBER, "parked": FLAG,
			"wait": NUMBER, "cargo": [SLOT]}],
		"daily?": {"tasks?": [{"day": NUMBER, "id": TEXT, "count": NUMBER, "progress": NUMBER, "claimed": FLAG}]},
		"letters?": {}, "trade?": {},
		"goals?": {},
		"stats?": {},
	},
	"players?": [{"facing?": CELL, "gear?": {}, "rover?": {}, "inventory?": [SLOT], "recent_buildings?": [TEXT],
		"buddy?": {"hold?": CELL, "bag?": [SLOT]}}],
	"left_players?": {},
	"seat?": NUMBER,
	"seats?": [NUMBER],
}


## True when `value` has everything `shape` asks for.
static func fits(value: Variant, shape: Variant) -> bool:
	if shape is Dictionary:
		return (value == null and shape == SLOT) or (value is Dictionary and _fits_keys(value, shape))
	if shape is Array:
		return value is Array and _fits_list(value, shape)
	match shape:
		NUMBER:
			return value is int or value is float
		TEXT:
			return value is String or value is StringName
		FLAG:
			return value is bool
	return false


static func _fits_keys(value: Dictionary, shape: Dictionary) -> bool:
	for key: String in shape:
		var field := key.trim_suffix("?")
		if not value.has(field):
			if field == key:
				return false
		elif not fits(value[field], shape[key]):
			return false
	return true


static func _fits_list(value: Array, shape: Array) -> bool:
	if shape.is_empty():
		return true
	if shape.size() == 1:
		return value.all(func(entry: Variant) -> bool: return fits(entry, shape[0]))
	if value.size() < shape.size():
		return false
	for i in shape.size():
		if not fits(value[i], shape[i]):
			return false
	return true
