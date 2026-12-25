class_name Tuning
extends RefCounted
## The balance numbers a developer can change while playing (#996, see TuningPanel). The script that owns a number reads
## it from here through a property of the old name (e.g. `Drill.INTERVAL`), so buildings already placed follow a change.
## Only the changed values are kept: Export writes them to `path`, which a debug build loads at start. Save files hold
## none of them.

const GROUPS := ["Pace", "Power", "Production", "Logistics"]
## Setting key -> what the panel shows of it, the value the game ships with and the slider's range.
const SETTINGS := {
	"day_length": {"name": "Day length (s)", "group": "Pace", "default": 690.0, "min": 60.0, "max": 3600.0, "step": 30.0},
	"days_per_season": {"name": "Days per season", "group": "Pace", "default": 8.0, "min": 1.0, "max": 30.0, "step": 1.0},
	"walk_speed": {"name": "Walk speed", "group": "Pace", "default": 240.0, "min": 60.0, "max": 600.0, "step": 10.0},
	"chop_time": {"name": "Chop time (s)", "group": "Pace", "default": 1.5, "min": 0.1, "max": 5.0, "step": 0.1},
	"solar_power": {"name": "Solar power", "group": "Power", "default": 8.0, "min": 0.0, "max": 40.0, "step": 0.5},
	"wind_power": {"name": "Wind power", "group": "Power", "default": 3.0, "min": 0.5, "max": 20.0, "step": 0.5},
	"burner_power": {"name": "Burner power", "group": "Power", "default": 10.0, "min": 0.0, "max": 50.0, "step": 1.0},
	"battery_capacity": {"name": "Battery capacity", "group": "Power", "default": 600.0, "min": 50.0, "max": 5000.0,
		"step": 50.0},
	"coal_burn": {"name": "Coal burn time (s)", "group": "Power", "default": 30.0, "min": 5.0, "max": 300.0, "step": 5.0},
	"drill_interval": {"name": "Drill interval (s)", "group": "Production", "default": 2.5, "min": 0.1, "max": 10.0,
		"step": 0.1},
	"pump_interval": {"name": "Shore pump interval (s)", "group": "Production", "default": 2.0, "min": 0.1, "max": 10.0,
		"step": 0.1},
	"vein_interval": {"name": "Vein extractor interval (s)", "group": "Production", "default": 1.5, "min": 0.1,
		"max": 10.0, "step": 0.1},
	"overdrive_speed": {"name": "Overdrive speed (x)", "group": "Production", "default": 1.5, "min": 1.0, "max": 5.0,
		"step": 0.1},
	"overdrive_power": {"name": "Overdrive power (x)", "group": "Production", "default": 2.5, "min": 1.0, "max": 8.0,
		"step": 0.1},
	"drone_speed": {"name": "Drone speed", "group": "Logistics", "default": 150.0, "min": 50.0, "max": 600.0,
		"step": 10.0},
	"drone_load": {"name": "Drone load", "group": "Logistics", "default": 10.0, "min": 1.0, "max": 50.0, "step": 1.0},
	"hub_radius": {"name": "Drone hub radius", "group": "Logistics", "default": 10.0, "min": 2.0, "max": 30.0,
		"step": 1.0},
	"truck_speed": {"name": "Truck speed (cells/s)", "group": "Logistics", "default": 4.0, "min": 1.0, "max": 12.0,
		"step": 0.5},
	"road_bonus": {"name": "Road speed bonus (x)", "group": "Logistics", "default": 1.3, "min": 1.0, "max": 3.0,
		"step": 0.1},
	"stack_size": {"name": "Stack size", "group": "Logistics", "default": 50.0, "min": 1.0, "max": 200.0, "step": 1.0},
}

static var path := "user://tuning.json"
static var revision := 0  # grows with every change, for whoever keeps something worked out from a value
static var _changed := {}  # setting key -> value, only those that differ from the default
static var _active := true  # false in co-op: both sides must run the same numbers
static var _loaded := false


static func num(key: String) -> float:
	if _active and _changed.has(key):
		return _changed[key]
	return SETTINGS[key].default


static func count(key: String) -> int:
	return roundi(num(key))


static func is_changed(key: String) -> bool:
	return _changed.has(key)


static func changed_count() -> int:
	return _changed.size()


static func set_value(key: String, value: float) -> void:
	var row: Dictionary = SETTINGS[key]
	var snapped := snappedf(clampf(value, row.min, row.max), row.step)
	if is_equal_approx(snapped, row.default):
		_changed.erase(key)
	else:
		_changed[key] = snapped
	revision += 1


static func reset(key: String) -> void:
	set_value(key, SETTINGS[key].default)


static func reset_all() -> void:
	_changed.clear()
	revision += 1


static func set_active(active: bool) -> void:
	if active != _active:
		_active = active
		revision += 1


## Writes the changed values to `path`.
static func export_values() -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(_changed, "\t"))
	return OK


## Takes the exported values, once per game start. `game_run` is false for a run a test or a tool builds, which
## always plays the shipped numbers; so does a release build.
static func load_at_start(game_run: bool, debug_build := OS.is_debug_build()) -> void:
	if _loaded or not game_run or not debug_build:
		return
	_loaded = true
	if not FileAccess.file_exists(path):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary:
		push_warning("Tuning: %s is not a JSON object, ignored" % path)
		return
	for key: Variant in data:
		if SETTINGS.has(key) and data[key] is float:
			set_value(key, data[key])


## As at the start of the program. For tests.
static func forget() -> void:
	_loaded = false
	_active = true
	reset_all()
