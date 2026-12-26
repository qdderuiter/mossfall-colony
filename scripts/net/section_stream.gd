class_name SectionStream
extends Node
## Online co-op (docs/plan-online-coop.md): twice a second the host sends the records that changed (bags and gear, the
## colony log, the board, letters, settlers), one entry at a time. What a toast announces but no record holds (a pickup, a
## visitor who is still waiting) goes as a message when it happens, and the statistics only when the client asks.
## NetSession owns this node, at the same path on both sides.

const NODE_NAME := "Sections"
const INTERVAL := 0.5  # seconds between comparisons; a change is on the client within 1 s
## What a record key starts with. A key is [section, id, field] and [section, id] is what is applied in one go.
const PLAYER := "player"  # id: player index
const SETTLER := "settler"  # id: the settler's mover stream id
const COLONY := "colony"
const GOALS := "goals"  # id: a table of GoalTracker.to_save(), field: goal or medal id
const DAILY := "daily"  # id: META, or TASKS with the task's place in the list as field
const LETTERS := "letters"
const KNOWLEDGE := "world"  # what the colony has seen, caught and prospected
const IDENTITY := "identity"  # the colony's name and flag
const TRADE := "trade"  # what was traded and bought from the ship
const CHARTER := "charter"
const SURVEY_MAP := "survey_map"  # whether the colony has found its map
const WEATHER := "weather"  # the events the story called
const META := "meta"
const TASKS := "tasks"
const ONLY := 0  # the id of a section with one entry
const KIT: Array[String] = ["inventory", "gear", "recent_buildings", "scanner_upgraded", "rover"]  # of Player.to_save()

var _watchers: Array[int] = []  # host: peers whose run is loaded
var _since := 0.0  # host: seconds since the last comparison
var _sent := {}  # host: record key -> value as last sent
var _world: World  # host: the world whose events are passed on
var _stats: Stats  # client: the run's statistics, asked for when the panel opens
var _mirror := {}  # client: [section, id] -> {field: value}, as the host has it
var _waiting := {}  # client: [section, id] -> true, entries not applied yet: their player or settler is not here
@onready var _session := get_parent() as NetSession


func _init() -> void:
	name = NODE_NAME


func _ready() -> void:
	_session.joined.connect(_follow_host)
	multiplayer.peer_disconnected.connect(func(id: int) -> void: _watchers.erase(id))


## Forgets the session's peers and records.
func reset() -> void:
	if is_instance_valid(_world):
		_world.item_picked_up.disconnect(_pass_on_pickup)
		_world.colony.visitor_asked.disconnect(_pass_on_asked)
	if is_instance_valid(_stats):
		_stats.wanted.disconnect(_ask_stats)
	_world = null
	_stats = null
	_watchers.clear()
	_sent.clear()
	_mirror.clear()
	_waiting.clear()


func _process(delta: float) -> void:
	var main := _session.followed_run()
	if main == null:
		return
	_apply_waiting(main)
	if _watchers.is_empty():
		return
	_since += delta
	if _since < INTERVAL - MoverStream.INTERVAL_SLACK:
		return
	_since = minf(_since - INTERVAL, INTERVAL)  # one comparison after a slow frame, not a burst
	_send_changes(main)


# --- Messages -----------------------------------------------------------------

## Client to host: the run is loaded, start streaming.
@rpc("any_peer", "call_remote", "reliable")
func watch() -> void:
	var id := multiplayer.get_remote_sender_id()
	if not _session.is_remote_player(id) or _watchers.has(id):
		return
	var main := _session.followed_run()
	_listen(main.world)
	if not _watchers.is_empty():  # the others get what changed before the record of it is dropped
		_send_changes(main)
	_watchers.append(id)
	_sent.clear()  # so the next comparison sends every record
	_since = 0.0


## Host to client: record key -> value of what is new or changed, and the keys that are gone.
@rpc("authority", "call_remote", "reliable")
func records(changed: Dictionary, removed: Array) -> void:
	var main := _session.followed_run()
	if main == null:
		return
	for key: Array in changed:
		var entry := [key[0], key[1]]
		(_mirror.get_or_add(entry, {}) as Dictionary)[key[2]] = changed[key]
		_waiting[entry] = true
	for key: Array in removed:
		var entry := [key[0], key[1]]
		var fields: Dictionary = _mirror.get(entry, {})
		fields.erase(key[2])
		if fields.is_empty():
			_mirror.erase(entry)
		_waiting[entry] = true
	_apply_waiting(main)


## Host to client: player `index` picked up `count` of `item`.
@rpc("authority", "call_remote", "reliable")
func picked(index: int, item: String, count: int) -> void:
	var main := _session.followed_run()
	if main == null:
		return
	var player: Player = (main.coop as Coop).player(index)
	if player != null:
		(main.world as World).item_picked_up.emit(player, item, count)


## Host to client: the visitor in the yard is still waiting for a bed.
@rpc("authority", "call_remote", "reliable")
func asked() -> void:
	var main := _session.followed_run()
	if main == null:
		return
	var colony: Colony = (main.world as World).colony
	if colony.visitor != null:
		colony.visitor_asked.emit(colony.visitor)


## Client to host: the statistics panel was opened.
@rpc("any_peer", "call_remote", "reliable")
func want_stats() -> void:
	var id := multiplayer.get_remote_sender_id()
	if _watchers.has(id):
		_send_stats(id, (_session.followed_run().stats as Stats).to_save())


## Host to client: Stats.to_save().
@rpc("authority", "call_remote", "reliable")
func statistics(data: Dictionary) -> void:
	if _session.followed_run() == null or _stats == null:
		return
	_stats.from_save(data)
	_stats.sampled.emit()  # an open panel redraws


# --- Host ---------------------------------------------------------------------

func _listen(world: World) -> void:
	if _world == world:
		return
	_world = world
	world.item_picked_up.connect(_pass_on_pickup)
	world.colony.visitor_asked.connect(_pass_on_asked)


func _pass_on_pickup(player: Player, item: String, count: int) -> void:
	for peer in _watchers:
		picked.rpc_id(peer, player.player_index, item, count)


func _pass_on_asked(_visitor: Settler) -> void:
	for peer in _watchers:
		asked.rpc_id(peer)


func _send_changes(main: Node) -> void:
	var now := _records(main)
	var changed := {}
	for key: Array in now:
		if not _sent.has(key) or _sent[key] != now[key]:
			changed[key] = now[key]
	var removed := _sent.keys().filter(func(key: Array) -> bool: return not now.has(key))
	_sent = now
	if changed.is_empty() and removed.is_empty():
		return
	for peer in _watchers:
		_send_records(peer, changed, removed)


## Every record of the run: [section, id, field] -> value. The values are copies, so a later change shows.
func _records(main: Node) -> Dictionary:
	var world: World = main.world
	var out := {}
	for p: Player in (main.coop as Coop).players():
		_put(out, PLAYER, p.player_index, _kit(p))
	var settlers := world.colony.settlers.duplicate()
	if world.colony.visitor != null:
		settlers.append(world.colony.visitor)
	for s: Settler in settlers:
		var id := _session.movers.id_of(s)
		if id != 0:  # else the client does not know it yet; the next comparison has it
			_put(out, SETTLER, id, s.to_mirror())
	_put(out, COLONY, ONLY, world.colony.counters_to_save())
	var goals: Dictionary = main.goals.to_save()
	for table: String in goals:
		_put(out, GOALS, table, goals[table])
	var daily := world.daily.to_save()
	var tasks: Array = daily.tasks
	for i in tasks.size():
		out[[DAILY, TASKS, i]] = tasks[i]
	daily.erase("tasks")
	_put(out, DAILY, META, daily)
	_put(out, LETTERS, ONLY, world.letters.to_save())
	_put(out, IDENTITY, ONLY, world.colony_identity())
	_put(out, TRADE, ONLY, world.trade.to_save())
	_put(out, CHARTER, ONLY, {"id": world.charter.to_save()})
	_put(out, SURVEY_MAP, ONLY, {"found": world.survey_map.to_save()})
	_put(out, WEATHER, ONLY, {"called": Weather.called.duplicate()})
	_put(out, KNOWLEDGE, ONLY, {"seen_items": world.seen_items.keys(), "caught_fish": world.caught_fish.keys(),
		"prospected": world.prospected.duplicate(), "first_built": world.first_built.duplicate()})
	return out


static func _put(out: Dictionary, section: String, id: Variant, fields: Dictionary) -> void:
	for field: Variant in fields:
		out[[section, id, field]] = fields[field]


## The KIT of `p` and, under "buddy", its bot's name, mode and bag ({} without one; where it is travels with the movers).
static func _kit(p: Player) -> Dictionary:
	var save := p.to_save()
	var kit := {}
	for field in KIT:
		kit[field] = save[field]
	var bot: Dictionary = save.buddy
	kit["buddy"] = {} if bot.is_empty() else {"name": bot.name, "mode": bot.mode, "bag": bot.bag}
	return kit


func _send_records(peer: int, changed: Dictionary, removed: Array) -> void:
	records.rpc_id(peer, changed, removed)


func _send_stats(peer: int, data: Dictionary) -> void:
	statistics.rpc_id(peer, data)


# --- Client -------------------------------------------------------------------

func _follow_host() -> void:
	_stats = _session.followed_run().stats
	_stats.wanted.connect(_ask_stats)
	watch.rpc_id(1)


func _ask_stats() -> void:
	want_stats.rpc_id(1)


func _apply_waiting(main: Node) -> void:
	for entry: Array in _waiting.keys():
		if _apply(main, entry[0], entry[1]):
			_waiting.erase(entry)


## Takes over one entry; false when its player, buddy bot or settler is not on this side yet.
func _apply(main: Node, section: String, id: Variant) -> bool:
	var world: World = main.world
	var fields: Dictionary = _mirror.get([section, id], {})
	match section:
		PLAYER:
			return fields.is_empty() or _apply_kit((main.coop as Coop).player(id), fields)
		SETTLER:
			if fields.is_empty():  # it is gone; the mover stream removes it
				return true
			var settler := _session.movers.copy_of(id) as Settler
			if settler == null:
				return false
			settler.from_mirror(fields)
		COLONY:
			world.colony.mirror_counters(fields)
		GOALS:
			(main.goals as GoalTracker).mirror(id, fields)
		DAILY:
			var daily: Dictionary = (_mirror.get([DAILY, META], {}) as Dictionary).duplicate()
			var tasks: Dictionary = _mirror.get([DAILY, TASKS], {})
			var places := tasks.keys()
			places.sort()
			daily["tasks"] = places.map(func(place: int) -> Dictionary: return tasks[place])
			world.daily.from_save(daily)
		LETTERS:
			world.letters.from_save(fields)
		TRADE:
			world.trade.from_save(fields)
		CHARTER:
			world.charter.from_save(fields.id)
		SURVEY_MAP:
			world.survey_map.from_save(fields.found)
		IDENTITY:
			world.set_colony_identity(fields.name, fields.emblem, fields.palette)
		WEATHER:
			world.take_called(fields.called)
		KNOWLEDGE:
			_apply_knowledge(world, fields)
	return true


func _apply_kit(player: Player, kit: Dictionary) -> bool:
	if player == null:
		return false
	player.load_kit(kit)
	var bot: Dictionary = kit.get("buddy", {})
	if bot.is_empty():
		return true
	if player.buddy == null:  # the mover stream makes it, and keeps it from moving by itself
		return false
	player.buddy.buddy_name = bot.name
	player.buddy.mode = bot.mode
	player.buddy.bag.from_save(bot.bag)
	return true


func _apply_knowledge(world: World, fields: Dictionary) -> void:
	for item: String in fields.get("seen_items", []):
		world.note_item(item)  # tells what unlocks with it
	for item: String in fields.get("caught_fish", []):
		world.caught_fish[item] = true
	world.prospected = (fields.get("prospected", {}) as Dictionary).duplicate()
	world.first_built = (fields.get("first_built", {}) as Dictionary).duplicate()
