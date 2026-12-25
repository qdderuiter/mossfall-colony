class_name DailyTasks
extends RefCounted
## The bulletin board's daily tasks, owned by World: each morning one easy, one medium and one stretch
## task are posted, picked from the world seed and day. Progress counts from the moment a task is
## posted; rewards are claimed at the board. Claiming on days in a row builds a streak.
## Check kinds are the colony log's counters (see `Goals`): collect, make and event.

## Tasks, the streak or a claim changed (the board panel redraws).
signal changed

const WORLD_PART := {"key": "daily", "setup": [World.Setup.BEFORE_MAP, 50],
	"tick": [World.Tick.ON_HOST, 70, World.Clock.REAL],
	"phase": World.Phase.AFTER_BUILDINGS, "order": 30, "default": {},
	"after_load": &"place_board",
	"shape": {"tasks?": [{"day": SnapshotShape.NUMBER, "id": SnapshotShape.TEXT, "count": SnapshotShape.NUMBER,
		"progress": SnapshotShape.NUMBER, "claimed": SnapshotShape.FLAG}]}}
const BOARD_ID := "bulletin_board"
const BOARD_ROT := 3  # the model faces -X: three quarter turns show its front to the camera, 2 cells wide
const BOARD_MIN_RING := 2  # cells from the crash pod; ring 1 stays free to walk round the pod
const BOARD_MAX_RING := 12
const EASY := 0
const MEDIUM := 1
const STRETCH := 2
const KEEP_DAYS := 2  # a task stands on the day it is posted and the day after
const STREAK_DAYS := 3  # claiming this many days in a row pays the bonus (and again every time after)
const STREAK_BONUS := {"crystal": 1}
const DAY_PRIME := 7919  # spreads neighbouring seeds apart, so seed and day do not add up to the same pick
const STARTER_ITEMS: Array[String] = ["regolith", "iron_ore", "wood"]  # in reach from the first morning

## Row: id, tier, text (%d is the count), check, count range [min, max], reward.
## An event check may name the building it `needs`; collect and make derive their needs from the item.
const TASKS: Array[Dictionary] = [
	{"id": "bring_regolith", "tier": EASY, "text": "Mine %d rock", "count": [6, 10],
		"check": {"kind": "collect", "item": "regolith"}, "reward": {"iron_ore": 3}},
	{"id": "chop_wood", "tier": EASY, "text": "Chop %d wood", "count": [4, 8],
		"check": {"kind": "collect", "item": "wood"}, "reward": {"regolith": 5}},
	{"id": "smelt_plates", "tier": EASY, "text": "Make %d iron plates", "count": [3, 5],
		"check": {"kind": "make", "item": "iron_plate"}, "reward": {"regolith": 6}},
	{"id": "mine_iron", "tier": MEDIUM, "text": "Mine %d iron ore", "count": [8, 14],
		"check": {"kind": "collect", "item": "iron_ore"}, "reward": {"iron_plate": 3}},
	{"id": "make_glass", "tier": MEDIUM, "text": "Make %d glass", "count": [4, 6],
		"check": {"kind": "make", "item": "glass"}, "reward": {"iron_plate": 4}},
	{"id": "grow_biomass", "tier": MEDIUM, "text": "Grow %d biomass", "count": [4, 8],
		"check": {"kind": "make", "item": "biomass"}, "reward": {"glass": 3}},
	{"id": "haul_regolith", "tier": STRETCH, "text": "Mine %d rock", "count": [20, 30],
		"check": {"kind": "collect", "item": "regolith"}, "reward": {"iron_plate": 6}},
	{"id": "draw_wire", "tier": STRETCH, "text": "Make %d copper wire", "count": [12, 20],
		"check": {"kind": "make", "item": "copper_wire"}, "reward": {"crystal": 2}},
	{"id": "drone_runs", "tier": STRETCH, "text": "Have drones carry %d items", "count": [15, 30],
		"check": {"kind": "event", "name": "drone_delivery"}, "needs": "drone_hub", "reward": {"crystal": 2}},
]

var world: World
var tasks: Array[Dictionary] = []  # {day, id, count, progress, claimed}, oldest day first, easy to stretch
var streak := 0  # days in a row with a claim, as of `claim_day`
var claim_day := 0  # day of the last claim, 0 for none
var _posted_day := 0


func setup(p_world: World) -> void:
	world = p_world
	world.deposit_mined.connect(func(_cell: Vector2i, item: String) -> void: _count("collect", item, 1))
	world.vein_bonus.connect(func(_cell: Vector2i, item: String, n: int) -> void: _count("collect", item, n))
	world.item_made.connect(func(item: String, n: int) -> void: _count("make", item, n))
	world.goal_event.connect(func(event: String, n: int) -> void: _count("event", event, n))


## Stands the board beside the crash pod unless one is there already (new runs and old saves).
func place_board() -> void:
	var pod := world.find_building("crash_pod")
	if pod == null or world.find_building(BOARD_ID) != null:
		return
	for ring in range(BOARD_MIN_RING, BOARD_MAX_RING + 1):
		for dy in range(-ring, ring + 1):
			for dx in range(ring, -ring - 1, -1):  # east side first
				var anchor := pod.cell + Vector2i(dx, dy)
				if maxi(absi(dx), absi(dy)) == ring and world.placement_error(BOARD_ID, anchor, BOARD_ROT) == "":
					world.place_building(BOARD_ID, anchor, BOARD_ROT)
					return


## Posts the day's tasks when a new day has begun (called every frame by World).
func update(_delta := 0.0) -> void:
	var day := GameClock.day_number()
	if day == _posted_day:
		return
	_posted_day = day
	tasks = tasks.filter(func(t: Dictionary) -> bool: return day - int(t.day) < KEEP_DAYS)
	var standing: Array[String] = []
	for b: Building in world.buildings.values():
		standing.append(b.id)
	tasks.append_array(pick(world.gen.seed_value, day, world.seen_items, standing))
	changed.emit()


## The three tasks of `day`, one per tier. The same arguments always give the same tasks.
## `seen` is World.seen_items, `standing` the ids of the buildings on the map.
static func pick(seed_value: int, day: int, seen: Dictionary, standing: Array[String]) -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * DAY_PRIME + day
	var out: Array[Dictionary] = []
	for tier: int in [EASY, MEDIUM, STRETCH]:
		var pool := TASKS.filter(func(t: Dictionary) -> bool: return t.tier == tier and is_available(t, seen, standing))
		var row: Dictionary = pool[rng.randi() % pool.size()]
		out.append({"day": day, "id": row.id, "count": rng.randi_range(row.count[0], row.count[1]),
			"progress": 0, "claimed": false})
	return out


## Can this task be done with what the colony has now? Every tier keeps a row that is always available.
static func is_available(row_data: Dictionary, seen: Dictionary, standing: Array[String]) -> bool:
	var check: Dictionary = row_data.check
	match check.kind:
		"collect":
			return check.item in STARTER_ITEMS or seen.has(check.item)
		"make":  # recipe ids are their output item
			return _stands(Recipes.RECIPES[check.item].machine, standing) and Recipes.is_unlocked(check.item, seen)
		_:
			return _stands(row_data.needs, standing)


static func _stands(id: String, standing: Array[String]) -> bool:
	return standing.any(func(other: String) -> bool: return Buildings.counts_as(other, id))


## The TASKS row with this id ({} if there is none).
static func row(id: String) -> Dictionary:
	for t in TASKS:
		if t.id == id:
			return t
	return {}


static func text_of(task: Dictionary) -> String:
	return row(task.id).text % int(task.count)


static func is_done(task: Dictionary) -> bool:
	return task.progress >= task.count


static func is_claimable(task: Dictionary) -> bool:
	return is_done(task) and not task.claimed


## Is this the last day the task stands on the board?
func is_last_day(task: Dictionary) -> bool:
	return GameClock.day_number() - int(task.day) >= KEEP_DAYS - 1


## The streak as it stands today: a missed day has reset it.
func current_streak() -> int:
	return streak if GameClock.day_number() - claim_day <= 1 else 0


## Pays out task `index`, once. Returns the settler's thank-you, "" when there is nothing to claim.
func claim(index: int) -> String:
	if index < 0 or index >= tasks.size() or not is_claimable(tasks[index]):
		return ""
	var task := tasks[index]
	task.claimed = true
	var reward: Dictionary = row(task.id).reward
	world.give_items(reward)
	var message := "%s Reward: %s" % [_thanks(), Goals.reward_text(reward)]
	var day := GameClock.day_number()
	if day != claim_day:
		streak = current_streak() + 1
		claim_day = day
		if streak % STREAK_DAYS == 0:
			world.give_items(STREAK_BONUS)
			message += ". %d day streak: %s" % [streak, Goals.reward_text(STREAK_BONUS)]
	changed.emit()
	return message


func _thanks() -> String:
	var settlers := world.colony.settlers
	var who: String = settlers[GameClock.day_number() % settlers.size()].settler_name if not settlers.is_empty() else "the colony"
	return "Thank you, says %s!" % who


func _count(kind: String, key: String, n: int) -> void:
	if world.mirror_mode:
		return
	var moved := false
	for task in tasks:
		if not is_done(task) and Goals.counts(row(task.id).check, kind, key):
			task.progress = mini(task.progress + n, task.count)
			moved = true
	if moved:
		changed.emit()


func to_save() -> Dictionary:
	return {"posted": _posted_day, "tasks": tasks.duplicate(true), "streak": streak, "claim_day": claim_day}


## Restores a save; {} (an old save) means nothing posted yet, so today's tasks appear.
func from_save(d: Dictionary) -> void:
	_posted_day = int(d.get("posted", 0))
	streak = int(d.get("streak", 0))
	claim_day = int(d.get("claim_day", 0))
	tasks.clear()
	for t: Dictionary in d.get("tasks", []):
		if not row(str(t.id)).is_empty():
			tasks.append({"day": int(t.day), "id": str(t.id), "count": int(t.count), "progress": int(t.progress),
				"claimed": bool(t.claimed)})
	changed.emit()
