class_name Decor
extends Building
## Small comfort buildings (lamp post, bench, planter, fountain). The numbers are on their Buildings rows
## (comfort, comfort_radius, likes); a home's comfort is what the decor near it adds up to (see `comfort_of`).
## The wish rewards (Buildings.is_reward) have no model yet and are built in code here.

const REPEAT_SHARE := 0.5  # each further decor of the same kind counts this share of the one before
const SEAT_IDS: Array[String] = ["bench", "bonfire", "hot_spring"]  # buildings a player can sit on
const LAMP_MATERIAL := "emit_lantern"
const LAMP_OFF := 0.15  # emission multiplier of the lantern in daylight
const LAMP_LIT := 3.0  # and after dark

const POLE := Color(0.36, 0.30, 0.42)
const LEAF := Color(0.36, 0.62, 0.34)
const BLOSSOM := Color(0.98, 0.72, 0.82)
const CHIME := Color(0.80, 0.90, 0.94)

## Colonist rest-pose geometry from tools/blender/colonist_motion.py and colonist_model.py (m).
const COLONIST_PELVIS_REST_Y := 0.965  # ANKLE (0.125) + 2 * LEG (0.42)
const COLONIST_HIPS_BOTTOM_BELOW_PELVIS := 0.142  # hips centre -0.012 - half-height 0.13
const COLONIST_THIGH_RADIUS_M := 0.119  # capsule radius of trousers
const COLONIST_ANKLE_HEIGHT_M := 0.125  # boot sole bottom below ankle pivot

## Bench geometry measured from tools/blender/building_models.py (_bench) and bench.glb (m, front = +Z).
const BENCH_SEAT_TOP_Y := 0.49  # seat slat centre 0.44 + half-thickness 0.05
const BENCH_SEAT_FRONT_Z := 0.295  # front seat slat outer edge (0.17 + 0.125)
const BENCH_BACK_FRONT_Z := -0.17  # backrest slat inner face (-0.23 + 0.06)
const BENCH_CLEAR_HALF_WIDTH_X := 0.57  # inner face of armrests (0.63 - 0.06)
const BENCH_SEAT_OFFSET_Z := 0.22  # pelvis target for procedural chair pose (keeps backpack vents clear of backrest -0.17)
const BENCH_CLIP_OFFSET_Z := 0.65  # model origin for colonist.glb `sit` clip (pelvis baked at z = -0.42; backpack clears -0.17 by 7.5 mm)

## Bonfire stopgap geometry from scripts/buildings/bonfire.gd (m).
const BONFIRE_LOG_RADIUS_M := 0.35  # half-length of the 0.7 m crossed logs
const BONFIRE_SIT_OFFSET_X := -1.45  # west side of fire on ground, keeping toes clear outside lantern-post ring (-0.55)

## Data-driven seat anchors per seat id, in building-local metres (front = +Z, Y up, origin = footprint centre).
## Using the footprint centre keeps multi-cell seats aligned without special cases.
const SEAT_ANCHORS := {
	"bench": {
		"offset": Vector3(0.0, 0.0, BENCH_SEAT_OFFSET_Z),
		"clip_offset": Vector3(0.0, 0.0, BENCH_CLIP_OFFSET_Z),
		"use_sit_clip": true,
		"seat_height": BENCH_SEAT_TOP_Y,
		"facing": Vector3(0.0, 0.0, 1.0),
		"pose": "chair",
		"clip_height_offset": 0.0,
		"ground_at_seat": false,
	},
	"bonfire": {
		"offset": Vector3(BONFIRE_SIT_OFFSET_X, 0.0, 0.0),
		"clip_offset": Vector3(BONFIRE_SIT_OFFSET_X, 0.0, 0.0),
		"use_sit_clip": false,  # `sit` clip holds hips at bench height (0.49 m); use procedural ground pose
		"seat_height": 0.0,
		"facing": Vector3(1.0, 0.0, 0.0),
		"pose": "ground",
		"clip_height_offset": 0.0,
		"ground_at_seat": true,
	},
	"hot_spring": {
		"offset": Vector3.ZERO,
		"clip_offset": Vector3.ZERO,
		"use_sit_clip": false,
		"seat_height": 0.0,
		"facing": Vector3(0.0, 0.0, 1.0),
		"pose": "chair",
		"clip_height_offset": 0.0,
		"ground_at_seat": true,
	},
}


## The decor whose radius reaches `spot` (cells), as {building id: how many}.
static func near(p_world: World, spot: Rect2i) -> Dictionary:
	var counts := {}
	for b: Building in p_world.buildings.values():
		if b is Decor and spot.grow(int(Buildings.def(b.id).comfort_radius)).has_point(b.cell):
			counts[b.id] = counts.get(b.id, 0) + 1
	return counts


## Comfort of a `near` result: kinds add up in full, repeats of one kind count 100%, 50%, 25% ...
static func comfort_of(counts: Dictionary) -> float:
	var total := 0.0
	for id: String in counts:
		for i in int(counts[id]):
			total += float(Buildings.def(id).comfort) * pow(REPEAT_SHARE, i)
	return total


## Stand-ins for the wish rewards, in metres. An unknown id gets the lantern.
func stopgap_model() -> Node3D:
	var root := Node3D.new()
	match id:
		"flower_arch":
			for x: float in [-0.5, 0.5]:
				_part(root, _box(Vector3(0.14, 1.5, 0.14)), LEAF, Vector3(x, 0.75, 0))
			_part(root, _box(Vector3(1.14, 0.14, 0.14)), LEAF, Vector3(0, 1.55, 0))
			for at: Vector3 in [Vector3(-0.5, 0.6, 0.1), Vector3(-0.5, 1.2, 0.1), Vector3(-0.25, 1.58, 0.1),
					Vector3(0.2, 1.62, 0.1), Vector3(0.5, 1.1, 0.1), Vector3(0.5, 0.45, 0.1)]:
				_part(root, _box(Vector3(0.2, 0.2, 0.12)), BLOSSOM, at)
		"wind_chime":
			_part(root, _box(Vector3(0.1, 1.6, 0.1)), POLE, Vector3(-0.3, 0.8, 0))
			_part(root, _box(Vector3(0.75, 0.08, 0.1)), POLE, Vector3(0.02, 1.6, 0))
			var drops: Array[float] = [0.55, 0.75, 0.45]  # tube lengths, uneven like a real chime
			for i in drops.size():
				_part(root, _box(Vector3(0.09, drops[i], 0.09)), CHIME, Vector3(-0.05 + i * 0.18, 1.45 - drops[i] / 2.0, 0))
		_:
			_part(root, _box(Vector3(0.12, 1.2, 0.12)), POLE, Vector3(0, 0.6, 0))
			var gold: Color = Buildings.def("star_lantern").color
			for turn: float in [0.0, PI / 4.0]:  # two crossed boxes read as an eight-pointed star
				_part(root, _box(Vector3(0.42, 0.42, 0.16)), gold, Vector3(0, 1.4, 0), true).rotation.z = turn
	return root


static func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


func info_text() -> String:
	var row := Buildings.def(id)
	return "%s: comfort +%d for homes within %d cells" % [row.name, row.comfort, row.comfort_radius]


## True when players can sit on a building with id `building_id`.
static func is_seat_id(building_id: String) -> bool:
	return SEAT_IDS.has(building_id)


## Data-driven seat anchor for `building_id` (empty when the building is not a seat).
static func seat_anchor(building_id: String) -> Dictionary:
	return SEAT_ANCHORS.get(building_id, {})


## World-space seat placement for `building_id` centred at `center_3d` (m) with quarter-turn `rot`.
## Matches StopgapViews' building yaw (`rot * -PI / 2.0`), so all 4 rotations and multi-cell footprints stay aligned.
static func seat_world_transform(building_id: String, center_3d: Vector3, rot: int, ground_height := 0.0) -> Dictionary:
	var anchor := seat_anchor(building_id)
	if anchor.is_empty():
		return {}
	var bldg_yaw := float(posmod(rot, 4)) * -PI * 0.5
	var basis := Basis(Vector3.UP, bldg_yaw)
	var local_off: Vector3 = anchor["offset"]
	var world_off := basis * local_off
	var local_clip_off: Vector3 = anchor.get("clip_offset", local_off)
	var world_clip_off := basis * local_clip_off
	var local_fwd: Vector3 = anchor["facing"]
	var world_fwd := (basis * local_fwd).normalized()
	var seat_y: float = float(anchor["seat_height"])
	return {
		"position": Vector3(center_3d.x + world_off.x, ground_height, center_3d.z + world_off.z),
		"clip_position": Vector3(center_3d.x + world_clip_off.x, ground_height, center_3d.z + world_clip_off.z),
		"use_sit_clip": bool(anchor.get("use_sit_clip", false)),
		"seat_height": seat_y,
		"pelvis_y": seat_y + COLONIST_HIPS_BOTTOM_BELOW_PELVIS,
		"facing_3d": world_fwd,
		"facing_2d": Vector2(world_fwd.x, world_fwd.z),
		"yaw": atan2(world_fwd.x, world_fwd.z),
		"pose": str(anchor["pose"]),
		"clip_height_offset": float(anchor["clip_height_offset"]),
		"ground_at_seat": bool(anchor["ground_at_seat"]),
	}


func is_seat() -> bool:
	return is_seat_id(id)


func use_hint(player: Player) -> String:
	return InputSetup.with_keys("{use}: sit", player) if is_seat() else ""


func interact(player: Player) -> String:
	if is_seat():
		return player.try_sit(self)
	return ""


func emission_scale(mat_name: String) -> float:
	if mat_name == LAMP_MATERIAL:
		return LAMP_LIT if GameClock.daylight() < Habitat.LIT_BELOW else LAMP_OFF
	return 1.0
