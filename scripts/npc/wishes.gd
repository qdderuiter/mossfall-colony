class_name Wishes
extends RefCounted
## The wish board: each resident may ask for one small thing at a time (a bench by the door, a planter...).
## At most MAX_ACTIVE are up across the colony, and each settler is offered one a day. A wish is granted once its
## check holds: a thank-you bubble and toast, and a mood thought for a few days. A wish left alone lapses with no
## penalty and is never asked for again. Per-settler state lives on Settler (saved with the colony); this owns the rules.

signal granted(s: Settler, wish: Dictionary)  # the check held; the mood thought is already set

const MAX_ACTIVE := 3  # wishes up at once across the colony
const MOOD_DAYS := 2.0  # game days the thank-you thought lasts, as the festival thought does
const MOOD_TEXT := "Wish granted"
## `check` is {kind, id}: "decor" means near the settler's home, "building" means anywhere in the colony.
## `mood` is the thought's value. `cooldown` is the game days a wish stays up before it lapses.
const WISHES: Array[Dictionary] = [
	{"id": "bench", "text": "A bench by the door", "check": {"kind": "decor", "id": "bench"}, "mood": 2, "cooldown": 3.0, "thanks": "A bench! Thank you"},
	{"id": "lamp_post", "text": "A lamp post by the door", "check": {"kind": "decor", "id": "lamp_post"}, "mood": 2, "cooldown": 3.0, "thanks": "Now I can see the way home. Thank you"},
	{"id": "planter", "text": "A planter by the door", "check": {"kind": "decor", "id": "planter"}, "mood": 1, "cooldown": 3.0, "thanks": "Something green. Thank you"},
	{"id": "fountain", "text": "A small fountain nearby", "check": {"kind": "decor", "id": "fountain"}, "mood": 2, "cooldown": 3.0, "thanks": "I love the sound of water. Thank you"},
	{"id": "crate", "text": "A crate to keep things in", "check": {"kind": "building", "id": "crate"}, "mood": 1, "cooldown": 3.0, "thanks": "Somewhere to keep things. Thank you"},
]

var world: World


func _init(p_world: World = null) -> void:
	world = p_world


## The row of WISHES with this id, {} when there is none.
static func row(id: String) -> Dictionary:
	for w: Dictionary in WISHES:
		if w.id == id:
			return w
	return {}


## Is the check of wish `w` true for `s` right now?
static func is_met(s: Settler, w: Dictionary) -> bool:
	var check: Dictionary = w.check
	var kind: String = check.kind
	var target: String = check.id
	if kind == "decor":
		return is_instance_valid(s.home) and s.home.decor_near().has(target)
	return s.world.find_building(target) != null


## The wish `s` is asked for on `day`: the same for the same settler, day and world seed. "" when none is left for them.
static func pick(s: Settler, day: int, seed_value: int) -> String:
	var open: Array[Dictionary] = []
	for w: Dictionary in WISHES:
		if not (w.id in s.wishes_used) and not is_met(s, w):
			open.append(w)
	if open.is_empty():
		return ""
	# String.hash() is stable across runs, so a reloaded game asks the same thing on the same day.
	var index := posmod(("%s|%d|%d" % [s.settler_name, day, seed_value]).hash(), open.size())
	return str(open[index].id)


## How many wishes are up across the colony right now.
func active_count() -> int:
	var n := 0
	for s in world.colony.settlers:
		if s.wish != "":
			n += 1
	return n


## Grants the wishes whose check now holds, lets go of the ones that ran out, then offers a wish to each settler
## (in order) who has none today, while the board has room. Called every frame by Colony.
func update() -> void:
	var now := GameClock.elapsed
	for s in world.colony.settlers:
		if s.wish == "":
			continue
		var w := row(s.wish)
		if is_met(s, w):
			_grant(s, w)
		elif now >= s.wish_until:
			_close(s)
	var day := GameClock.day_number()
	var up := active_count()
	for s in world.colony.settlers:
		if up >= MAX_ACTIVE:
			break
		if s.wish != "" or s.wish_day == day or not is_instance_valid(s.home):
			continue
		s.wish_day = day
		var id := pick(s, day, world.gen.seed_value)
		if id != "":
			s.wish = id
			s.wish_until = now + float(row(id).cooldown) * GameClock.DAY_LENGTH
			up += 1


func _grant(s: Settler, w: Dictionary) -> void:
	s.wish_mood = int(w.mood)
	s.wish_mood_until = GameClock.elapsed + MOOD_DAYS * GameClock.DAY_LENGTH
	_close(s)
	granted.emit(s, w)


## The wish is over, granted or lapsed. It stays in the settler's used list, so it is never asked for again.
func _close(s: Settler) -> void:
	s.wishes_used.append(s.wish)
	s.wish = ""
