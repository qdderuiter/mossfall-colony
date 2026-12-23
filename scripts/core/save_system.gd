class_name SaveSystem
## Reads and writes save slots as JSON files in `user://saves`. Slot 0 is the autosave (also used by
## quick save and quick load), slots 1 to SLOTS are manual. Writes go to a `.tmp` file first and are
## then renamed, so a crash mid-write never breaks a slot. All functions are static.

const SLOTS := 3
const AUTOSAVE := 0
const DIR := "user://saves"
const FORMAT := 1  # version of the save file layout; bump it when a change would break older saves
const MAX_MAP_PINS := 12
const MAX_MAP_PIN_NAME := 20
const MAP_PIN_ICONS: Array[String] = ["marker", "ore", "water", "home", "danger", "star"]
const MONTHS: Array[String] = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
const SECONDS_PER_MINUTE := 60
const PLAYED_SECONDS := 60.0  # a save with less playtime than this counts as never played

## Folder the slots live in. Tests point this at a scratch folder so they never touch real saves.
static var dir := DIR


## File path of a slot (0 = autosave).
static func slot_path(slot: int) -> String:
	if slot == AUTOSAVE:
		return dir.path_join("autosave.json")
	return dir.path_join("slot_%d.json" % slot)


## Writes `data` (world, players, summary) into the slot, adding format, game version and time.
static func write(slot: int, data: Dictionary) -> Error:
	var err := DirAccess.make_dir_recursive_absolute(dir)
	if err != OK:
		return err
	var full := data.duplicate()
	full["format"] = FORMAT
	full["game_version"] = GameVersion.text()
	full["saved_at"] = int(Time.get_unix_time_from_system())
	full["map_pins"] = normalize_map_pins(full.get("map_pins", []))
	var path := slot_path(slot)
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(full))
	file.close()
	return DirAccess.rename_absolute(tmp, path)


## The saved data of a slot, or an empty Dictionary if the slot is empty or the file is damaged.
static func read(slot: int) -> Dictionary:
	var path := slot_path(slot)
	if not FileAccess.file_exists(path):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		return {}
	var data = json.data
	if not data is Dictionary or not data.get("world") is Dictionary:
		return {}
	if not data.has("format"):
		data["format"] = FORMAT  # saves from before the format field was added share layout 1
	var raw_rules: Variant = data.world.get("rules")
	# Saves from before rules were stored have none: normalize({}) is Standard.
	data.world["rules"] = GameRules.normalize(raw_rules if raw_rules is Dictionary else {})
	data["map_pins"] = normalize_map_pins(data.get("map_pins", []))
	return data


## Sanitizes raw saved map pins into JSON-safe entries (`{"cell": [x, y], "name": str, "icon": str}`), capped at MAX_MAP_PINS.
static func normalize_map_pins(raw: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not raw is Array:
		return out
	for entry: Variant in raw:
		if out.size() >= MAX_MAP_PINS:
			break
		if not entry is Dictionary:
			continue
		var d: Dictionary = entry
		var raw_cell: Variant = d.get("cell", null)
		var cx := -1
		var cy := -1
		if raw_cell is Array and (raw_cell as Array).size() >= 2:
			var arr: Array = raw_cell
			cx = int(arr[0])
			cy = int(arr[1])
		elif raw_cell is Vector2i:
			var v: Vector2i = raw_cell
			cx = v.x
			cy = v.y
		else:
			continue
		cx = clampi(cx, 0, WorldGen.MAX_GRID - 1)
		cy = clampi(cy, 0, WorldGen.MAX_GRID - 1)
		var icon := str(d.get("icon", MAP_PIN_ICONS[0]))
		if not icon in MAP_PIN_ICONS:
			icon = MAP_PIN_ICONS[0]
		var pin_name := str(d.get("name", "")).strip_edges().left(MAX_MAP_PIN_NAME)
		if pin_name.is_empty():
			pin_name = "Pin %d" % (out.size() + 1)
		out.append({"cell": [cx, cy], "name": pin_name, "icon": icon})
	return out


## What the slot list shows: {"empty", "text", "saved_at"} plus day, minutes, buildings, settlers and "saved" (date text) when not empty.
static func summary(slot: int) -> Dictionary:
	var data := read(slot)
	if data.is_empty():
		return {"empty": true, "text": "Empty", "saved_at": 0}
	var s: Dictionary = data.get("summary", {})
	var w: Dictionary = data.get("world", {})
	var raw_flag: Variant = w.get("colony_flag", s.get("colony_flag", {}))
	var flag_dict: Dictionary = raw_flag if raw_flag is Dictionary else {}
	var identity := ColonyIdentity.normalize({
		"name": w.get("colony_name", s.get("colony_name", "")),
		"emblem": flag_dict.get("emblem", 0),
		"palette": flag_dict.get("palette", 0),
	})
	var buildings := int(s.get("buildings", 0))
	var settlers := int(s.get("settlers", 0))
	var minutes := int(s.get("minutes", 0))
	var saved_at := int(data.get("saved_at", 0))
	var text := "Day %d, %02d:%02d · %d building%s · %d settler%s · saved %s" % [
		int(s.get("day", 1)), minutes / 60, minutes % 60, buildings, "" if buildings == 1 else "s",
		settlers, "" if settlers == 1 else "s", _time_text(saved_at)]
	return {"empty": false, "text": text, "saved_at": saved_at, "day": int(s.get("day", 1)), "minutes": minutes,
		"buildings": buildings, "settlers": settlers, "saved": _time_text(saved_at),
		"colony_name": str(identity["name"]),
		"colony_emblem": int(identity["emblem"]),
		"colony_palette": int(identity["palette"])}


## The slot saved most recently, or -1 when there are no saves.
static func newest_slot() -> int:
	var best := -1
	var best_time := -1
	for slot in range(AUTOSAVE, SLOTS + 1):
		var info := summary(slot)
		if not info.empty and info.saved_at > best_time:
			best = slot
			best_time = info.saved_at
	return best


static func has_any() -> bool:
	return newest_slot() >= 0


## Unpaused seconds spent in the run of `data` (a `read` result). Saves from before playtime was kept count as played.
static func playtime_of(data: Dictionary) -> float:
	return float(data.get("playtime", PLAYED_SECONDS))


## Is there a save someone really played? A run that was left right after landing is not one.
static func has_played() -> bool:
	for slot in range(AUTOSAVE, SLOTS + 1):
		var data := read(slot)
		if not data.is_empty() and playtime_of(data) >= PLAYED_SECONDS:
			return true
	return false


static func delete(slot: int) -> void:
	var path := slot_path(slot)
	for p in [path, path + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


## "12 Dec 10:41" in local time.
static func _time_text(unix: int) -> String:
	var local := unix + int(Time.get_time_zone_from_system().bias) * SECONDS_PER_MINUTE
	var d := Time.get_datetime_dict_from_unix_time(local)
	return "%d %s %02d:%02d" % [d.day, MONTHS[d.month - 1], d.hour, d.minute]
