class_name Charter
extends RefCounted
## The colony's charter (#936): a permanent choice of one bonus, offered once a habitat stands. Owned by World and saved
## with it. Only the game that runs the colony chooses: a co-op client mirrors the host's choice.

const WORKSHOP := "workshop"
const GARDEN := "garden"
const SURVEY := "survey"
## `rate` multiplies the speed of what `affects` names; `bonus` says both in one line.
const CHOICES := {
	WORKSHOP: {"name": "Workshop", "affects": "Smelters and fabricators",
		"bonus": "Smelters and fabricators 10% faster", "rate": 1.1},
	GARDEN: {"name": "Garden", "affects": "Grow domes and garden plots",
		"bonus": "Grow domes and garden plots 15% faster", "rate": 1.15},
	SURVEY: {"name": "Survey", "affects": "Walking and the rover",
		"bonus": "Walking and the rover 10% faster", "rate": 1.1},
}
const HOME := "habitat"  # one standing, at any tier, opens the choice

const WORLD_PART := {"key": "charter", "setup": [World.Setup.BEFORE_MAP, 80],
	"phase": World.Phase.AFTER_BUILDINGS, "order": 60, "default": "", "shape": SnapshotShape.TEXT}

var world: World
var id := ""  # a key of CHOICES, "" while the colony has not chosen
var deferred := false  # "Decide later" was answered; asked again after a load or from the pause menu (not saved)


## The speed multiplier `choice` gives in `p_world`: 1 unless it is the charter there.
static func rate_in(p_world: World, choice: String) -> float:
	return float(CHOICES[choice].rate) if p_world != null and p_world.charter.id == choice else 1.0


func setup(p_world: World) -> void:
	world = p_world


func has_home() -> bool:
	return world.buildings.values().any(func(b: Building) -> bool: return Buildings.counts_as(b.id, HOME))


## May this game choose now?
func can_choose() -> bool:
	return id == "" and not world.mirror_mode and has_home()


## Takes `choice` for good. False, and nothing changes, when this game may not choose it.
func choose(choice: String) -> bool:
	if not CHOICES.has(choice) or not can_choose():
		return false
	id = choice
	return true


func to_save() -> String:
	return id


## A save from before charters, or with one this version does not know, has none.
func from_save(saved: Variant) -> void:
	id = str(saved) if CHOICES.has(str(saved)) else ""
	deferred = false
