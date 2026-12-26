class_name Milestones
extends RefCounted
## The colony's stages, owned by Colony: the settlement gets a name and more decoration as it grows (MilestoneDecor
## draws it). Stages come in order from progress that already exists, are never lost again (a settler may leave), and
## the later ones each bring a visitor. Saved and sent to co-op clients with the colony's counters.

## The colony reached `stage` (a STAGES row) just now. Not emitted while a save is loaded.
signal reached(stage: Dictionary)
signal changed  # `stage` may be different, also after loading

## check: {kind: goals} (colony log goals done) or {kind: settlers}, with `count` how many are needed.
## decor: what MilestoneDecor adds from this stage on. arrival: a visitor walks in when the stage is reached.
const STAGES: Array[Dictionary] = [
	{"name": "Outpost", "check": {"kind": "goals", "count": 10}, "decor": "lamps",  # 10 = the first two chapters
		"text": "Lamps light the landing site"},
	{"name": "Hamlet", "check": {"kind": "settlers", "count": 3}, "decor": "paths", "arrival": true,
		"text": "Stone paths link the homes"},
	{"name": "Village", "check": {"kind": "settlers", "count": 6}, "decor": "banners", "arrival": true,
		"text": "The colony's banners go up"},
]

var world: World
var stage := 0  # how many STAGES are reached
var arrivals_owed := 0  # visitors a stage promised who wait until the yard is free


func _init(p_world: World = null) -> void:
	world = p_world


## Called every frame by Colony.update, on the host only.
func update() -> void:
	while stage < STAGES.size() and _is_met(STAGES[stage].check):
		var row := STAGES[stage]
		stage += 1
		if row.get("arrival", false):
			arrivals_owed += 1
		changed.emit()
		reached.emit(row)
	if arrivals_owed > 0 and world.colony.visitor == null:
		arrivals_owed -= 1
		world.colony.bring_visitor()


## Has a stage that adds `decor` been reached?
func has_decor(decor: String) -> bool:
	return STAGES.slice(0, stage).any(func(row: Dictionary) -> bool: return row.decor == decor)


## "Colony stage 2: Hamlet. Stone paths link the homes", for the toast.
static func announcement(row: Dictionary) -> String:
	return "Colony stage %d: %s. %s" % [STAGES.find(row) + 1, row.name, row.text]


func _is_met(check: Dictionary) -> bool:
	match str(check.kind):
		"goals":
			return world.goals != null and world.goals.done.size() >= int(check.count)
		"settlers":
			return world.colony.settlers.size() >= int(check.count)
	return false


func to_save() -> Dictionary:
	return {"stage": stage, "arrivals_owed": arrivals_owed}


## Restores a save. {} (an old save) starts at no stage; `update` then reaches the ones its progress is good for.
func from_save(d: Dictionary) -> void:
	stage = clampi(int(d.get("stage", 0)), 0, STAGES.size())
	arrivals_owed = clampi(int(d.get("arrivals_owed", 0)), 0, STAGES.size())
	changed.emit()


## A co-op client took over the host's numbers: announces what was reached since `before`, as on the host.
func announce_since(before: int) -> void:
	for row in STAGES.slice(before, stage):
		reached.emit(row)
