extends "res://tests/test_base.gd"
## 3D models, rigs, LODs and the meadow kit.


func run() -> bool:
	print("3D models")
	_test_models()
	_test_vehicle_models()
	_test_luminant_hart()
	_test_glimmerstag()
	_test_buddy_model()
	_test_model_lods()
	_test_refinery_vat()
	_test_meadow_kit()
	_test_palm_wind()
	return true


## The rover, haul truck (#325) and depot (#326): footprint, node names and wheels that turn on their axles.
func _test_vehicle_models() -> void:
	var cells := {"vehicles/rover": Vector2i(2, 2), "vehicles/truck": Vector2i(2, 3), "buildings/depot": Vector2i(2, 2)}
	for key: String in cells:
		var id := key.get_file()
		var model := ModelLoader.instance("res://assets/models/%s.glb" % key)
		add_child(model)
		var box := AABB()
		var materials: Array[String] = []
		for mi in ModelLoader.mesh_instances(model):
			var bounds: AABB = mi.global_transform * mi.get_aabb()
			box = box.merge(bounds) if box.has_volume() else bounds
			for i in mi.mesh.get_surface_count():
				materials.append(mi.mesh.surface_get_material(i).resource_name)
		var half: Vector2 = Vector2(cells[key]) * Space.CELL_M / 2.0
		check(absf(box.position.y) < TYRE_TREAD_TOLERANCE_M and maxf(-box.position.x, box.end.x) <= half.x
			and maxf(-box.position.z, box.end.z) <= half.y, "%s stands on the ground inside %s cells: %s" % [id, cells[key], box])
		if id == "depot":
			check(model.find_child("lamp_yard", true, false) != null, "depot has its lamp_ anchor")
		else:
			var lamp := model.find_child("lamp_head", true, false) as Node3D
			check(lamp != null and lamp.position.z > 0.0 and materials.has("emit_headlight"),
				id + " faces +Z with an emit_headlight and a lamp_head anchor")
			for tag: String in ["fl", "fr", "rl", "rr"]:
				_check_wheel(model, id, "anim_wheel_" + tag)
		model.queue_free()


func _check_wheel(model: Node3D, id: String, wheel_name: String) -> void:
	var wheel := model.find_child(wheel_name, true, false) as Node3D
	var meshes: Array[MeshInstance3D] = [] if wheel == null else ModelLoader.mesh_instances(wheel)
	var box := AABB()
	for mi in meshes:
		var bounds: AABB = wheel.global_transform.affine_inverse() * mi.global_transform * mi.get_aabb()
		box = box.merge(bounds) if box.has_volume() else bounds
	var centre := box.get_center()
	check(not meshes.is_empty() and Vector2(centre.y, centre.z).length() < TYRE_TREAD_TOLERANCE_M,
		"%s %s turns on its axle" % [id, wheel_name])


func _check_drone_anchor(model: Node3D, anchor: String, expected: Vector3) -> void:
	var node := model.find_child(anchor, true, false) as Node3D
	check(node != null and model.to_local(node.global_position).is_equal_approx(expected), anchor + " keeps its model-space pivot")


const DEPOSIT_FOOTPRINTS_M := {"rock": Vector2(1.387, 1.009), "iron": Vector2(1.4, 1.001)}  # width, depth
const FOOTPRINT_TOLERANCE_M := 0.01


## Mineral GLBs carry one surface with baked colour and normal maps (#780).
func _check_mineral(model: Node3D, box: AABB, id: String) -> void:
	const MAX_TRIANGLES := 2600  # GAME_TRIANGLES in tools/blender/deposit_models.py
	const INDICES_PER_TRIANGLE := 3
	var meshes := ModelLoader.mesh_instances(model)
	check(absf(box.position.y) < 0.001, id + " rests on its ground pivot")
	check(meshes.size() == 1 and meshes[0].mesh.get_surface_count() == 1, id + " uses one surface")
	if meshes.is_empty() or meshes[0].mesh.get_surface_count() == 0:
		return
	var mesh := meshes[0].mesh
	var mat := mesh.surface_get_material(0) as StandardMaterial3D
	check(mat != null and mat.albedo_texture != null and mat.normal_texture != null, id + " shows its baked maps")
	var indices: PackedInt32Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	check(not indices.is_empty() and indices.size() <= MAX_TRIANGLES * INDICES_PER_TRIANGLE,
		id + " stays within the triangle budget")
	if id in DEPOSIT_FOOTPRINTS_M:  # #780: the same footprint as the faceted model it replaced
		var expected: Vector2 = DEPOSIT_FOOTPRINTS_M[id]
		check(Vector2(box.size.x, box.size.z).distance_to(expected) < FOOTPRINT_TOLERANCE_M, id + " keeps its footprint")


# Triangle counts before the #282 detail pass, measured from the exported indices.
const BUILDING_BASE_TRIANGLES := {"solar": 916, "silo": 10228, "smelter": 4660, "battery": 3808, "crate": 1872}
const BUILDING_DETAIL_LIMIT := 1.5
const SILO_FOOTPRINT := Vector2i(2, 2)
const BUILDING_ANCHORS := {"solar": "anim_panel", "silo": "lamp_pad", "smelter": "lamp_furnace", "battery": "lamp_battery"}
const GROUND_TOLERANCE_M := 0.001
const TYRE_TREAD_TOLERANCE_M := 0.02  # the tread blocks sit a little proud of the tyre


func _check_building_detail(model: Node3D, box: AABB, id: String) -> void:
	if id in BUILDING_ANCHORS:
		check(model.find_child(BUILDING_ANCHORS[id], true, false) != null, id + " keeps its effect anchor")
	var cells := SILO_FOOTPRINT if id == "silo" else Vector2i.ONE
	check(Buildings.size_of(id, 0) == cells, id + " keeps its placement footprint")
	var half_extent := cells.x * Space.CELL_M / 2.0
	check(absf(box.position.y) < GROUND_TOLERANCE_M and absf(box.position.x) <= half_extent and absf(box.end.x) <= half_extent
		and absf(box.position.z) <= half_extent and absf(box.end.z) <= half_extent, id + " fits its ground-centred footprint")
	var vertices := 0
	for part in ModelLoader.mesh_instances(model):
		vertices += part.mesh.get_faces().size()
	# get_faces returns three vertices per triangle, including shared corners.
	check(vertices <= 3 * BUILDING_BASE_TRIANGLES[id] * BUILDING_DETAIL_LIMIT, id + " stays within 1.5x its triangle count")


func _check_power_pole(model: Node3D, box: AABB) -> void:
	const HEIGHT_M := 3.92
	const WIDTH_M := 2.05
	const HANGING_M := 1.85  # the lowest cross-arm's insulators end just under 2 m
	const SLACK_M := 0.05
	var half_cell := Space.CELL_M / 2.0
	var base_fits := true
	for part in ModelLoader.mesh_instances(model):
		for point in part.mesh.get_faces():
			var at := part.global_transform * point
			if at.y < HANGING_M and maxf(absf(at.x), absf(at.z)) > half_cell:
				base_fits = false
	check(Buildings.size_of("power_pole", 0) == Vector2i.ONE and absf(box.position.y) < GROUND_TOLERANCE_M and base_fits,
		"pylon stands on the ground and only its arms stick out of its cell")
	check(absf(box.end.y - HEIGHT_M) < SLACK_M and absf(box.size.x - WIDTH_M) < SLACK_M and box.size.z <= Space.CELL_M,
		"pylon is about 3.9 m high and 2.05 m across the arms %s" % box.size)
	var glows := 0
	for part in ModelLoader.mesh_instances(model):
		for surface in part.mesh.get_surface_count():
			var material := part.get_active_material(surface) as StandardMaterial3D
			if material != null and material.emission_enabled:
				glows += 1
	check(glows == 0 and model.find_child("lamp_*", true, false) == null and ModelLoader.find_animation_player(model) == null,
		"pylon has no lamp and no baked animation")


const HOME_PROPS := ["bed_small", "table", "shelf", "bench", "planter", "lamp_post"]
const LODGE_SLOTS := {"bed_small": "slot_bed", "table": "slot_table", "shelf": "slot_shelf"}
const MAX_HABITAT_DRAW_RATIO := 1.5


func _check_home_prop(model: Node3D, id: String, box: AABB, habitat_slots: int) -> void:
	var stats := _lod_stats(model)
	check(model.find_child(id + "_body", true, false) is MeshInstance3D, id + " has its body mesh")
	check(is_zero_approx(box.position.y) and is_zero_approx(box.get_center().x)
		and is_zero_approx(box.get_center().z), id + " ground pivot at footprint centre")
	check(stats.slots <= habitat_slots * MAX_HABITAT_DRAW_RATIO, id + " within 1.5x habitat surface draws")
	if id == "lamp_post":
		check(stats.features.has("lamp_lantern") and stats.features.has("emit_lantern"), "lantern light and emission hooks")
	if not LODGE_SLOTS.has(id):
		check(maxf(box.size.x, box.size.z) <= Space.CELL_M, id + " fits one decor cell")


func _check_lodge_furniture(lodge: Node3D) -> void:
	var half_size := Vector2(Buildings.size_of("lodge", 0)) * Space.CELL_M / 2.0
	var floor_rect := Rect2(-half_size, 2.0 * half_size)
	var occupied: Array[Rect2] = []
	for id: String in LODGE_SLOTS:
		var slot := lodge.find_child(LODGE_SLOTS[id], true, false) as Node3D
		if slot == null:
			continue  # Missing anchors are reported by _check_home_tier.
		var prop := ModelLoader.instance("res://assets/models/buildings/%s.glb" % id)
		slot.add_child(prop)
		var bounds: AABB = _lod_stats(prop).bounds
		var footprint := Rect2(bounds.position.x, bounds.position.z, bounds.size.x, bounds.size.z)
		check(floor_rect.encloses(footprint), id + " fits its Lodge slot")
		for other in occupied:
			check(not other.intersects(footprint), id + " clears adjacent furniture")
		occupied.append(footprint)
		prop.free()


func _check_home_tier(model: Node3D, id: String, habitat_slots: int) -> void:
	var stats := _lod_stats(model)
	var bounds: AABB = stats.bounds
	var half_size := Vector2(Buildings.size_of(id.trim_prefix("habitat_"), 0)) * Space.CELL_M / 2.0
	check(bounds.position.x >= -half_size.x and bounds.end.x <= half_size.x
		and bounds.position.z >= -half_size.y and bounds.end.z <= half_size.y
		and is_zero_approx(bounds.position.y), id + " grounded inside its centred footprint")
	check(stats.slots <= habitat_slots * MAX_HABITAT_DRAW_RATIO, id + " within 1.5x habitat surface draws")
	var door := model.find_child("door", true, false) as MeshInstance3D
	var centre: Vector3 = door.global_transform * door.get_aabb().get_center() if door != null else Vector3.ZERO
	if id == "habitat_lodge":
		# The first column of the three-cell Lodge is one cell left of its pivot.
		check(is_equal_approx(centre.x, -Space.CELL_M) and centre.z > 0, "Lodge door aligns with the front-left cell")
	else:
		check(is_zero_approx(centre.x) and centre.z > 0, id + " front centre door")
	check(stats.features.has("emit_window") and stats.features.has("lamp_porch"), id + " window and porch light hooks")
	if id == "habitat_lodge":
		for slot in ["slot_bed", "slot_table", "slot_shelf"]:
			var anchor := model.find_child(slot, true, false)
			check(anchor is Node3D and not anchor is MeshInstance3D, "lodge furniture anchor " + slot)


## Every deposit, tree, building and the drone has a glTF model that loads and is a sane size.
func _test_bulletin_board() -> void:
	check(FileAccess.file_exists("res://docs/art-direction/mockups/304.jpg"), "approved bulletin board mockup is present")
	var board := ModelLoader.instance("res://assets/models/buildings/bulletin_board.glb")
	add_child(board)
	var notes := board.find_children("note_*", "MeshInstance3D", true, false)
	check(notes.size() == 3 and board.find_child("note_1") is MeshInstance3D
		and board.find_child("note_2") is MeshInstance3D and board.find_child("note_3") is MeshInstance3D,
		"bulletin board loads with three separate note meshes")
	var stats := _lod_stats(board)
	var bounds: AABB = stats.bounds
	check(is_zero_approx(bounds.position.y) and is_zero_approx(bounds.get_center().x)
		and is_zero_approx(bounds.get_center().z) and bounds.size.x <= Space.CELL_M
		and bounds.size.z > Space.CELL_M and bounds.size.z <= 2 * Space.CELL_M,
		"bulletin board stands on the ground centred in its 1x2 footprint (one cell X, two Z)")
	board.free()
	var crate := ModelLoader.instance("res://assets/models/buildings/crate.glb")
	add_child(crate)
	const DRAW_BUDGET := 1.5
	check(stats.slots <= DRAW_BUDGET * _lod_stats(crate).slots, "bulletin board draw surfaces stay within 1.5x the crate")
	crate.free()


func _test_fishing_models() -> void:
	const DRAW_BUDGET := 1.5
	check(FileAccess.file_exists("res://docs/art-direction/mockups/305.jpg"), "approved fishing mockup is present")
	var crate := ModelLoader.instance("res://assets/models/buildings/crate.glb")
	add_child(crate)
	var budget: float = DRAW_BUDGET * _lod_stats(crate).slots
	crate.free()
	var items := ["fishing_rod", "fishing_float"]
	for species: String in Items.FISH:
		items.append("fish_" + species)
	for item: String in items:
		var model := ModelLoader.instance("res://assets/models/items/%s.glb" % item)
		add_child(model)
		var stats := _lod_stats(model)
		var bounds: AABB = stats.bounds
		check(stats.triangles > 0 and stats.features.is_empty(), item + " loads as a static mesh")
		check(is_zero_approx(bounds.position.y) and is_zero_approx(bounds.get_center().x)
			and is_zero_approx(bounds.get_center().z), item + " stands centred on the ground")
		check(stats.slots <= budget, item + " draw surfaces stay within 1.5x the crate")
		model.free()


func _test_wind_turbine_model() -> void:
	const FOOTPRINT := 2 * Space.CELL_M
	const HEIGHT := 5 * Space.CELL_M
	const DRAW_BUDGET := 1.5
	check(FileAccess.file_exists("res://docs/art-direction/mockups/238.jpg"), "approved wind turbine mockup is present")
	var turbine := ModelLoader.instance("res://assets/models/buildings/wind_turbine.glb")
	add_child(turbine)
	var rotor := turbine.find_child("anim_rotor", true, false) as Node3D
	check(rotor != null and rotor.position.y > 0, "wind turbine loads with anim_rotor at the hub")
	var stats := _lod_stats(turbine)
	var bounds: AABB = stats.bounds
	check(is_zero_approx(bounds.position.y) and is_zero_approx(bounds.get_center().x)
		and is_zero_approx(bounds.get_center().z) and bounds.size.x <= FOOTPRINT
		and bounds.size.z <= FOOTPRINT and is_equal_approx(bounds.size.y, HEIGHT),
		"wind turbine stands centred on the ground within 2x2 cells and reaches five cells")
	turbine.free()
	var solar := ModelLoader.instance("res://assets/models/buildings/solar.glb")
	add_child(solar)
	check(stats.slots <= DRAW_BUDGET * _lod_stats(solar).slots, "wind turbine draw surfaces stay within 1.5x solar")
	solar.free()


func _test_beacon_model() -> void:
	const DRAW_BUDGET := 1.5
	check(FileAccess.file_exists("res://docs/art-direction/mockups/238.jpg"), "approved beacon mockup is present")
	var beacon := ModelLoader.instance("res://assets/models/buildings/beacon.glb")
	add_child(beacon)
	var stats := _lod_stats(beacon)
	var bounds: AABB = stats.bounds
	var lamp := beacon.find_child("lamp_beacon", true, false) as Node3D
	var ring := beacon.find_child("emit_ring", true, false) as MeshInstance3D
	check(ring != null and stats.features.has("emit_ring"), "beacon loads with an emit_ring mesh and material")
	check(lamp != null and ring != null and lamp.global_position.y > ring.global_position.y
		and bounds.has_point(lamp.global_position), "lamp_beacon sits above the ring inside the beacon")
	check(is_zero_approx(bounds.position.y) and is_zero_approx(bounds.get_center().x)
		and is_zero_approx(bounds.get_center().z) and bounds.size.x <= Space.CELL_M
		and bounds.size.z <= Space.CELL_M, "beacon stands centred on the ground within one cell")
	beacon.free()
	var crate := ModelLoader.instance("res://assets/models/buildings/crate.glb")
	add_child(crate)
	check(stats.slots <= DRAW_BUDGET * _lod_stats(crate).slots, "beacon draw surfaces stay within 1.5x the crate")
	crate.free()


## The geothermal tap and hot spring (#335): runtime hooks, footprint and draw cost.
func _test_geothermal_models() -> void:
	const DRAW_BUDGET := 1.5
	const CELLS := {"geothermal_tap": 2, "hot_spring": 3}
	const HOOKS := {"geothermal_tap": ["anim_fan", "lamp_status"], "hot_spring": ["emit_steam", "lamp_*"]}
	# Godot metres. The game turns and lights these nodes at their origin.
	const PIVOTS := {
		"geothermal_tap": {"anim_fan": Vector3(-0.88, 0.81, -0.12), "anim_fan_2": Vector3(0.88, 0.81, -0.12),
			"lamp_status": Vector3(0, 0.72, 0.8), "emit_steam": Vector3(0, 1.82, 0)},
		"hot_spring": {"lamp_lantern": Vector3(1.35, 1.17, 1.55), "emit_steam": Vector3(0, 0.16, 0)}}
	var silo := ModelLoader.instance("res://assets/models/buildings/silo.glb")
	add_child(silo)
	var silo_stats := _lod_stats(silo)
	silo.free()
	for id: String in CELLS:
		var model := ModelLoader.instance("res://assets/models/buildings/%s.glb" % id)
		add_child(model)
		for hook: String in HOOKS[id]:
			check(model.find_child(hook, true, false) is Node3D, "%s loads with %s" % [id, hook])
		for pivot: String in PIVOTS[id]:
			var node := model.find_child(pivot, true, false) as Node3D
			var expected: Vector3 = PIVOTS[id][pivot]
			check(node != null and node.global_position.is_equal_approx(expected), "%s %s has its origin at %s" % [id, pivot, expected])
			if node != null and pivot.begins_with("anim_"):
				var bar := ModelLoader.mesh_instances(node)
				check(bar.size() == 1 and (bar[0].global_transform * bar[0].get_aabb()).get_center().is_equal_approx(expected),
					"%s %s turns its bar on the spot" % [id, pivot])
		var stats := _lod_stats(model)
		var bounds: AABB = stats.bounds
		var half: float = CELLS[id] * Space.CELL_M / 2.0
		check(absf(bounds.position.y) < GROUND_TOLERANCE_M and maxf(-bounds.position.x, bounds.end.x) <= half
			and maxf(-bounds.position.z, bounds.end.z) <= half,
			"%s stands on the ground within %dx%d cells: %s" % [id, CELLS[id], CELLS[id], bounds])
		check(stats.slots <= DRAW_BUDGET * silo_stats.slots and stats.triangles <= DRAW_BUDGET * silo_stats.triangles,
			"%s costs at most 1.5x the silo: %d surfaces and %d triangles against %d and %d"
			% [id, stats.slots, stats.triangles, silo_stats.slots, silo_stats.triangles])
		model.free()


## Split Gantry (#1201) switches whole meshes as deliveries arrive. The rotor and lens appear with their parts.
func _test_spire_model() -> void:
	const PARTS := 33
	const HALF_FOOTPRINT := 1.5 * Space.CELL_M
	var model := ModelLoader.instance(Buildings.DEFS[SignalSpire.ID].model)
	add_child(model)
	var stats := _lod_stats(model)
	var bounds: AABB = stats.bounds
	var stages := ["stage_broken", "stage_base"]
	for i in range(1, PARTS + 1):
		stages.append("part_%02d" % i)
	var missing := stages.filter(func(id: String) -> bool: return model.find_child(id, true, false) == null)
	check(missing.is_empty() and absf(bounds.position.y) < GROUND_TOLERANCE_M
		and maxf(-bounds.position.x, bounds.end.x) <= HALF_FOOTPRINT and maxf(-bounds.position.z, bounds.end.z) <= HALF_FOOTPRINT,
		"spire stands within 3x3 cells with both stages and all 33 parts: %s, missing %s" % [bounds, missing])
	var ring := model.find_child("anim_ring", true, false)
	var lens := model.find_child("emit_lens", true, false)
	check(ring != null and ring.get_parent().name.begins_with("part_") and lens is MeshInstance3D
		and lens.get_parent().name.begins_with("part_") and stats.features.has("emit_lens")
		and stats.features.has("emit_lamp") and stats.features.has("lamp_door"),
		"spire retains the turning ring, lens and door lamp hooks")
	var overlaps := _coplanar_overlaps(model)
	check(overlaps.is_empty(), "no two spire surfaces share a plane: %s" % [overlaps])
	model.free()


## The kitchen (#939): hooks, a fan that turns on the spot, footprint, draw cost and no surfaces that flicker.
func _test_kitchen_model() -> void:
	const PIVOTS := {"anim_fan": Vector3(-0.62, 1.765, -0.66), "emit_steam": Vector3(0.66, 2.37, -0.78),
		"lamp_fire": Vector3(0, 1.12, -0.05)}  # Godot metres
	const MOCKUP_TRIANGLES := 19100
	const MOCKUP_MATERIALS := 20
	const FAR_FEWER := 0.5  # share of the mockup
	const DRAW_BUDGET := 1.5
	for shot: String in ["b_game", "b_side", "scale"]:
		check(FileAccess.file_exists("res://docs/art-direction/mockups/939-kitchen_%s.png" % shot), "approved kitchen mockup is present: " + shot)
	var kitchen := ModelLoader.instance("res://assets/models/buildings/kitchen.glb")
	add_child(kitchen)
	for hook: String in PIVOTS:
		var node := kitchen.find_child(hook, true, false) as Node3D
		check(node != null and node.global_position.is_equal_approx(PIVOTS[hook]), "kitchen loads with %s at %s" % [hook, PIVOTS[hook]])
	var fan := kitchen.find_child("anim_fan", true, false) as MeshInstance3D
	var fan_centre := fan.get_aabb().get_center() if fan != null else Vector3.INF
	check(kitchen.find_children("anim_*", "", true, false).size() == 1 and Vector2(fan_centre.x, fan_centre.z).length() < GROUND_TOLERANCE_M,
		"kitchen fan is one node that turns round its own centre")
	var stats := _lod_stats(kitchen)
	var bounds: AABB = stats.bounds
	var half := Space.CELL_M  # half of the two-cell footprint
	check(absf(bounds.position.y) < GROUND_TOLERANCE_M and maxf(-bounds.position.x, bounds.end.x) <= half
		and maxf(-bounds.position.z, bounds.end.z) <= half, "kitchen stands on the ground within 2x2 cells: %s" % bounds)
	var materials := {}
	for mi in ModelLoader.mesh_instances(kitchen):
		for surface in mi.mesh.get_surface_count():
			materials[mi.mesh.surface_get_material(surface).resource_name] = true
	check(stats.triangles <= FAR_FEWER * MOCKUP_TRIANGLES and materials.size() <= FAR_FEWER * MOCKUP_MATERIALS,
		"kitchen has %d triangles and %d materials, at most half of the mockup" % [stats.triangles, materials.size()])
	var overlaps := _coplanar_overlaps(kitchen)
	check(overlaps.is_empty(), "no two kitchen surfaces share a plane: %s" % [overlaps])
	var flush := MeshInstance3D.new()
	flush.mesh = BoxMesh.new()
	flush.position.y = 0.09 - 0.5  # the 1 m box ends at the top of the plinth, 0.09 m up
	kitchen.add_child(flush)
	check(not _coplanar_overlaps(kitchen).is_empty(), "the shared plane check notices a box laid flush with the kitchen's plinth")
	kitchen.free()
	var silo := ModelLoader.instance("res://assets/models/buildings/silo.glb")
	add_child(silo)
	var silo_stats := _lod_stats(silo)
	silo.free()
	check(stats.slots <= DRAW_BUDGET * silo_stats.slots and stats.triangles <= DRAW_BUDGET * silo_stats.triangles,
		"kitchen costs at most 1.5x the silo: %d surfaces and %d triangles against %d and %d"
		% [stats.slots, stats.triangles, silo_stats.slots, silo_stats.triangles])


## Places where two triangles of `model` lie in one plane (either side) and overlap, which flickers on screen. Hidden ones count too.
func _coplanar_overlaps(model: Node3D) -> Array[Vector3]:
	const PLANE_GAP_M := 0.0025  # surfaces closer than this count as one plane
	const MIN_AREA_M2 := 0.0001  # a square centimetre
	const NORMAL_STEP := 0.01
	var by_normal := {}  # snapped normal -> [distance from the origin, corners] per triangle
	for mi in ModelLoader.mesh_instances(model):
		var points := mi.mesh.get_faces()
		for i in range(0, points.size(), 3):
			var corners := PackedVector3Array([mi.global_transform * points[i], mi.global_transform * points[i + 1], mi.global_transform * points[i + 2]])
			var normal := (corners[1] - corners[0]).cross(corners[2] - corners[0]).normalized()
			if normal.snappedf(NORMAL_STEP) < -normal.snappedf(NORMAL_STEP):  # both sides of a plane share one key
				normal = -normal
			if normal != Vector3.ZERO:
				by_normal.get_or_add(normal.snappedf(NORMAL_STEP), []).append([normal.dot(corners[0]), corners])
	var found: Array[Vector3] = []
	for normal: Vector3 in by_normal:
		var triangles: Array = by_normal[normal]
		triangles.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var flat := Basis(Quaternion(normal.normalized(), Vector3.BACK))  # turns the plane into x and y
		for i in triangles.size():
			for j in range(i + 1, triangles.size()):
				if triangles[j][0] - triangles[i][0] > PLANE_GAP_M:
					break
				if _overlap_area(flat, triangles[i][1], triangles[j][1]) > MIN_AREA_M2:
					found.append((triangles[i][1] as PackedVector3Array)[0])
	return found


func _overlap_area(flat: Basis, a: PackedVector3Array, b: PackedVector3Array) -> float:
	var outlines: Array[PackedVector2Array] = []
	for corners: PackedVector3Array in [a, b]:
		var outline := PackedVector2Array()
		for corner in corners:
			var turned := flat * corner
			outline.append(Vector2(turned.x, turned.y))
		outlines.append(outline)
	var area := 0.0
	for piece in Geometry2D.intersect_polygons(outlines[0], outlines[1]):
		for i in piece.size():
			area += piece[i].cross(piece[(i + 1) % piece.size()]) / 2.0  # shoelace formula
	return absf(area)

## The observatory (#334): footprint, a dome that turns clear of the collar and draw cost.
func _test_observatory_model() -> void:
	const DRAW_BUDGET := 1.5
	const FOOTPRINT := 3 * Space.CELL_M
	const HEIGHT_M := 4.10
	const HEIGHT_SLACK_M := 0.02
	const PIVOT := Vector3(0, 2.18, 0)
	const COLLAR_RADIUS_M := 1.80  # the still collar and ladder start here, so the turning dome stays inside it
	var model := ModelLoader.instance("res://assets/models/buildings/observatory.glb")
	add_child(model)
	var stats := _lod_stats(model)
	var bounds: AABB = stats.bounds
	check(absf(bounds.position.y) < GROUND_TOLERANCE_M and maxf(-bounds.position.x, bounds.end.x) <= FOOTPRINT / 2.0
		and maxf(-bounds.position.z, bounds.end.z) <= FOOTPRINT / 2.0 and absf(bounds.end.y - HEIGHT_M) < HEIGHT_SLACK_M,
		"observatory stands on the ground within 3x3 cells and is 4.1 m high: %s" % bounds)
	var dome := model.find_child("anim_dome", true, false) as MeshInstance3D
	check(dome != null and dome.global_position.is_equal_approx(PIVOT), "observatory loads with anim_dome turning about %s" % PIVOT)
	var reach := 0.0
	if dome != null:
		for point in dome.mesh.get_faces():
			reach = maxf(reach, Vector2(point.x, point.z).length())
	check(reach > 0.0 and reach < COLLAR_RADIUS_M, "anim_dome turns inside the collar: %.3f m" % reach)
	var sibling := _model_stats("buildings/grow_dome")
	check(stats.slots <= DRAW_BUDGET * sibling.slots and stats.triangles <= DRAW_BUDGET * sibling.triangles,
		"observatory costs at most 1.5x the grow dome: %d surfaces and %d triangles against %d and %d"
		% [stats.slots, stats.triangles, sibling.slots, sibling.triangles])
	model.free()


## The garden plot and its crops (#327): footprint, the nine crop models and draw cost.
func _test_garden_models() -> void:
	const DRAW_BUDGET := 1.5
	const PLANTS := GardenPlot.PLANT_ROWS * GardenPlot.PLANT_ROWS
	check(FileAccess.file_exists("res://docs/art-direction/mockups/327-plot_grid.png")
		and FileAccess.file_exists("res://docs/art-direction/mockups/327-plot_scale.png"), "approved garden mockups are present")
	var dome := _model_stats("buildings/grow_dome")
	var bed := _model_stats("buildings/garden_plot")
	var bounds: AABB = bed.bounds
	var half := Space.CELL_M  # half of the two-cell footprint
	check(absf(bounds.position.y) < GROUND_TOLERANCE_M and maxf(-bounds.position.x, bounds.end.x) <= half
		and maxf(-bounds.position.z, bounds.end.z) <= half, "garden plot stands on the ground within 2x2 cells: %s" % bounds)
	for crop: String in Crops.CROPS:
		var by_stage := {}
		for stage: String in [GardenPlot.STAGE_SEED, GardenPlot.STAGE_SPROUT, GardenPlot.STAGE_RIPE]:
			by_stage[stage] = _model_stats("crops/crop_%s_%s" % [crop, stage])
		var tops: Array = by_stage.values().map(func(stats: Dictionary) -> float: return (stats.bounds as AABB).end.y)
		check(tops[0] > 0.0 and tops[1] > tops[0] and tops[2] > tops[1], "%s has three models, each taller than the last: %s m" % [crop, tops])
		var ripe: Dictionary = by_stage[GardenPlot.STAGE_RIPE]
		var slots: int = bed.slots + ripe.slots
		var triangles: int = bed.triangles + PLANTS * ripe.triangles
		check(slots <= DRAW_BUDGET * dome.slots and triangles <= DRAW_BUDGET * dome.triangles,
			"a plot of ripe %s costs at most 1.5x the grow dome: %d surfaces and %d triangles against %d and %d"
			% [crop, slots, triangles, dome.slots, dome.triangles])


## `_lod_stats` of the model file `id` ("buildings/silo").
func _model_stats(id: String) -> Dictionary:
	var model := ModelLoader.instance(PerfReport.MODEL_PATH % id)
	add_child(model)
	var stats := _lod_stats(model)
	model.free()
	return stats


## The bare vent (#242): glowing crack, 2x2 footprint and draw cost against the tap that covers it.
func _test_vent_model() -> void:
	const DRAW_BUDGET := 1.5
	const REACH_M := 1.4
	const LOW_M := 0.4  # a vent stays a low feature of the ground
	var tap := ModelLoader.instance("res://assets/models/buildings/geothermal_tap.glb")
	add_child(tap)
	var tap_stats := _lod_stats(tap)
	tap.free()
	var vent := ModelLoader.instance(VentView.MODEL)
	add_child(vent)
	var stats := _lod_stats(vent)
	var bounds: AABB = stats.bounds
	var lava := vent.find_child("emit_lava", true, false) as MeshInstance3D
	var lava_glows := lava != null and range(lava.mesh.get_surface_count()).all(func(i: int) -> bool:
		var mat := lava.mesh.surface_get_material(i) as StandardMaterial3D
		return mat.resource_name.begins_with("emit_") and mat.emission_enabled)
	check(lava_glows and vent.find_child(VentView.STEAM_NODE, true, false) is Node3D,
		"the vent model loads with a glowing emit_lava and its emit_steam")
	check(maxf(-bounds.position.x, bounds.end.x) <= REACH_M and maxf(-bounds.position.z, bounds.end.z) <= REACH_M
		and bounds.position.y <= 0.0 and bounds.end.y > 0.0 and bounds.end.y <= LOW_M,
		"the vent sits in the ground within its 2x2 cells and stays low: %s" % bounds)
	check(stats.slots <= DRAW_BUDGET * tap_stats.slots and stats.triangles <= DRAW_BUDGET * tap_stats.triangles,
		"the vent costs at most 1.5x the tap: %d surfaces and %d triangles against %d and %d"
		% [stats.slots, stats.triangles, tap_stats.slots, tap_stats.triangles])
	vent.free()


## The ruin ring and glowing grotto (#333): hooks, 3x3 footprint, height and draw cost.
func _test_poi_models() -> void:
	const DRAW_BUDGET := 1.5
	const CELLS := 3
	const HEIGHTS := {"poi_ruin_ring": 1.95, "poi_grotto": 2.1}  # docs/art-direction/mockups/333/spec.md
	const HEIGHT_TOLERANCE_M := 0.05
	var silo := _model_stats("buildings/silo")
	for id: String in HEIGHTS:
		var model := ModelLoader.instance(PerfReport.MODEL_PATH % ("buildings/" + id))
		add_child(model)
		var crystal := model.find_child("emit_crystal", true, false) as MeshInstance3D
		var glows := crystal != null and range(crystal.mesh.get_surface_count()).all(func(i: int) -> bool:
			var mat := crystal.mesh.surface_get_material(i) as StandardMaterial3D
			return mat.resource_name == "emit_crystal" and mat.emission_enabled)
		check(glows, id + " loads with a glowing emit_crystal")
		if id == "poi_grotto":
			check(model.find_child("lamp_grotto", true, false) is Node3D, id + " keeps its lamp_grotto anchor")
		var stats := _lod_stats(model)
		var bounds: AABB = stats.bounds
		var half := CELLS * Space.CELL_M / 2.0
		check(absf(bounds.position.y) < GROUND_TOLERANCE_M and maxf(-bounds.position.x, bounds.end.x) <= half
			and maxf(-bounds.position.z, bounds.end.z) <= half and absf(bounds.end.y - HEIGHTS[id]) < HEIGHT_TOLERANCE_M,
			"%s stands on the ground within 3x3 cells at its spec height: %s" % [id, bounds])
		check(stats.slots <= DRAW_BUDGET * silo.slots and stats.triangles <= DRAW_BUDGET * silo.triangles,
			"%s costs at most 1.5x the silo: %d surfaces and %d triangles against %d and %d"
			% [id, stats.slots, stats.triangles, silo.slots, silo.triangles])
		model.free()


## The two colony points of interest (#332): 3x3 cells, on the ground, and no costlier to draw than the silo.
func _test_colony_poi_models() -> void:
	const HALF_M := 1.5 * Space.CELL_M
	const HEIGHTS_M := {"poi_wreck": Vector2(1.5, 2.1), "poi_survey_station": Vector2(2.7, 3.0)}
	var silo := _model_stats("buildings/silo")
	for id: String in HEIGHTS_M:
		var path := "res://assets/models/buildings/%s.glb" % id
		check(ResourceLoader.exists(path), id + " loads")
		if not ResourceLoader.exists(path):
			continue
		var stats := _model_stats("buildings/" + id)
		var bounds: AABB = stats.bounds
		var heights: Vector2 = HEIGHTS_M[id]
		check(absf(bounds.position.y) < GROUND_TOLERANCE_M and bounds.end.y >= heights.x and bounds.end.y <= heights.y
			and maxf(-bounds.position.x, bounds.end.x) <= HALF_M and maxf(-bounds.position.z, bounds.end.z) <= HALF_M,
			"%s stands on the ground within 3x3 cells: %s" % [id, bounds])
		check(stats.slots <= silo.slots and stats.triangles <= silo.triangles * 3 / 2,
			"%s costs %d surfaces and %d triangles against the silo's %d and %d"
			% [id, stats.slots, stats.triangles, silo.slots, silo.triangles])
	var station := ModelLoader.instance("res://assets/models/buildings/poi_survey_station.glb")
	var led := station.find_child("emit_console", true, false) as MeshInstance3D
	check(led != null and (led.mesh.surface_get_material(0) as StandardMaterial3D).emission_enabled,
		"poi_survey_station keeps its dim emit_console")
	station.free()


func _test_models() -> void:
	_test_poi_models()
	_test_colony_poi_models()
	_test_garden_models()
	_test_fishing_models()
	_test_bulletin_board()
	_test_wind_turbine_model()
	_test_beacon_model()
	_test_geothermal_models()
	_test_spire_model()
	_test_kitchen_model()

	_test_observatory_model()
	_test_vent_model()
	check(FileAccess.file_exists("res://docs/art-direction/mockups/177.jpg"), "approved home tier mockup is present")
	var habitat := ModelLoader.instance("res://assets/models/buildings/habitat.glb")
	add_child(habitat)
	var habitat_slots: int = _lod_stats(habitat).slots
	habitat.free()
	check(FileAccess.file_exists("res://docs/art-direction/mockups/281.jpg"), "approved rock mockup is present")
	check(FileAccess.file_exists("res://docs/art-direction/mockups/282.jpg"), "approved building detail mockup is present")
	var paths: Array[String] = []
	for t: String in Items.DEPOSITS:
		paths.append(Items.model_path(t))
		if Items.is_tree(t):
			paths.append(Items.model_path(t).replace(".glb", "_lod.glb"))
	for v in Items.VARIANTS:
		paths.append(Items.model_path("plant", v))
		if v > 0:
			paths.append(Items.model_path("rock", v))
	check(paths.has("res://assets/models/deposits/rock.glb") and paths.has("res://assets/models/deposits/rock_teal.glb")
		and paths.has("res://assets/models/deposits/rock_brown.glb"), "rock variants include grey, teal and brown")
	for b: String in Buildings.DEFS:
		if Buildings.DEFS[b].has("model"):  # no "model" = code-built stopgap (see _test_building_data)
			paths.append(Buildings.DEFS[b].model)
	for prop: String in HOME_PROPS:
		paths.append("res://assets/models/buildings/%s.glb" % prop)
	paths.append("res://assets/models/buildings/habitat_cottage.glb")
	paths.append("res://assets/models/buildings/habitat_lodge.glb")
	paths.append("res://assets/models/buildings/power_cable.glb")
	paths.append("res://assets/models/buildings/power_unlinked.glb")
	paths.append("res://assets/models/buildings/power_run.glb")
	paths.append(Buildings.DRONE_MODEL)
	paths.append(Characters.MODEL)
	for path in paths:
		check(ResourceLoader.exists(path), "model exists: " + path)
		if not ResourceLoader.exists(path):
			continue
		var m := ModelLoader.instance(path)
		# Mesh global transforms include parent scaling only inside the scene tree.
		add_child(m)
		var box := AABB()
		for mi in ModelLoader.mesh_instances(m):
			var bounds: AABB = mi.global_transform * mi.get_aabb()
			box = box.merge(bounds) if box.has_volume() else bounds
		check(box.size.y > 0.1 and box.size.y < 8.0 and maxf(box.size.x, box.size.z) < 6.0, "model size in metres: %s %s" % [path.get_file(), box.size])
		var id := path.get_file().get_basename()
		if id in BUILDING_BASE_TRIANGLES:
			_check_building_detail(m, box, id)
		elif id in ["habitat_cottage", "habitat_lodge"]:
			_check_home_tier(m, id, habitat_slots)
			if id == "habitat_lodge":
				_check_lodge_furniture(m)
		elif id in HOME_PROPS:
			_check_home_prop(m, id, box, habitat_slots)
		elif id == "power_pole":
			_check_power_pole(m, box)
		elif id == "power_cable":
			check(is_zero_approx(box.position.z) and is_equal_approx(box.end.z, 1.0) and box.position.y < -box.end.y,
				"cable starts at the origin and droops over one metre along +Z")
		elif id == "power_run":
			check(is_equal_approx(box.end.z, 1.0) and absf(box.position.x + box.end.x) < GROUND_TOLERANCE_M,
				"ground cable runs one metre along +Z, centred on its axis")
		elif id == "power_junction":
			check(absf(box.position.y) < GROUND_TOLERANCE_M and is_equal_approx(box.end.y, 1.0) and box.size.x < Space.CELL_M,
				"junction post stands on the ground, one metre high, inside its cell")
		elif id == "power_unlinked":
			check(absf(box.position.y) < GROUND_TOLERANCE_M and box.size.x < Space.CELL_M and box.size.y < Space.CELL_M,
				"unlinked marker has a grounded pivot and fits within one cell")
		elif id == "drone_hub":
			check(Buildings.size_of(id, 0) == Vector2i.ONE, "drone hub occupies one cell")
			_check_drone_anchor(m, "lamp_hub", Vector3(0, 1.4, -0.1))
		elif id == "drone":
			_check_drone_anchor(m, "lamp_drone", Vector3(0, 0, 0.2))
			# Preserve the exported order in Godot metres, front pair first.
			const ROTOR_PIVOTS := [Vector3(-0.28, 0.1, 0.28), Vector3(0.28, 0.1, 0.28),
				Vector3(-0.28, 0.1, -0.28), Vector3(0.28, 0.1, -0.28)]
			for i in ROTOR_PIVOTS.size():
				_check_drone_anchor(m, "anim_rotor_%d" % i, ROTOR_PIVOTS[i])
			var eye := m.find_child("eye", true, false) as MeshInstance3D
			var material := eye.get_active_material(0) if eye != null else null
			check(material != null and material.resource_name == "emit_drone_eye", "drone eye emission material")
		if (id in Items.DEPOSIT_SHEET and id != "plant") or id in ["rock_teal", "rock_brown"]:
			_check_mineral(m, box, id)
		m.free()
	var colonist := ModelLoader.instance(Characters.MODEL)
	add_child(colonist)
	var ap := ModelLoader.find_animation_player(colonist)
	check(ap != null, "colonist has an AnimationPlayer")
	if ap != null:
		for a in Characters.ANIMATIONS:
			check(ap.has_animation(a), "colonist animation: " + a)
		_check_colonist_rig(colonist, ap)
		_check_colonist_carry(ModelLoader.find_skeleton(colonist), ap)
		_check_species(ap, habitat_slots)
	_check_colonist_suit(colonist)
	ModelLoader.tint_colonist(colonist, Color.WHITE, Color.WHITE)
	var visor_checked := false
	for mi in ModelLoader.mesh_instances(colonist):
		for i in mi.mesh.get_surface_count():
			var base := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if base == null or not base.resource_name.begins_with("tint_visor"):
				continue
			var glass := mi.get_surface_override_material(i) as StandardMaterial3D
			visor_checked = glass != null
			check(glass != null and glass.metallic <= ModelLoader.VISOR_METALLIC + 0.001, "the tinted visor is not a full mirror")
			check(glass != null and glass.emission_enabled, "the tinted visor glows faintly in its blue")
	check(visor_checked, "the colonist has a tinted visor surface")
	colonist.free()


## #116 budgets use the original GLB at full detail, before Godot generates its LODs.
const COLONIST_FPS := 60
const JOINT_TOLERANCE := 0.005  # metres, below one pixel at gameplay zoom
const SETTLER_CLIPS: Array[String] = ["idle_a", "idle_b", "sleep", "eat", "garden", "carry", "sit", "wave", "cheer"]


func _test_buddy_model() -> void:
	var model := ModelLoader.instance("res://assets/models/characters/buddy_bot.glb")
	var bob := model.find_child("anim_bob", true, false) as Node3D
	var visor := model.find_child("emit_visor", true, false) as MeshInstance3D
	var player := ModelLoader.find_animation_player(model)
	check(bob != null and visor != null and bob.is_ancestor_of(visor)
		and visor.get_active_material(0) != null and visor.get_active_material(0).resource_name == "emit_visor",
		"Buddy bot loads with anim_bob and its emit_visor mesh and material")
	check(player != null and player.has_animation("happy") and player.has_animation("shiver"),
		"Buddy bot exposes happy and shiver poses")
	model.free()


func _test_luminant_hart() -> void:
	const HART := preload("res://tests/hart_demo.gd")
	const STANDING_HEIGHT := 5.0 # 2.5 standing colonists, including the crown
	var model := ModelLoader.instance(HART.MODEL)
	add_child(model)
	var ap := ModelLoader.find_animation_player(model)
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	var rig: Skeleton3D = skeletons.front() if skeletons.size() == 1 else null
	var meshes := ModelLoader.mesh_instances(model)
	var loaded := ap != null and rig != null and not meshes.is_empty() and meshes[0].skin != null
	check(loaded, "Hart loads with a skinned model and animation player")
	if not loaded:
		model.free()
		return
	var bounds := meshes[0].get_aabb()
	check(absf(bounds.position.y) < 0.01 and absf(bounds.end.y - STANDING_HEIGHT) < 0.1, "Hart is grounded at 2.5 colonists tall")
	var channels := {}
	for mesh in meshes:
		for surface in mesh.mesh.get_surface_count():
			var material := mesh.mesh.surface_get_material(surface) as StandardMaterial3D
			if material != null and material.emission_enabled:
				channels[material.resource_name] = true
	check(channels.has_all(["emit_iris", "emit_tracery", "emit_crystal", "emit_amethyst"]), "Hart eye, marking and crown emission can be controlled separately")
	for side: String in ["r", "l"]:
		for part: String in ["neck_%s", "nape_%s", "head_%s", "ear_%s_r", "ear_%s_l", "hoof_front_%s", "hoof_rear_%s"]:
			var joint := "anim_" + part % side
			if rig.find_bone(joint) < 0:
				check(false, "Hart joint missing " + joint)
				model.free()
				return
	for clip in HART.CLIPS:
		if not ap.has_animation(clip):
			check(false, "Hart clip missing " + clip)
			model.free()
			return
		ap.play(clip)
		ap.advance(0.1)
		check(ap.is_playing() and ap.current_animation == clip and ap.get_animation(clip).loop_mode == Animation.LOOP_LINEAR, "Hart plays and loops " + clip)
	_check_hart_contacts(rig, ap)
	ap.play("grazing")
	ap.advance(0.0)
	var start := _joint_position(rig, "anim_head_l")
	var lookout := rig.find_bone("anim_head_r")
	var facing := rig.get_bone_global_pose(lookout).basis
	var ear := rig.find_bone("anim_ear_r_l")
	var ear_start := rig.get_bone_pose_rotation(ear)
	ap.advance(ap.current_animation_length * 0.5)
	var feeding := _joint_position(rig, "anim_head_l")
	var watching := _joint_position(rig, "anim_head_r")
	check(start.y - feeding.y > 2.0 and watching.y - feeding.y > 2.0, "Hart lowers one neck independently to graze")
	check(facing.z.angle_to(rig.get_bone_global_pose(lookout).basis.z) > deg_to_rad(15), "Hart lookout turns while the other head feeds")
	check(ear_start.angle_to(rig.get_bone_pose_rotation(ear)) > deg_to_rad(5), "Hart ear moves relative to its head")
	model.free()


func _check_hart_contacts(rig: Skeleton3D, ap: AnimationPlayer) -> void:
	const ANKLE_HEIGHT := 0.22
	const STRIDES := {"walk": 1.6, "gallop": 4.0} # metres per in-place loop in hart_motion.py
	const SAMPLE_PHASE := 0.05 # inside even the gallop's short contact window
	for clip: String in ["idle", "grazing", "walk", "gallop", "rest"]:
		ap.play(clip)
		ap.advance(0)
		var planted := true
		for side: String in ["r", "l"]:
			for pair: String in ["front", "rear"]:
				var joint := "anim_hoof_%s_%s" % [pair, side]
				var phase := 0.0
				if clip == "walk":
					phase = (0.25 if pair == "front" else 0.0) + (0.5 if side == "l" else 0.0)
				elif clip == "gallop":
					phase = (0.39 if pair == "front" else 0.0) + (0.12 if side == "l" else 0.0)
				ap.seek(phase * ap.current_animation_length, true)
				var foot := _joint_position(rig, joint)
				ap.seek((phase + SAMPLE_PHASE) * ap.current_animation_length, true)
				var travel := Vector3.BACK * float(STRIDES.get(clip, 0.0)) * SAMPLE_PHASE
				var after := _joint_position(rig, joint) + travel
				planted = planted and absf(foot.y - ANKLE_HEIGHT) < JOINT_TOLERANCE and after.distance_to(foot) < JOINT_TOLERANCE
		check(planted, "Hart keeps all four planted hooves stable during " + clip)


func _test_glimmerstag() -> void:
	const CLIPS: Array[String] = ["idle_stand", "idle_graze", "walk", "flee", "special_glow"]
	const DRAW_BUDGET := 1.5
	const SPECS := {
		"glimmerstag": {
			"scale": 1.0,
			"height": 1.50,
			"height_tol": 0.06,
			"max_width": 0.59,
			"min_length": 1.15,
			"max_length": 1.40,
			"graze_drop": 0.50,
		},
		"glimmerstag_fawn": {
			"scale": 0.60,
			"height": 0.78,
			"height_tol": 0.08,
			"max_width": 0.36,
			"min_length": 0.68,
			"max_length": 0.86,
			"graze_drop": 0.30,
		},
	}
	var colonist := _model_stats("characters/colonist")
	var colonist_tris: int = colonist.triangles
	var lengths := {}
	for id: String in SPECS:
		var spec: Dictionary = SPECS[id]
		var path := "res://assets/models/fauna/%s.glb" % id
		check(ResourceLoader.exists(path), id + " model exists")
		if not ResourceLoader.exists(path):
			continue
		var model := ModelLoader.instance(path)
		add_child(model)
		var ap := ModelLoader.find_animation_player(model)
		var skeletons := model.find_children("*", "Skeleton3D", true, false)
		var rig: Skeleton3D = skeletons.front() if skeletons.size() == 1 else null
		var meshes := ModelLoader.mesh_instances(model)
		var loaded := ap != null and rig != null and not meshes.is_empty() and meshes[0].skin != null
		check(loaded, id + " loads with a skinned mesh, Skeleton3D and AnimationPlayer")
		if not loaded:
			model.free()
			continue
		var stats := _lod_stats(model)
		var bounds: AABB = stats.bounds
		var triangles: int = stats.triangles
		var expected_height: float = spec["height"]
		var height_tol: float = spec["height_tol"]
		var max_width: float = spec["max_width"]
		var min_length: float = spec["min_length"]
		var max_length: float = spec["max_length"]
		lengths[id] = bounds.size.z
		check(absf(bounds.position.y) < 0.01 and absf(bounds.get_center().x) < 0.02 and absf(bounds.get_center().z) < 0.12,
			"%s stands grounded and centred: %s" % [id, bounds])
		check(absf(bounds.end.y - expected_height) < height_tol and bounds.size.x <= max_width
			and bounds.size.z >= min_length and bounds.size.z <= max_length,
			"%s matches spec dimensions (size=%s, top=%.3f)" % [id, bounds.size, bounds.end.y])
		check(triangles > 0 and triangles <= colonist_tris * DRAW_BUDGET,
			"%s triangle budget: %d <= 1.5x colonist (%d)" % [id, triangles, colonist_tris])
		var emissive := {}
		for mesh in meshes:
			for surface in mesh.mesh.get_surface_count():
				var material := mesh.mesh.surface_get_material(surface) as StandardMaterial3D
				if material != null and material.emission_enabled:
					emissive[material.resource_name] = true
		check(emissive.size() == 1 and emissive.has("emit_antler"),
			"%s enables emission only on emit_antler: %s" % [id, emissive.keys()])
		var required_bones: Array[String] = ["anim_body", "anim_tail", "anim_neck", "anim_head", "anim_ear_l", "anim_ear_r"]
		for side: String in ["r", "l"]:
			for pair: String in ["front", "rear"]:
				for part: String in ["upper", "middle", "lower", "hoof"]:
					required_bones.append("anim_%s_%s_%s" % [part, pair, side])
		var missing_bones := required_bones.filter(func(b: String) -> bool: return rig.find_bone(b) < 0)
		check(missing_bones.is_empty(), "%s has all required joints (missing %s)" % [id, missing_bones])
		var exported_clips: Array[String] = []
		for clip_name in ap.get_animation_list():
			exported_clips.append(String(clip_name))
		var exact_clips := exported_clips.size() == CLIPS.size()
		for clip in CLIPS:
			exact_clips = exact_clips and ap.has_animation(clip)
		check(exact_clips, "%s exposes the exact 5 clips: %s" % [id, exported_clips])
		if exact_clips and missing_bones.is_empty():
			for clip in CLIPS:
				var anim := ap.get_animation(clip)
				var closed := anim.loop_mode == Animation.LOOP_LINEAR and anim.get_track_count() > 0
				for track in anim.get_track_count():
					var last := anim.track_get_key_count(track) - 1
					var first_val: Variant = anim.track_get_key_value(track, 0)
					closed = closed and first_val.is_equal_approx(anim.track_get_key_value(track, last))
				check(closed, "%s %s loops linearly with matching start/end poses" % [id, clip])
			_check_glimmerstag_motion(id, rig, ap, float(spec["scale"]), float(spec["graze_drop"]))
		model.free()
	if lengths.has("glimmerstag") and lengths.has("glimmerstag_fawn"):
		var ratio: float = float(lengths["glimmerstag_fawn"]) / float(lengths["glimmerstag"])
		check(absf(ratio - 0.60) < 0.06, "fawn length is ~60%% of adult (ratio=%.3f)" % ratio)


func _check_glimmerstag_motion(id: String, rig: Skeleton3D, ap: AnimationPlayer, scale_factor: float, min_graze_drop: float) -> void:
	const ADULT_ANKLE := 0.08
	const ADULT_STRIDES := {"walk": 0.68, "flee": 1.50}
	const SAMPLE_PHASE := 0.05
	var ankle_height := ADULT_ANKLE * scale_factor
	for clip: String in ["idle_stand", "idle_graze", "special_glow", "walk", "flee"]:
		ap.play(clip)
		ap.advance(0)
		var planted := true
		for side: String in ["r", "l"]:
			for pair: String in ["front", "rear"]:
				var joint := "anim_hoof_%s_%s" % [pair, side]
				var phase := 0.0
				if clip == "walk":
					phase = (0.25 if pair == "front" else 0.0) + (0.50 if side == "l" else 0.0)
				elif clip == "flee":
					phase = (0.42 if pair == "front" else 0.0) + (0.10 if side == "l" else 0.0)
				ap.seek(phase * ap.current_animation_length, true)
				var foot := _joint_position(rig, joint)
				ap.seek((phase + SAMPLE_PHASE) * ap.current_animation_length, true)
				var stride: float = float(ADULT_STRIDES.get(clip, 0.0)) * scale_factor
				var travel := Vector3.BACK * stride * SAMPLE_PHASE
				var after := _joint_position(rig, joint) + travel
				planted = planted and absf(foot.y - ankle_height) < JOINT_TOLERANCE and after.distance_to(foot) < JOINT_TOLERANCE
		check(planted, "%s keeps all four planted hooves stable during %s" % [id, clip])
	ap.play("idle_graze")
	ap.seek(0.0, true)
	var head_start := _joint_position(rig, "anim_head")
	ap.seek(ap.current_animation_length * 0.5, true)
	var head_graze := _joint_position(rig, "anim_head")
	check(head_start.y - head_graze.y > min_graze_drop,
		"%s lowers head to graze (drop=%.3f m)" % [id, head_start.y - head_graze.y])
	ap.play("idle_stand")
	ap.seek(0.0, true)
	var ear_l := rig.find_bone("anim_ear_l")
	var ear_r := rig.find_bone("anim_ear_r")
	var start_l := rig.get_bone_pose_rotation(ear_l)
	var start_r := rig.get_bone_pose_rotation(ear_r)
	var max_flick_l := 0.0
	var max_flick_r := 0.0
	for step in 40:
		ap.seek(ap.current_animation_length * float(step) / 40.0, true)
		max_flick_l = maxf(max_flick_l, start_l.angle_to(rig.get_bone_pose_rotation(ear_l)))
		max_flick_r = maxf(max_flick_r, start_r.angle_to(rig.get_bone_pose_rotation(ear_r)))
	check(max_flick_l > deg_to_rad(10.0) and max_flick_r > deg_to_rad(10.0),
		"%s flicks both ears in idle_stand (L=%.1f deg, R=%.1f deg)" % [id, rad_to_deg(max_flick_l), rad_to_deg(max_flick_r)])


func _check_species(reference: AnimationPlayer, habitat_slots: int) -> void:
	const DRAW_LIMIT := 1.5
	var sizes := {}
	for id: String in ["elf", "dwarf", "orc", "minotaur"]:
		for suffix: String in ["", "-sheet"]:
			check(FileAccess.file_exists("res://docs/art-direction/mockups/461-%s%s.jpg" % [id, suffix]), id + " has concept " + suffix)
		var path := "res://assets/models/characters/%s.glb" % id
		check(ResourceLoader.exists(path), id + " model exists")
		if not ResourceLoader.exists(path):
			continue
		var model := ModelLoader.instance(path)
		add_child(model)
		check(_lod_stats(model).slots <= DRAW_LIMIT * habitat_slots, id + " within 1.5x habitat surface draws")
		for mesh in ModelLoader.mesh_instances(model):
			check(mesh.skin != null, id + " follows the colonist armature")
			if mesh.name.begins_with(StopgapViews.PICK_PREFIX):
				continue
			# The GLB bakes species scale into the bind mesh in footprint space.
			var box: AABB = mesh.mesh.get_aabb()
			sizes[id] = box.size
			check(absf(box.position.y) < JOINT_TOLERANCE and absf(box.get_center().x) < JOINT_TOLERANCE
				and box.size.x < Space.CELL_M, id + " stands on the centred footprint and fits one cell")
			for surface in mesh.mesh.get_surface_count():
				var material := mesh.mesh.surface_get_material(surface)
				check(not material.resource_name.begins_with("tint_"), id + " uses work clothes without explorer suit slots")
		var player := ModelLoader.find_animation_player(model)
		check(player != null, id + " animation player")
		if player != null:
			for clip: String in ["idle", "walk"]:  # settlers never mine, so only the player's swing is kept up to date
				check(player.has_animation(clip) and _same_motion(reference.get_animation(clip), player.get_animation(clip)),
					id + " shares colonist " + clip + " tracks")
			check(player.has_animation("sit") and _same_motion(reference.get_animation("sit"), player.get_animation("sit")),
				id + " shares colonist sit tracks")
			_check_colonist_rig(model, player)
		model.free()
	if sizes.size() == Characters.SETTLER_SPECIES.size():
		check(sizes.dwarf.y < sizes.orc.y and sizes.orc.y < sizes.elf.y and sizes.elf.y < sizes.minotaur.y,
			"settlers have distinct heights from dwarf to minotaur")
		check(sizes.orc.x > sizes.elf.x, "orc has a broader silhouette than the elf")


## The player's fists turn on the pick, so its clips all carry glove tracks. The settlers' import drops theirs as still.
func _same_motion(reference: Animation, clip: Animation) -> bool:
	if not is_equal_approx(reference.length, clip.length) or clip.get_track_count() > reference.get_track_count():
		return false
	for i in reference.get_track_count():
		var track := clip.find_track(reference.track_get_path(i), reference.track_get_type(i))
		if track < 0 and reference.track_get_path(i).get_concatenated_subnames().begins_with("anim_glove_"):
			continue
		if track < 0 or clip.track_get_key_count(track) != reference.track_get_key_count(i):
			return false
		for key in reference.track_get_key_count(i):
			var value: Variant = reference.track_get_key_value(i, key)
			if not is_equal_approx(reference.track_get_key_time(i, key), clip.track_get_key_time(track, key)):
				return false
			if not value.is_equal_approx(clip.track_get_key_value(track, key)):
				return false
	return true


func _check_colonist_suit(model: Node3D) -> void:
	const OLD_HEIGHT := 2.007
	const OLD_TRIANGLES := 96120
	const OLD_MATERIALS := 15
	const OLD_SURFACES := 108
	const COST_LIMIT := 1.5
	var triangles := 0
	var materials := {}
	var surfaces := 0
	for mi in ModelLoader.mesh_instances(model):
		check(mi.skin != null, "colonist mesh follows the armature: " + mi.name)
		if not mi.name.begins_with(StopgapViews.PICK_PREFIX):
			var bounds := mi.get_aabb()
			check(absf(bounds.size.y / OLD_HEIGHT - 1.0) <= 0.1, "colonist within 10 percent of previous height")
			check(maxf(bounds.size.x, bounds.size.z) < Space.CELL_M, "suit fits one cell beside the silo")
		for i in mi.mesh.get_surface_count():
			triangles += mi.mesh.surface_get_arrays(i)[Mesh.ARRAY_INDEX].size() / 3
			surfaces += 1
			var material := mi.mesh.surface_get_material(i) as StandardMaterial3D
			materials[material] = true
	check(triangles <= OLD_TRIANGLES * COST_LIMIT and materials.size() <= OLD_MATERIALS * COST_LIMIT, "colonist triangle and material budgets")
	check(surfaces <= OLD_SURFACES, "colonist uses no more draw surfaces than before")
	check(model.find_child("pick_*", true, false) is MeshInstance3D, "mining can toggle the skinned pickaxe")
	for preset in Characters.PRESETS:
		ModelLoader.tint_colonist(model, preset.suit, preset.accent)
		check(_matches_tint(model, "tint_suit", preset.suit), preset.id + " suit tint")
		check(_matches_tint(model, "tint_accent", preset.accent), preset.id + " accent tint")


func _matches_tint(model: Node3D, slot: String, color: Color) -> bool:
	var found := false
	for mi in ModelLoader.mesh_instances(model):
		for i in mi.mesh.get_surface_count():
			var base := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if not base.resource_name.begins_with(slot):
				continue
			var tinted := mi.get_surface_override_material(i) as StandardMaterial3D
			if tinted == null or not tinted.albedo_color.is_equal_approx(base.albedo_color * color):
				return false
			found = true
	return found


func _check_colonist_rig(model: Node3D, ap: AnimationPlayer) -> void:
	const EXPLORER_BONES := 22
	const SKINNED_MESHES := 2  # suit and pick
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	check(skeletons.size() == 1, "colonist has a single skeleton")
	if skeletons.size() != 1:
		return
	var rig := skeletons[0] as Skeleton3D
	check(rig.get_bone_count() == EXPLORER_BONES and ModelLoader.mesh_instances(model).size() == SKINNED_MESHES,
		"settler animations reuse the explorer skeleton and meshes")
	for socket in ["anim_head", "socket_hand_tool", "socket_backpack", "socket_boot_l", "socket_boot_r", "socket_pick_tip", "lamp_chest"]:
		check(rig.find_bone(socket) >= 0, "colonist attachment: " + socket)
		if rig.find_bone(socket) < 0:
			return
	for clip in Characters.ANIMATIONS + SETTLER_CLIPS:
		check(ap.has_animation(clip), "explorer rig has " + clip)
		if not ap.has_animation(clip):
			return
		var animation := ap.get_animation(clip)
		var closed := animation.loop_mode == Animation.LOOP_LINEAR and animation.get_track_count() > 0
		for track in animation.get_track_count():
			var last := animation.track_get_key_count(track) - 1
			var first_value: Variant = animation.track_get_key_value(track, 0)
			closed = closed and first_value.is_equal_approx(animation.track_get_key_value(track, last))
		check(closed, clip + " loops with matching end poses")
	_check_settler_clips(rig, ap)
	_check_colonist_stride(rig, ap)
	_check_colonist_pick(model, rig, ap)
	_check_colonist_motion(model, rig, ap)


func _check_settler_clips(rig: Skeleton3D, ap: AnimationPlayer) -> void:
	const BLEND_SECONDS := 0.2
	check(ap.root_motion_track.is_empty(), "settler playback leaves root motion off")
	for clip in SETTLER_CLIPS:
		ap.play("idle")
		ap.advance(0)
		var head := _joint_position(rig, "anim_head")
		var left := _joint_position(rig, "socket_boot_l")
		var right := _joint_position(rig, "socket_boot_r")
		ap.play(clip, BLEND_SECONDS)
		ap.advance(0)
		check(head.distance_to(_joint_position(rig, "anim_head")) < JOINT_TOLERANCE, clip + " blends from idle without a pop")
		ap.advance(BLEND_SECONDS)
		check(ap.is_playing() and ap.current_animation == clip, clip + " plays after a 0.2 s blend")
		var planted := absf(left.y) < JOINT_TOLERANCE and absf(right.y) < JOINT_TOLERANCE
		for frame in roundi(ap.current_animation_length * COLONIST_FPS):
			ap.seek(float(frame) / COLONIST_FPS, true)
			planted = planted and left.distance_to(_joint_position(rig, "socket_boot_l")) < JOINT_TOLERANCE
			planted = planted and right.distance_to(_joint_position(rig, "socket_boot_r")) < JOINT_TOLERANCE
		check(planted, clip + " keeps both boots planted throughout the loop")
		if clip == "carry":
			_check_box_grip(rig, ap)


func _check_box_grip(rig: Skeleton3D, ap: AnimationPlayer) -> void:
	const GRIP_WIDTH := 0.60  # metres between the palms, before species scaling
	var level := true
	for frame in roundi(ap.current_animation_length * COLONIST_FPS):
		ap.seek(float(frame) / COLONIST_FPS, true)
		var left := rig.to_local(_joint_position(rig, "anim_glove_l"))
		var right := rig.to_local(_joint_position(rig, "anim_glove_r"))
		level = level and (left - right).distance_to(Vector3.RIGHT * GRIP_WIDTH) < JOINT_TOLERANCE
	check(level, "carry keeps a level box between the palms")


func _check_colonist_motion(model: Node3D, rig: Skeleton3D, ap: AnimationPlayer) -> void:
	const DIRECTIONS := 16
	const DT := 1.0 / COLONIST_FPS
	var motion := StopgapViews.PlayerMotion.new()
	var smooth := true
	for index in range(1, DIRECTIONS + 1):
		var yaw := TAU * index / DIRECTIONS
		var velocity := Vector2(sin(yaw), cos(yaw)) * Player.SPEED
		var gap := angle_difference(model.rotation.y, yaw)
		for frame in COLONIST_FPS / 2:
			motion.update(model, ap, velocity, Vector2.DOWN, false, DT)
			ap.advance(DT)
			if frame == 0:
				var remaining := angle_difference(model.rotation.y, yaw)
				smooth = smooth and remaining > 0.0 and remaining < gap
		smooth = smooth and absf(angle_difference(model.rotation.y, yaw)) < deg_to_rad(1.0)
	check(smooth, "colonist eases through 16 headings including diagonals and the yaw wrap")
	motion.update(model, ap, Vector2.DOWN * Player.SPEED / 2, Vector2.DOWN, false, DT)
	check(is_equal_approx(ap.speed_scale, 0.5), "half speed halves the walk cadence")
	motion.update(model, ap, Vector2.ZERO, Vector2.DOWN, false, DT)
	check(ap.current_animation == "walk" and ap.speed_scale > 0 and ap.speed_scale < 0.5, "release carries a slowing step")
	var blended := false
	for frame in COLONIST_FPS:
		var walking := ap.current_animation == "walk"
		var head := _joint_position(rig, "anim_head")
		motion.update(model, ap, Vector2.ZERO, Vector2.DOWN, false, DT)
		if walking and ap.current_animation == "idle":
			ap.advance(0)
			blended = head.distance_to(_joint_position(rig, "anim_head")) < JOINT_TOLERANCE
		ap.advance(DT)
	check(blended and ap.current_animation == "idle" and ap.speed_scale == 1.0, "walk blends into normal idle without a pose pop")


func _check_colonist_pick(model: Node3D, rig: Skeleton3D, ap: AnimationPlayer) -> void:
	const GRIP_SPACING := 0.265  # metres between the two hands on the shaft
	const DIRECTIONS := 8
	const STRIKE_HEIGHT := 0.45  # metres, top of the low deposit target area
	ap.play("mine")
	var grips_hold := true
	for frame in roundi(ap.current_animation_length * COLONIST_FPS):
		ap.seek(float(frame) / COLONIST_FPS, true)
		# Compare the shared shaft length before species scaling.
		var grip := rig.to_local(_joint_position(rig, "socket_hand_tool"))
		var palm := rig.to_local(_joint_position(rig, "anim_glove_l"))
		grips_hold = grips_hold and absf(grip.distance_to(palm) - GRIP_SPACING) < JOINT_TOLERANCE
	check(grips_hold, "both hands stay on the pickaxe through the swing")
	ap.seek(ap.current_animation_length * Player.SWING_IMPACT, true)
	for direction in DIRECTIONS:
		model.rotation.y = TAU * direction / DIRECTIONS
		var tip := _joint_position(rig, "socket_pick_tip")
		var reach := tip.dot(model.global_basis.z)
		check(reach > Space.CELL_M / 2 and tip.y > 0 and tip.y < STRIKE_HEIGHT, "pick strikes ahead at heading %d" % direction)
	model.rotation.y = 0
	for side in ["l", "r"]:
		check(absf(_joint_position(rig, "socket_boot_" + side).y) < JOINT_TOLERANCE, "braced mining boot on ground " + side)


## Issue #741: the player keeps the pick in both hands between swings.
func _check_colonist_carry(rig: Skeleton3D, ap: AnimationPlayer) -> void:
	const GRIP_SPACING := 0.265  # metres between the two hands on the shaft
	const TIP_CLEARANCE := 0.5  # metres above the ground, so the pick never drags
	for clip in Characters.CARRY_ANIMATIONS:
		check(ap.has_animation(clip) and ap.get_animation(clip).loop_mode == Animation.LOOP_LINEAR, "colonist loops " + clip)
		if not ap.has_animation(clip):
			continue
		ap.play(clip)
		var held := true
		var clear := true
		for frame in roundi(ap.current_animation_length * COLONIST_FPS):
			ap.seek(float(frame) / COLONIST_FPS, true)
			var spacing := _joint_position(rig, "socket_hand_tool").distance_to(_joint_position(rig, "anim_glove_l"))
			held = held and absf(spacing - GRIP_SPACING) < JOINT_TOLERANCE
			clear = clear and _joint_position(rig, "socket_pick_tip").y > TIP_CLEARANCE
		check(held, "both hands stay on the pickaxe through " + clip)
		check(clear, "the pick stays off the ground through " + clip)


func _joint_position(rig: Skeleton3D, joint: String) -> Vector3:
	return rig.global_transform * rig.get_bone_global_pose(rig.find_bone(joint)).origin


func _check_colonist_stride(rig: Skeleton3D, ap: AnimationPlayer) -> void:
	const CONTACT_FRAMES := 4  # on each side of mid-stance
	const BLEND := StopgapViews.CLIP_BLEND
	ap.play("idle")
	ap.advance(0)
	var idle_head := _joint_position(rig, "anim_head")
	ap.play("walk", BLEND)
	ap.advance(0)
	check(_joint_position(rig, "anim_head").distance_to(idle_head) < JOINT_TOLERANCE, "idle to walk starts without a pop")
	ap.advance(BLEND)
	for side in ["r", "l"]:
		var midpoint := 0.0 if side == "r" else ap.current_animation_length / 2
		ap.seek(midpoint, true)
		var foot := _joint_position(rig, "socket_boot_" + side)
		var planted := absf(foot.y) < JOINT_TOLERANCE
		for frame in range(-CONTACT_FRAMES, CONTACT_FRAMES + 1):
			var seconds := float(frame) / COLONIST_FPS
			ap.seek(fposmod(midpoint + seconds, ap.current_animation_length), true)
			var next := _joint_position(rig, "socket_boot_" + side)
			# Model forward is +Z. Add world travel to the in-place foot trajectory.
			var travel := Vector3.BACK * Player.SPEED * Space.PX_TO_M * seconds
			planted = planted and (next + travel).distance_to(foot) < JOINT_TOLERANCE
		check(planted, "planted boot at player speed " + side)
		check(_joint_position(rig, "anim_glove_" + side).z > 0, "arm swings forward as its boot travels back " + side)


const LOD_BOUNDS_TOLERANCE := 0.1  # metres, for the simplified mesh extents


func _lod_stats(model: Node3D) -> Dictionary:
	var bounds := AABB()
	var triangles := 0
	var slots := 0
	var features := {}
	for node in model.find_children("*", "Node3D", true, false):
		if node.name.begins_with("anim_") or node.name.begins_with("lamp_"):
			features[node.name] = node.global_transform
	for mi in ModelLoader.mesh_instances(model):
		var box: AABB = mi.global_transform * mi.get_aabb()
		bounds = bounds.merge(box) if bounds.has_volume() else box
		slots += mi.mesh.get_surface_count()
		for surface in mi.mesh.get_surface_count():
			var count: int = mi.mesh.surface_get_array_index_len(surface) / 3
			triangles += count
			var mat: Material = mi.mesh.surface_get_material(surface)
			if mat.resource_name.begins_with("emit_") or mat.resource_name.begins_with("foliage"):
				features[mat.resource_name] = features.get(mat.resource_name, 0) + count
	return {"bounds": bounds, "triangles": triangles, "slots": slots, "features": features}


func _test_model_lods() -> void:
	for id: String in PerfReport.LOD_MODELS:
		var path := PerfReport.MODEL_PATH % (id + "_lod")
		check(ResourceLoader.exists(path), id + " has an imported far mesh")
		if not ResourceLoader.exists(path):
			continue
		var near_model := ModelLoader.instance(PerfReport.MODEL_PATH % id)
		var far_model := ModelLoader.instance(path)
		add_child(near_model)
		add_child(far_model)
		var detail := _lod_stats(near_model)
		var reduced := _lod_stats(far_model)
		check(reduced.triangles > 0 and reduced.triangles < detail.triangles, id + " reduces triangles")
		check(reduced.slots <= detail.slots, id + " adds no material slots")
		check(reduced.features == detail.features, id + " retains pivots, lamps, emitters and leaf cards")
		var a: AABB = detail.bounds
		var b: AABB = reduced.bounds
		check(a.grow(LOD_BOUNDS_TOLERANCE).encloses(b) and b.grow(LOD_BOUNDS_TOLERANCE).encloses(a),
			id + " keeps the near footprint and height")
		near_model.free()
		far_model.free()


## The vat's liquid must not share a plane with the vat's closed top, or the two flicker (#942).
func _test_refinery_vat() -> void:
	const MIN_GAP_M := 0.01
	var near_model := ModelLoader.instance(PerfReport.MODEL_PATH % "buildings/refinery")
	var rim_top := _part_top(near_model, "vat_rim")  # the far mesh merges its rim into the static parts
	near_model.free()
	for id: String in ["buildings/refinery", "buildings/refinery_lod"]:
		var model := ModelLoader.instance(PerfReport.MODEL_PATH % id)
		var vat_top := _part_top(model, "vat")
		var liquid_top := _part_top(model, "vat_liquid")
		check(liquid_top >= vat_top + MIN_GAP_M and liquid_top < rim_top,
			"%s liquid (top %.3f m) lies clear of the vat (%.3f m) and below its rim (%.3f m)" % [id, liquid_top, vat_top, rim_top])
		model.free()


## Height of the top of a named, unrotated part directly under the model root, in metres.
func _part_top(model: Node3D, part: String) -> float:
	var mesh := model.find_child(part, true, false) as MeshInstance3D
	return (mesh.transform * mesh.get_aabb()).end.y


## Each ground-cover mesh can be used directly in a MultiMesh with the shared material.
func _test_meadow_kit() -> void:
	const WIND_TYPES := {"wind_strength": "float", "wind_dir": "vec2"}
	const DAY_BREEZE := 0.03  # peak displacement in metres
	var material := load("res://assets/models/meadow/meadow.tres") as ShaderMaterial
	if material == null or material.shader == null:
		check(false, "meadow wind shader loads")
		return
	var shader := material.shader
	check(shader.get_shader_uniform_list().any(func(u: Dictionary) -> bool: return u.name == "palm_fronds"),
		"wind shader compiles and exposes its bend mask selector")
	# Global uniforms are excluded from material reflection. Check both ends of the weather contract.
	for key: String in WIND_TYPES:
		var setting: Dictionary = ProjectSettings.get_setting("shader_globals/" + key, {})
		var expected: String = WIND_TYPES[key]
		check(setting.get("type") == expected and shader.code.contains("global uniform %s %s;" % [expected, key]),
			"wind shader declares and registers " + key)
	var strength: Dictionary = ProjectSettings.get_setting("shader_globals/wind_strength", {})
	check(is_equal_approx(strength.get("value", 0.0), DAY_BREEZE),
		"the default daytime breeze moves tips by 0.03 m")
	check(shader.code.contains("cull_disabled") and shader.code.contains("ALBEDO = COLOR.rgb"),
		"meadow leaves are double-sided and vertex coloured")
	check(shader.code.contains("smoothstep(0.0, FULL_BEND_HEIGHT, height)") and not material.get_shader_parameter("palm_fronds"),
		"meadow wind starts at zero at ground level")
	for id in ["grass", "tuft", "rosette", "lime", "blossom"]:
		var model := ModelLoader.instance("res://assets/models/meadow/%s.glb" % id)
		var meshes := ModelLoader.mesh_instances(model)
		check(meshes.size() == 1, id + " has one mesh")
		if meshes.size() == 1:
			var mesh := meshes[0].mesh
			var box := mesh.get_aabb()
			check(meshes[0].transform.is_equal_approx(Transform3D.IDENTITY) and absf(box.position.y) < 0.001,
				id + " can be instanced at ground level")
			check(mesh.get_surface_count() == 1 and mesh.surface_get_material(0) == material,
				id + " uses the shared meadow material")
			check(mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_COLOR != 0, id + " carries leaf colours")
		model.free()


func _test_palm_wind() -> void:
	var meadow := load("res://assets/models/meadow/meadow.tres") as ShaderMaterial
	for variant in ["tall", "leaning", "pup"]:
		for suffix in ["", "_lod"]:
			var id := "palm_%s%s" % [variant, suffix]
			var model := ModelLoader.instance("res://assets/models/trees/%s.glb" % id)
			var meshes := ModelLoader.mesh_instances(model)
			if meshes.size() != 1 or meshes[0].mesh.get_surface_count() != 1:
				check(false, id + " stays one surface")
				model.free()
				continue
			var mesh := meshes[0].mesh
			var material := mesh.surface_get_material(0) as ShaderMaterial
			check(material != null and material.shader == meadow.shader and material.get_shader_parameter("palm_fronds"),
				id + " uses the frond wind mask")
			var arrays := mesh.surface_get_arrays(0)
			if arrays[Mesh.ARRAY_TEX_UV] == null:
				check(false, id + " has wind weights")
				model.free()
				continue
			var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			var anchored := true
			var has_tip := false
			for i in colours.size():
				# The generator paints the stem brown and every frond green.
				if colours[i].r > colours[i].g:
					anchored = anchored and is_zero_approx(uv[i].y)
				elif is_equal_approx(uv[i].y, 1.0):
					has_tip = true
			check(anchored and has_tip, id + " keeps the trunk fixed and bends frond tips fully")
			model.free()
