class_name Letters
extends RefCounted
## Letters from orbit: deterministic daily postcards delivered to the mailbox beside the crash pod.
## All postcard copy lives in LETTERS so tone can be reviewed and edited in one place.

## Delivered list, read state, or gift claims changed (mailbox flag, dialog, and log redraw).
signal changed

const WORLD_PART := {"key": "letters", "setup": [World.Setup.BEFORE_MAP, 60],
	"tick": [World.Tick.ON_HOST, 80, World.Clock.REAL],
	"phase": World.Phase.AFTER_BUILDINGS, "order": 40, "default": {},
	"after_load": &"place_mailbox",
	"shape": {}}
const MAILBOX_ID := "mailbox"
const MAILBOX_MIN_RING := 2  # keep ring 1 clear to walk around the crash pod
const MAILBOX_MAX_RING := 12

## Deterministic catalog of 20 postcards from the people left in orbit.
## Row keys: id, day, sender, subject, text, gift (Dictionary of item_id -> count), trigger (optional).
const LETTERS: Array[Dictionary] = [
	{
		"id": "orbit_01_touchdown",
		"day": 1,
		"sender": "Comms Officer Mara",
		"subject": "First signal through",
		"text": "You made it down in one piece! We saw your dust plume from deck four and the whole bridge cheered. Dropped a tiny supply parcel with this postcard—keep the beacon warm.",
		"gift": {"iron_ore": 4},
		"trigger": "",
	},
	{
		"id": "orbit_02_coffee",
		"day": 2,
		"sender": "Orbital Kitchen",
		"subject": "Half-cup of coffee",
		"text": "The percolator lost suction again, so everyone is chasing floating brown beads with spoons. Save us a real mug once you have water boiling down there. Sent a few rock bits we fished out of the airlock.",
		"gift": {"regolith": 6},
		"trigger": "",
	},
	{
		"id": "orbit_03_hydroponics",
		"day": 3,
		"sender": "Dr. Okafor",
		"subject": "Seeds for red soil",
		"text": "The bay ferns look sleepy in recycled light, so I tucked three moss berry seeds into the courier pod. Tell me if the planet likes them better than we do.",
		"gift": {"moss_berry_seed": 3},
		"trigger": "",
	},
	{
		"id": "orbit_04_smelter_glow",
		"day": 5,
		"sender": "Chief Eng. Sato",
		"subject": "Warm spot on thermal",
		"text": "Picked up a cheerful orange dot near your pod last pass. If that is your smelter running, good work—just remember to vent before the roof gets shy. Here is a starter stack of plates.",
		"gift": {"iron_plate": 3},
		"trigger": "",
	},
	{
		"id": "orbit_05_window_sketch",
		"day": 7,
		"sender": "Deckhand Tomas",
		"subject": "Postcard from Porthole B",
		"text": "Tried to sketch your valley during sunset. Mostly looks like a potato with a tiny silver thimble on it, so I labelled the thimble 'home.' Have some wood scraps from crate four.",
		"gift": {"wood": 5},
		"trigger": "",
	},
	{
		"id": "orbit_06_aurora",
		"day": 9,
		"sender": "Navigator Lin",
		"subject": "Blue ribbon overhead",
		"text": "A faint aurora curved over the southern lakes at 03:00 ship time. If you heard the radio hiss, that was us leaning too close to the dish to watch it.",
		"gift": {},
		"trigger": "",
	},
	{
		"id": "orbit_07_copper_spool",
		"day": 11,
		"sender": "Chief Eng. Sato",
		"subject": "Spare spool",
		"text": "Cleared the back locker behind the breaker rack and found a coil nobody signed out. Better put to work in your camp than rattling around zero-G.",
		"gift": {"copper_wire": 4},
		"trigger": "",
	},
	{
		"id": "orbit_08_sun_beans",
		"day": 13,
		"sender": "Dr. Okafor",
		"subject": "A brighter crop",
		"text": "The old growth charts promised a hardy bean that loves bright mornings. Sending a few seeds down in foil—my thumb is crossed for you.",
		"gift": {"sun_bean_seed": 3},
		"trigger": "",
	},
	{
		"id": "orbit_09_night_shift",
		"day": 15,
		"sender": "Comms Officer Mara",
		"subject": "Quiet watch",
		"text": "Every shipboard alarm behaved for an entire shift. Feels suspicious, like a cat sitting too still. Hope your nights down there are just as gentle.",
		"gift": {"coal": 5},
		"trigger": "",
	},
	{
		"id": "orbit_10_glass_jar",
		"day": 17,
		"sender": "Orbital Kitchen",
		"subject": "Preserves without berries",
		"text": "We have six clean glass panes meant for the galley cabinet and nothing fresh to look at through them. Passing a few down to your workshop instead.",
		"gift": {"glass": 4},
		"trigger": "",
	},
	{
		"id": "orbit_11_old_song",
		"day": 19,
		"sender": "Deckhand Tomas",
		"subject": "Static hum",
		"text": "Found a scratched music reel in the hull pocket. It skips right on the chorus, so the whole crew sings the missing bar in five different keys. Wish you could hear how awful it is.",
		"gift": {},
		"trigger": "",
	},
	{
		"id": "orbit_12_salt_rim",
		"day": 21,
		"sender": "Navigator Lin",
		"subject": "Shoreline note",
		"text": "Cloud cover parted over the eastern coast today. The salt flats look like frost from up here. Marked it on the relay chart and tucked a pinch of reserve salt into the drop.",
		"gift": {"salt": 4},
		"trigger": "",
	},
	{
		"id": "orbit_13_glow_roots",
		"day": 24,
		"sender": "Dr. Okafor",
		"subject": "Lantern tubers",
		"text": "Saved the last glow root seeds from the station vault. Plant them somewhere cosy and write back what color they choose.",
		"gift": {"glow_root_seed": 2},
		"trigger": "",
	},
	{
		"id": "orbit_14_crystal_chime",
		"day": 27,
		"sender": "Chief Eng. Sato",
		"subject": "Resonance test",
		"text": "One of the comms crystals started humming whenever we pass your longitude. Probably fine. Probably even friendly. Dropping a spare shard for your bench.",
		"gift": {"crystal": 1},
		"trigger": "",
	},
	{
		"id": "orbit_15_driftwood",
		"day": 30,
		"sender": "Deckhand Tomas",
		"subject": "One whole month",
		"text": "Thirty days! We taped a paper ribbon across the airlock hatch to celebrate. Nobody remembers whose turn it is to clean up the confetti.",
		"gift": {"sapling": 2},
		"trigger": "",
	},
	{
		"id": "orbit_16_cloud_deck",
		"day": 33,
		"sender": "Navigator Lin",
		"subject": "Storms east of the ridge",
		"text": "Saw tall anvil clouds building past the highlands this morning. Bolt down anything light and keep a lantern near the door.",
		"gift": {"iron_plate": 4},
		"trigger": "",
	},
	{
		"id": "orbit_17_relay_echo",
		"day": 36,
		"sender": "Comms Officer Mara",
		"subject": "Cleaner band",
		"text": "Your carrier signal sharpened overnight—no more fighting the static just to say hello. Almost feels like you are right next door.",
		"gift": {"copper_ore": 6},
		"trigger": "",
	},
	{
		"id": "orbit_18_spice_tin",
		"day": 40,
		"sender": "Orbital Kitchen",
		"subject": "Recipe request",
		"text": "If you ever turn sun beans into a stew, send instructions. The crew voted unanimously against dehydrated turnip paste for the third week running.",
		"gift": {"moss_berry": 3},
		"trigger": "",
	},
	{
		"id": "orbit_19_signal_hope",
		"day": 44,
		"sender": "Chief Eng. Sato",
		"subject": "Clear sky ahead",
		"text": "The relay mirror is polished and pointing right down your throat. When your spire is ready to sing, we will be listening with both ears.",
		"gift": {"gold_ore": 3},
		"trigger": "",
	},
	{
		"id": "orbit_20_keep_the_light",
		"day": 48,
		"sender": "The Vesper Crew",
		"subject": "Signed by everyone",
		"text": "We passed this card around the mess table until it ran out of margin. Thank you for turning a quiet red dot into somewhere worth flying back to. Save a chair by the bonfire.",
		"gift": {"crystal": 2},
		"trigger": "",
	},
]

var world: World
var delivered: Array[String] = []  # letter ids delivered so far, in catalog order
var read: Dictionary = {}  # letter id -> true
var claimed: Dictionary = {}  # letter id -> true
var _checked_day := 0


func setup(p_world: World) -> void:
	world = p_world


## Places the mailbox near the crash pod if one does not exist yet (new runs and old saves).
func place_mailbox() -> void:
	if world == null:
		return
	var pod := world.find_building("crash_pod")
	if pod == null or world.find_building(MAILBOX_ID) != null:
		return
	for ring in range(MAILBOX_MIN_RING, MAILBOX_MAX_RING + 1):
		for dy in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):  # west side first, opposite the bulletin board
				var anchor := pod.cell + Vector2i(dx, dy)
				if maxi(absi(dx), absi(dy)) == ring and world.placement_error(MAILBOX_ID, anchor, 0) == "":
					world.place_building(MAILBOX_ID, anchor, 0)
					return


## Delivers every letter whose day has arrived and whose trigger is satisfied.
func update(_delta := 0.0) -> void:
	if world == null:
		return
	var day := GameClock.day_number()
	if day == _checked_day and not delivered.is_empty():
		return
	_checked_day = day
	var added := false
	for item: Dictionary in LETTERS:
		var id := str(item["id"])
		if id in delivered:
			continue
		if int(item["day"]) <= day and _trigger_met(str(item.get("trigger", ""))):
			delivered.append(id)
			added = true
	if added:
		changed.emit()


func _trigger_met(trigger: String) -> bool:
	if trigger.is_empty():
		return true
	if trigger.begins_with("building:"):
		return world.find_building(trigger.trim_prefix("building:")) != null
	return false


## Returns the LETTERS catalog entry for `id`, or {} if unknown.
static func entry(id: String) -> Dictionary:
	for item: Dictionary in LETTERS:
		if str(item["id"]) == id:
			return item
	return {}


## True when at least one delivered letter has not been read yet.
func has_unread() -> bool:
	for id: String in delivered:
		if not read.has(id):
			return true
	return false


func unread_count() -> int:
	var n := 0
	for id: String in delivered:
		if not read.has(id):
			n += 1
	return n


func unread_ids() -> Array[String]:
	var out: Array[String] = []
	for id: String in delivered:
		if not read.has(id):
			out.append(id)
	return out


func is_read(id: String) -> bool:
	return read.has(id)


func is_gift_claimed(id: String) -> bool:
	return claimed.has(id)


func has_unclaimed_gift(id: String) -> bool:
	if not (id in delivered) or claimed.has(id):
		return false
	var data := entry(id)
	var gift: Dictionary = data.get("gift", {})
	return not gift.is_empty()


## Marks a delivered letter as read. Returns true when it changed from unread to read.
func mark_read(id: String) -> bool:
	if not (id in delivered) or read.has(id):
		return false
	read[id] = true
	changed.emit()
	return true


## Gives the letter's gift once (into player/pod storage via world.give_items).
## Returns the granted Dictionary, or {} when there is nothing left to claim.
func claim_gift(id: String) -> Dictionary:
	if not has_unclaimed_gift(id):
		return {}
	var data := entry(id)
	var gift: Dictionary = data.get("gift", {})
	claimed[id] = true
	world.give_items(gift)
	changed.emit()
	return gift.duplicate()


## Readable text for a gift dictionary, e.g. "4 Iron ore".
static func gift_text(gift: Dictionary) -> String:
	return Goals.reward_text(gift)


func to_save() -> Dictionary:
	return {
		"checked_day": _checked_day,
		"delivered": delivered.duplicate(),
		"read": read.keys(),
		"claimed": claimed.keys(),
	}


## Restores saved state; {} (legacy saves) starts empty and lets update() deliver due mail.
func from_save(d: Dictionary) -> void:
	_checked_day = int(d.get("checked_day", 0))
	delivered.clear()
	read.clear()
	claimed.clear()
	var raw_delivered: Variant = d.get("delivered", [])
	if raw_delivered is Array:
		for raw_id: Variant in raw_delivered:
			var id := str(raw_id)
			if not entry(id).is_empty() and not (id in delivered):
				delivered.append(id)
	var raw_read: Variant = d.get("read", [])
	if raw_read is Array:
		for raw_id: Variant in raw_read:
			var id := str(raw_id)
			if id in delivered:
				read[id] = true
	var raw_claimed: Variant = d.get("claimed", [])
	if raw_claimed is Array:
		for raw_id: Variant in raw_claimed:
			var id := str(raw_id)
			if id in delivered:
				claimed[id] = true
	changed.emit()
