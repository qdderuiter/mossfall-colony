extends "res://tests/test_base.gd"
## #255: sit on benches and bonfires, 4x dusk time, settler social mood/bark, camera zoom, storm block.


func run() -> bool:
	print("Sit on benches")
	await _test_sit()
	await _test_sit_key_actions()
	await _test_reload_while_seated()
	_test_seat_anchor_coverage_and_rotatable()
	_test_bench_seat_top_matches_glb()
	_test_bench_pose_clear_for_all_rotations()
	_test_multicell_seat_transform()
	_test_bonfire_ground_sit_clear()
	await _test_stopgap_views_seat_sync()
	return true


func _test_sit() -> void:
	var main := await _fresh_run()
	var world: World = main.world
	var p := main.camera.player as Player
	var cam: CameraRig = main.camera
	var colony := world.colony

	# Pick a calm midday hour on Day 1 (before any dust_storm can occur; first_day = 3).
	_set_hour(1, 12.0)
	GameClock.set_speed_index(1)

	var bench_cell := _spot_near(world, "bench", world.gen.spawn_cell + Vector2i(3, 0))
	var bench := world.place_building("bench", bench_cell) as Decor
	var bonfire_cell := _spot_near(world, "bonfire", world.gen.spawn_cell + Vector2i(6, 0))
	var bonfire := world.place_building("bonfire", bonfire_cell) as Bonfire

	# 1. Sit and stand transitions work and never trap the player (bench, bonfire, removal).
	var bench_msg := bench.interact(p)
	var sat_bench := p.is_sitting() and p.sitting_on == bench and bench_msg.begins_with("Sitting")
	var p1_msg_ok := bench_msg.contains("E for 4x") and not bench_msg.contains("R ")
	p.stand()
	var stood_bench := not p.is_sitting() and p.sitting_on == null
	var fire_msg := bonfire.interact(p)
	var sat_fire := p.is_sitting() and p.sitting_on == bonfire and fire_msg.begins_with("Sitting")
	world.remove_building(bonfire.cell)
	p._physics_process(0.016)
	var freed_on_remove := not p.is_sitting() and p.sitting_on == null
	check(sat_bench and stood_bench and sat_fire and freed_on_remove and Decor.is_seat_id("hot_spring"),
		"sit and stand transitions work on bench and bonfire and never trap the player (bench=%s stood=%s fire=%s freed=%s)" % [sat_bench, stood_bench, sat_fire, freed_on_remove])

	# 2. Time speed returns to the previous value on stand (dusk 4x auto-enable and explicit toggle).
	GameClock.set_speed_index(2)  # 2x speed before sitting
	_set_hour(1, 18.0)  # dusk hour
	var dusk_msg := bench.interact(p)
	var dusk_msg_ok := dusk_msg.contains("E toggles") and not dusk_msg.contains("R ")
	var during_dusk_speed := GameClock.speed()
	var during_ff := p.sit_fast_forward
	p.stand()
	var restored_speed := GameClock.speed()
	var restored_idx := GameClock.speed_index
	check(during_ff and is_equal_approx(during_dusk_speed, Player.SIT_TIME_SCALE)
		and restored_idx == 2 and is_equal_approx(restored_speed, 2.0),
		"time speed jumps to %.1fx at dusk and returns to previous value on stand (during=%.1f after=%.1f)" % [Player.SIT_TIME_SCALE, during_dusk_speed, restored_speed])
	check(p1_msg_ok and dusk_msg_ok,
		"sit message names the `next` key instead of R (day=%s dusk=%s)" % [bench_msg, dusk_msg])

	# 2b. Co-op: two players seated at dusk; first standing keeps 4x, second standing restores previous speed.
	GameClock.set_speed_index(2)
	_set_hour(1, 18.0)
	var p2 := main.spawn_player(2, Color.WHITE, Color.CYAN) as Player
	var bench2_cell := _spot_near(world, "bench", bench.cell + Vector2i(2, 0))
	var bench2 := world.place_building("bench", bench2_cell) as Decor
	bench.interact(p)
	var p2_dusk_msg := bench2.interact(p2)
	var p2_msg_ok := p2_dusk_msg.contains("PageDown toggles") and not p2_dusk_msg.contains("R ")
	var both_speed := GameClock.speed()
	p.stand()
	var after_p1_stands := GameClock.speed()
	p2.stand()
	var after_p2_stands := GameClock.speed()
	check(p2_msg_ok and is_equal_approx(both_speed, Player.SIT_TIME_SCALE)
		and is_equal_approx(after_p1_stands, Player.SIT_TIME_SCALE)
		and GameClock.speed_index == 2 and is_equal_approx(after_p2_stands, 2.0),
		"co-op speed override stays 4x until the last seated player stands (both=%.1f p1_stood=%.1f p2_stood=%.1f p2_msg=%s)" % [both_speed, after_p1_stands, after_p2_stands, p2_dusk_msg])

	# 2c. Event pause/resume while seated at dusk keeps 4x override and restores pre-sit speed only on last stand.
	GameClock.set_speed_index(2)
	_set_hour(1, 18.0)
	bench.interact(p)
	bench2.interact(p2)
	GameClock.pause_for_event("Test event")
	var paused_ok := GameClock.is_paused() and is_equal_approx(GameClock.speed(), 0.0)
	GameClock.resume_from_pause()
	var resumed_speed := GameClock.speed()
	var resumed_flags := p.sit_fast_forward and p2.sit_fast_forward
	p.stand()
	var resumed_p1_stood := GameClock.speed()
	p2.stand()
	var resumed_p2_stood := GameClock.speed()
	var resumed_idx := GameClock.speed_index
	check(paused_ok and is_equal_approx(resumed_speed, Player.SIT_TIME_SCALE) and resumed_flags
		and is_equal_approx(resumed_p1_stood, Player.SIT_TIME_SCALE)
		and resumed_idx == 2 and is_equal_approx(resumed_p2_stood, 2.0),
		"pause/resume keeps 4x override while seated until last stand (paused=%s resumed=%.1f flags=%s p1_stood=%.1f p2_stood=%.1f idx=%d)" % [paused_ok, resumed_speed, resumed_flags, resumed_p1_stood, resumed_p2_stood, resumed_idx])

	# 3. Mood bonus (+1 social) applied once per hour and triggers a bark near settlers.
	_set_hour(1, 12.0)
	GameClock.set_speed_index(1)
	var hab_cell := _spot_near(world, "habitat", bench.cell + Vector2i(2, 0))
	var hab := world.place_building("habitat", hab_cell) as Habitat
	var st := colony.spawn_settler(hab)
	st.at_home = false
	st.global_position = bench.global_position + Vector2(World.TILE * 0.5, 0.0)
	var base_mood := Mood.score(st)
	var barks_seen: Array[String] = []
	var on_bark := func(_s: Settler, text: String) -> void: barks_seen.append(text)
	p.settler_bark_requested.connect(on_bark)
	bench.interact(p)
	var after_first := Mood.score(st)
	p.stand()
	bench.interact(p)
	var after_second_same_hour := Mood.score(st)
	p.stand()
	var social_count := Mood.thoughts(st).filter(func(t: Dictionary) -> bool: return t.id == "social_sit").size()
	_set_hour(1, 13.5)  # next hour
	var applied_next_hour := st.apply_social_sit()
	p.settler_bark_requested.disconnect(on_bark)
	check(after_first == base_mood + 1 and after_second_same_hour == after_first and social_count == 1
		and applied_next_hour and not barks_seen.is_empty(),
		"mood bonus (+1 social) applies once per hour and triggers a bark (base=%d first=%d second=%d barks=%d)" % [base_mood, after_first, after_second_same_hour, barks_seen.size()])

	# 4. Camera eases to 1.1x while sitting and restores base zoom on stand.
	_set_hour(1, 12.0)
	cam.base_zoom = 1.25
	cam.snap_to_target()
	var start_zoom := cam.zoom
	bench.interact(p)
	for _i in 60:
		cam._process(0.05)
	var sit_zoom := cam.zoom
	p.stand()
	for _i in 60:
		cam._process(0.05)
	var end_zoom := cam.zoom
	check(is_equal_approx(sit_zoom, start_zoom * CameraRig.SIT_ZOOM) and is_equal_approx(end_zoom, start_zoom),
		"camera eases to %.2fx while sitting and restores zoom on stand (start=%.3f sit=%.3f end=%.3f)" % [CameraRig.SIT_ZOOM, start_zoom, sit_zoom, end_zoom])

	# 5. Does not allow sitting during a storm warning.
	var storm_day := Weather.first_day_of(world.gen.seed_value, "dust_storm")
	var storm_warn_hour := Weather.start_hour("dust_storm", storm_day) - 2.0
	GameClock.elapsed = (storm_warn_hour / 24.0 - GameClock.START_TIME) * GameClock.DAY_LENGTH
	var warn_msg := bench.interact(p)
	var blocked_during_warn := not p.is_sitting() and Player.is_storm_warning() and warn_msg.contains("Storm")
	check(blocked_during_warn,
		"does not allow sitting during a storm warning (day=%d msg=%s)" % [storm_day, warn_msg])

	GameClock.set_speed_index(0)
	main.queue_free()
	await get_tree().process_frame


func _set_hour(day: int, hour: float) -> void:
	GameClock.elapsed = (day - 1 + hour / 24.0 - GameClock.START_TIME) * GameClock.DAY_LENGTH
	GameClock.sync_day()


## Loading a save while seated frees the old Player without stand(); the new run must start at normal speed.
func _test_reload_while_seated() -> void:
	var old_run := await _fresh_run()
	var old_world: World = old_run.world
	var old_player := old_run.camera.player as Player
	_set_hour(1, 18.0)
	GameClock.set_speed_index(1)
	var bench := old_world.place_building("bench", _spot_near(old_world, "bench", old_world.gen.spawn_cell + Vector2i(3, 0))) as Decor
	bench.interact(old_player)
	var seated_speed := GameClock.speed()
	old_run.queue_free()
	await get_tree().process_frame
	var new_run := await _fresh_run()
	GameClock.set_speed_index(1)
	check(is_equal_approx(seated_speed, Player.SIT_TIME_SCALE) and is_equal_approx(GameClock.speed(), 1.0),
		"a new run after loading while seated starts at normal speed (seated=%.1f new=%.1f)" % [seated_speed, GameClock.speed()])
	GameClock.set_speed_index(0)
	new_run.queue_free()
	await get_tree().process_frame


const SEAT_TOLERANCE_M := 0.01  # 1 cm tolerance for mesh/pose contact checks
const SEAT_BAND_MIN_Y := 0.35  # lower bound (m) isolating bench seat slats from backrest
const SEAT_BAND_MAX_Y := 0.55  # upper bound (m) isolating bench seat slats from backrest


func _test_seat_anchor_coverage_and_rotatable() -> void:
	var all_covered := true
	for seat_id: String in Decor.SEAT_IDS:
		var a := Decor.seat_anchor(seat_id)
		if a.is_empty() or not a.has("offset") or not a.has("seat_height") or not a.has("facing") or not a.has("pose"):
			all_covered = false
	check(all_covered, "every seat id in Decor.SEAT_IDS has a complete seat anchor")
	check(Buildings.is_rotatable("bench"), "bench can be rotated with R so all 4 facings work in-game")


func _test_bench_seat_top_matches_glb() -> void:
	var bench_model := ModelLoader.instance("res://assets/models/buildings/bench.glb")
	var meshes := ModelLoader.mesh_instances(bench_model)
	var seat_top := -1.0
	var seat_front := -999.0
	var back_front := -999.0
	if not meshes.is_empty():
		var mesh := meshes[0].mesh
		# Surface 2 is the trim (orange seat slats and backrest slats).
		var arrays := mesh.surface_get_arrays(2)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for v: Vector3 in verts:
			if v.y >= SEAT_BAND_MIN_Y and v.y <= SEAT_BAND_MAX_Y:
				seat_top = maxf(seat_top, v.y)
				seat_front = maxf(seat_front, v.z)
			elif v.y > 0.60:
				back_front = maxf(back_front, v.z)
	bench_model.free()
	var anchor_h := float(Decor.seat_anchor("bench")["seat_height"])
	check(absf(anchor_h - seat_top) <= SEAT_TOLERANCE_M
		and absf(Decor.BENCH_SEAT_FRONT_Z - seat_front) <= SEAT_TOLERANCE_M
		and absf(Decor.BENCH_BACK_FRONT_Z - back_front) <= SEAT_TOLERANCE_M,
		"bench seat anchor matches bench.glb seat top (anchor=%.3f glb_top=%.3f glb_front=%.3f back_front=%.3f)" % [anchor_h, seat_top, seat_front, back_front])


func _bone_model_pos(root: Node3D, skel: Skeleton3D, bone_name: String) -> Vector3:
	var xf := skel.get_bone_global_pose(skel.find_bone(bone_name))
	var n: Node = skel
	while n != null and n != root:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf.origin


func _test_bench_pose_clear_for_all_rotations() -> void:
	var colonist := ModelLoader.instance("res://assets/models/characters/colonist.glb")
	var skel := ModelLoader.find_skeleton(colonist)
	var seat0 := Decor.seat_world_transform("bench", Vector3.ZERO, 0, 0.0)
	StopgapViews.apply_sit_pose(skel, str(seat0["pose"]), float(seat0["pelvis_y"]))
	skel.force_update_all_bone_transforms()

	var pelvis_pos := _bone_model_pos(colonist, skel, "anim_pelvis")
	var thigh_r := _bone_model_pos(colonist, skel, "anim_thigh_r")
	var shin_r := _bone_model_pos(colonist, skel, "anim_shin_r")
	var boot_r := _bone_model_pos(colonist, skel, "anim_boot_r")
	var glove_r := _bone_model_pos(colonist, skel, "anim_glove_r")
	colonist.free()

	# In colonist local space (+Z forward), hips bottom touches seat top, knees clear front board, shins/boots are outside bench.
	var seat_local_off: Vector3 = Decor.seat_anchor("bench")["offset"]
	var hips_bottom_y := pelvis_pos.y - Decor.COLONIST_HIPS_BOTTOM_BELOW_PELVIS
	var thigh_bottom_y := minf(thigh_r.y, shin_r.y) - Decor.COLONIST_THIGH_RADIUS_M
	var shin_back_z := seat_local_off.z + shin_r.z - 0.109
	var boot_bottom_y := boot_r.y - Decor.COLONIST_ANKLE_HEIGHT_M
	var within_arms := absf(glove_r.x) < Decor.BENCH_CLEAR_HALF_WIDTH_X and absf(thigh_r.x) + Decor.COLONIST_THIGH_RADIUS_M < Decor.BENCH_CLEAR_HALF_WIDTH_X

	var all_rot_ok := true
	for rot in 4:
		var s := Decor.seat_world_transform("bench", Vector3.ZERO, rot, 0.0)
		var expected_fwd := Vector2.DOWN.rotated(float(rot) * PI * 0.5)
		var got_fwd: Vector2 = s["facing_2d"]
		var got_pos: Vector3 = s["position"]
		var bldg_basis := Basis(Vector3.UP, float(rot) * -PI * 0.5)
		var expected_off := bldg_basis * seat_local_off
		if got_fwd.distance_to(expected_fwd) > 0.001 or got_pos.distance_to(expected_off) > 0.001:
			all_rot_ok = false
	check(absf(hips_bottom_y - Decor.BENCH_SEAT_TOP_Y) <= SEAT_TOLERANCE_M,
		"seated colonist hips rest on bench seat top (hips_bottom=%.3f seat_top=%.3f)" % [hips_bottom_y, Decor.BENCH_SEAT_TOP_Y])
	check(thigh_bottom_y >= Decor.BENCH_SEAT_TOP_Y - SEAT_TOLERANCE_M,
		"seated colonist thighs do not clip through bench seat (thigh_bottom=%.3f seat_top=%.3f)" % [thigh_bottom_y, Decor.BENCH_SEAT_TOP_Y])
	check(shin_back_z >= Decor.BENCH_SEAT_FRONT_Z and boot_bottom_y >= 0.0 and within_arms,
		"seated colonist shins/boots clear bench front board, floor and armrests (shin_back_z=%.3f front=%.3f boot_y=%.3f)" % [shin_back_z, Decor.BENCH_SEAT_FRONT_Z, boot_bottom_y])
	check(all_rot_ok, "bench seat anchor offset and facing match all 4 quarter-turn rotations")


func _test_multicell_seat_transform() -> void:
	# A synthetic 1x2 building rotated through 0..3 stays anchored relative to its footprint centre.
	var anchor_cell := Vector2i(10, 20)
	var all_ok := true
	for rot in 4:
		var size := Vector2i(1, 2) if rot % 2 == 0 else Vector2i(2, 1)
		var centre_px := (Vector2(anchor_cell) + Vector2(0.5, 0.5)) * float(World.TILE) + Vector2(size - Vector2i.ONE) * float(World.TILE) * 0.5
		var centre_3d := Space.to_3d(centre_px, 0.0)
		var s := Decor.seat_world_transform("bench", centre_3d, rot, 0.0)
		var pos: Vector3 = s["position"]
		var off := pos - centre_3d
		if absf(off.length() - Decor.BENCH_SEAT_OFFSET_Z) > 0.001:
			all_ok = false
	check(all_ok, "seat anchor stays centred on multi-cell 1x2 / 2x1 footprints across all 4 rotations")


func _test_bonfire_ground_sit_clear() -> void:
	var colonist := ModelLoader.instance("res://assets/models/characters/colonist.glb")
	var skel := ModelLoader.find_skeleton(colonist)
	var seat := Decor.seat_world_transform("bonfire", Vector3.ZERO, 0, 0.0)
	StopgapViews.apply_sit_pose(skel, str(seat["pose"]), float(seat["pelvis_y"]))
	skel.force_update_all_bone_transforms()

	var pelvis_pos := _bone_model_pos(colonist, skel, "anim_pelvis")
	var boot_r := _bone_model_pos(colonist, skel, "anim_boot_r")
	colonist.free()

	var seat_pos: Vector3 = seat["position"]
	var facing_3d: Vector3 = seat["facing_3d"]
	var hips_bottom_y := pelvis_pos.y - Decor.COLONIST_HIPS_BOTTOM_BELOW_PELVIS
	var boot_bottom_y := boot_r.y - Decor.COLONIST_ANKLE_HEIGHT_M
	# Distance from the fire centre (0, 0, 0) to the nearest boot toe along the facing axis.
	var toe_world := seat_pos + facing_3d * (boot_r.z + 0.228)
	var toe_dist_to_fire := Vector2(toe_world.x, toe_world.z).length()
	var faces_fire := facing_3d.dot((-seat_pos).normalized()) > 0.99
	var post_ring_x := absf(Bonfire.LANTERN_POSTS[0].x) + 0.025  # post centre (0.55) + half-width (0.025)
	var toe_outside_posts := toe_dist_to_fire > post_ring_x
	var clear_of_posts := true
	for post: Vector2 in Bonfire.LANTERN_POSTS:
		if Vector2(seat_pos.x, seat_pos.z).distance_to(post) < 0.50:
			clear_of_posts = false
	check(absf(hips_bottom_y) <= SEAT_TOLERANCE_M and boot_bottom_y >= -SEAT_TOLERANCE_M
		and toe_outside_posts and toe_dist_to_fire > Decor.BONFIRE_LOG_RADIUS_M and faces_fire and clear_of_posts,
		"bonfire ground-sit rests on ground, faces fire and clears logs/lantern posts (hips_y=%.3f boot_y=%.3f toe_r=%.3f)" % [hips_bottom_y, boot_bottom_y, toe_dist_to_fire])


func _send_key(keycode: Key, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = keycode
	ev.keycode = keycode
	ev.pressed = pressed
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


func _physics_ticks(count: int) -> void:
	for _i in count:
		await get_tree().physics_frame


## Drives the real input action path (Input.parse_input_event) so E/PageDown collisions are caught.
func _test_sit_key_actions() -> void:
	InputSetup.reset_bindings()
	var main := await _fresh_run()
	var world: World = main.world
	var p1 := main.camera.player as Player
	var p2 := main.spawn_player(2, Color.WHITE, Color.CYAN) as Player
	_set_hour(1, 12.0)  # midday: 4x starts OFF so E / PageDown toggles it ON then OFF
	GameClock.set_speed_index(1)
	var bench1 := world.place_building("bench", _spot_near(world, "bench", world.gen.spawn_cell + Vector2i(3, 0))) as Decor
	var bench2 := world.place_building("bench", _spot_near(world, "bench", bench1.cell + Vector2i(2, 0))) as Decor

	# Player 1: E is bound to BOTH p1_next and p1_use; E must toggle 4x without standing.
	bench1.interact(p1)
	await _physics_ticks(2)
	_send_key(KEY_E, true)
	await _physics_ticks(2)
	var p1_e_on_sit := p1.is_sitting()
	var p1_e_on_ff := p1.sit_fast_forward and is_equal_approx(GameClock.speed(), Player.SIT_TIME_SCALE)
	var p1_e_on_speed := GameClock.speed()
	_send_key(KEY_E, false)
	await _physics_ticks(2)
	_send_key(KEY_E, true)
	await _physics_ticks(2)
	var p1_e_off_sit := p1.is_sitting()
	var p1_e_off_ff := not p1.sit_fast_forward and is_equal_approx(GameClock.speed(), 1.0)
	var p1_e_off_speed := GameClock.speed()
	_send_key(KEY_E, false)
	await _physics_ticks(2)
	check(p1_e_on_sit and p1_e_on_ff and p1_e_off_sit and p1_e_off_ff,
		"P1 E key toggles 4x on and off without standing (on=%s/%.1f off=%s/%.1f)" % [p1_e_on_sit, p1_e_on_speed, p1_e_off_sit, p1_e_off_speed])

	# Separate stand paths for P1: Space (use), W (move), Esc (cancel without opening pause menu).
	_send_key(KEY_SPACE, true)
	await _physics_ticks(2)
	var p1_space_stood := not p1.is_sitting()
	_send_key(KEY_SPACE, false)
	await _physics_ticks(2)

	bench1.interact(p1)
	await _physics_ticks(2)
	_send_key(KEY_W, true)
	await _physics_ticks(2)
	var p1_move_stood := not p1.is_sitting()
	_send_key(KEY_W, false)
	await _physics_ticks(2)

	bench1.interact(p1)
	await _physics_ticks(2)
	_send_key(KEY_ESCAPE, true)
	await _physics_ticks(2)
	var p1_esc_stood: bool = not p1.is_sitting() and not bool(main.pause_menu.is_open)
	_send_key(KEY_ESCAPE, false)
	await _physics_ticks(2)
	check(p1_space_stood and p1_move_stood and p1_esc_stood,
		"P1 stands via Space, W movement, or Esc without opening pause (space=%s move=%s esc=%s pause=%s)" % [p1_space_stood, p1_move_stood, p1_esc_stood, main.pause_menu.is_open])

	# Player 2: PageDown toggles 4x without standing; Enter stands.
	bench2.interact(p2)
	await _physics_ticks(2)
	_send_key(KEY_PAGEDOWN, true)
	await _physics_ticks(2)
	var p2_pd_on_sit := p2.is_sitting()
	var p2_pd_on_ff := p2.sit_fast_forward and is_equal_approx(GameClock.speed(), Player.SIT_TIME_SCALE)
	_send_key(KEY_PAGEDOWN, false)
	await _physics_ticks(2)
	_send_key(KEY_PAGEDOWN, true)
	await _physics_ticks(2)
	var p2_pd_off_sit := p2.is_sitting()
	var p2_pd_off_ff := not p2.sit_fast_forward and is_equal_approx(GameClock.speed(), 1.0)
	_send_key(KEY_PAGEDOWN, false)
	await _physics_ticks(2)
	_send_key(KEY_ENTER, true)
	await _physics_ticks(2)
	var p2_enter_stood := not p2.is_sitting()
	_send_key(KEY_ENTER, false)
	await _physics_ticks(2)
	check(p2_pd_on_sit and p2_pd_on_ff and p2_pd_off_sit and p2_pd_off_ff and p2_enter_stood,
		"P2 PageDown toggles 4x without standing and Enter stands (on=%s/%s off=%s/%s stood=%s)" % [p2_pd_on_sit, p2_pd_on_ff, p2_pd_off_sit, p2_pd_off_ff, p2_enter_stood])

	InputSetup.release_player(1)
	InputSetup.release_player(2)
	GameClock.set_speed_index(0)
	main.queue_free()
	await get_tree().process_frame


## Bench part AABBs in building-local space (front = +Z, Y up), matching tools/blender/building_models.py (_bench).
func _bench_part_boxes() -> Array[Dictionary]:
	return [
		{"name": "seat_back", "box": AABB(Vector3(-0.59, 0.39, -0.225), Vector3(1.18, 0.10, 0.25))},
		{"name": "seat_front", "box": AABB(Vector3(-0.59, 0.39, 0.045), Vector3(1.18, 0.10, 0.25))},
		{"name": "back_low", "box": AABB(Vector3(-0.59, 0.60, -0.29), Vector3(1.18, 0.20, 0.12))},
		{"name": "back_high", "box": AABB(Vector3(-0.59, 0.82, -0.29), Vector3(1.18, 0.20, 0.12))},
		{"name": "arm_l", "box": AABB(Vector3(-0.69, 0.585, -0.295), Vector3(0.12, 0.09, 0.59))},
		{"name": "arm_r", "box": AABB(Vector3(0.57, 0.585, -0.295), Vector3(0.12, 0.09, 0.59))},
		{"name": "leg_fl", "box": AABB(Vector3(-0.68, 0.0, 0.195), Vector3(0.10, 0.60, 0.10))},
		{"name": "leg_fr", "box": AABB(Vector3(0.58, 0.0, 0.195), Vector3(0.10, 0.60, 0.10))},
		{"name": "leg_bl", "box": AABB(Vector3(-0.68, 0.0, -0.295), Vector3(0.10, 0.60, 0.10))},
		{"name": "leg_br", "box": AABB(Vector3(0.58, 0.0, -0.295), Vector3(0.10, 0.60, 0.10))},
		{"name": "support_l", "box": AABB(Vector3(-0.68, 0.51, -0.295), Vector3(0.10, 0.52, 0.10))},
		{"name": "support_r", "box": AABB(Vector3(0.58, 0.51, -0.295), Vector3(0.10, 0.52, 0.10))},
		{"name": "rail_l", "box": AABB(Vector3(-0.70, 0.305, -0.28), Vector3(0.14, 0.09, 0.56))},
		{"name": "rail_r", "box": AABB(Vector3(0.56, 0.305, -0.28), Vector3(0.14, 0.09, 0.56))},
	]


## Transforms every vertex of the live skinned `suit` mesh into `bench`'s local space (origin = footprint centre, y = ground).
func _check_live_mesh_vs_bench(model: Node3D, skel: Skeleton3D, bench_origin: Vector3, bench_rot: int, label: String) -> Dictionary:
	var suit_mi: MeshInstance3D = null
	for mi: MeshInstance3D in ModelLoader.mesh_instances(model):
		if mi.name == "suit" and mi.skin != null:
			suit_mi = mi
			break
	if suit_mi == null or skel == null:
		return {"ok": false, "detail": "missing suit mesh or skeleton"}
	skel.force_update_all_bone_transforms()
	var skin := suit_mi.skin
	var joint_mats: Array[Transform3D] = []
	for bi in skin.get_bind_count():
		var bname := skin.get_bind_name(bi)
		var bidx := skel.find_bone(bname) if bname != "" else skin.get_bind_bone(bi)
		joint_mats.append(skel.get_bone_global_pose(bidx) * skin.get_bind_pose(bi))
	var skel_to_world := skel.global_transform
	var bldg_basis_inv := Basis(Vector3.UP, float(posmod(bench_rot, 4)) * -PI * 0.5).inverse()
	var boxes := _bench_part_boxes()
	var worst_depth := 0.0
	var worst_detail := ""
	var hips_min_y := 999.0
	var boot_min_y := 999.0
	var shin_min_z := 999.0
	var chest_min_z := 999.0
	var mesh := suit_mi.mesh
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var bstride := 4 if bones.size() == verts.size() * 4 else 8
		for vi in verts.size():
			var base_b := vi * bstride
			var best_j := bones[base_b]
			var best_w := weights[base_b]
			for k in range(1, bstride):
				if weights[base_b + k] > best_w:
					best_w = weights[base_b + k]
					best_j = bones[base_b + k]
			var local_p := joint_mats[best_j] * verts[vi]
			var world_p := skel_to_world * local_p
			var bench_p := bldg_basis_inv * (world_p - bench_origin)
			var jname := String(skin.get_bind_name(best_j))
			if jname == "anim_pelvis":
				hips_min_y = minf(hips_min_y, bench_p.y)
			elif jname.begins_with("anim_boot_"):
				boot_min_y = minf(boot_min_y, bench_p.y)
			elif jname.begins_with("anim_shin_"):
				shin_min_z = minf(shin_min_z, bench_p.z)
			elif jname == "anim_chest":
				chest_min_z = minf(chest_min_z, bench_p.z)
			for entry: Dictionary in boxes:
				var box: AABB = entry["box"]
				var bmin := box.position
				var bmax := box.position + box.size
				if bench_p.x > bmin.x and bench_p.x < bmax.x and bench_p.y > bmin.y and bench_p.y < bmax.y and bench_p.z > bmin.z and bench_p.z < bmax.z:
					var dx := minf(bench_p.x - bmin.x, bmax.x - bench_p.x)
					var dy := minf(bench_p.y - bmin.y, bmax.y - bench_p.y)
					var dz := minf(bench_p.z - bmin.z, bmax.z - bench_p.z)
					var d := minf(dx, minf(dy, dz))
					if d > worst_depth:
						worst_depth = d
						worst_detail = "%s %s vs %s d=%.4f at %s" % [label, jname, entry["name"], d, bench_p]
	var contact_ok := absf(hips_min_y - Decor.BENCH_SEAT_TOP_Y) <= SEAT_TOLERANCE_M \
		and boot_min_y >= -SEAT_TOLERANCE_M and shin_min_z >= Decor.BENCH_SEAT_FRONT_Z \
		and chest_min_z >= Decor.BENCH_BACK_FRONT_Z
	return {
		"ok": worst_depth <= 0.001 and contact_ok,
		"worst_depth": worst_depth,
		"detail": worst_detail if worst_depth > 0.001 else "hips_y=%.3f boot_y=%.3f shin_z=%.3f pack_z=%.3f" % [hips_min_y, boot_min_y, shin_min_z, chest_min_z],
	}


func _test_stopgap_views_seat_sync() -> void:
	var main := await _fresh_run()
	var world: World = main.world
	var p := main.camera.player as Player
	var views: StopgapViews = main.views
	_set_hour(1, 12.0)
	GameClock.set_speed_index(1)
	var pre_pos := p.global_position
	var v: Dictionary = views._players[p]
	var model: Node3D = v["model"]
	var ap: AnimationPlayer = v["anim"]
	var skel: Skeleton3D = v["skel"]
	var clip_present := ap != null and ap.has_animation("sit")
	var all_ok := true
	var summary := ""
	var failures: Array[String] = []
	for rot in 4:
		var bench_cell := _spot_near(world, "bench", world.gen.spawn_cell + Vector2i(3, 0))
		var bench := world.place_building("bench", bench_cell, rot) as Decor
		bench.interact(p)
		views._sync_players(0.016)
		var expected := Decor.seat_world_transform("bench", Space.to_3d(bench.global_position, 0.0), bench.rot, 0.0)
		var use_clip := clip_present and bool(expected["use_sit_clip"])
		var exp_pos: Vector3 = expected["clip_position"] if use_clip else expected["position"]
		var pos_ok := Vector2(model.position.x, model.position.z).distance_to(Vector2(exp_pos.x, exp_pos.z)) < 0.005
		var yaw_ok := absf(angle_difference(model.rotation.y, float(expected["yaw"]))) < 0.005
		var mode_ok := (ap.active and ap.current_animation == "sit") if use_clip else (ap == null or not ap.active)
		var logic_kept_safe := p.global_position.is_equal_approx(pre_pos)
		var bench_ground_y := views.terrain.height_at_px(bench.global_position)
		var bench_origin := Space.to_3d(bench.global_position, bench_ground_y)
		var geo_ok := true
		if use_clip:
			var clip_len := ap.get_animation("sit").length
			for frac: float in [0.0, 0.25, 0.5, 0.75]:
				ap.play("sit", 0.0)
				ap.seek(clip_len * frac, true)
				var res := _check_live_mesh_vs_bench(model, skel, bench_origin, rot, "rot%d@%.2f" % [rot, frac])
				if not bool(res["ok"]):
					geo_ok = false
					failures.append(String(res["detail"]))
				elif rot == 0 and frac == 0.0:
					summary = String(res["detail"])
		else:
			var res := _check_live_mesh_vs_bench(model, skel, bench_origin, rot, "rot%d_proc" % rot)
			geo_ok = bool(res["ok"])
			if not geo_ok:
				failures.append(String(res["detail"]))
			else:
				summary = String(res["detail"])
		if not (pos_ok and yaw_ok and mode_ok and logic_kept_safe and geo_ok):
			all_ok = false
			failures.append("rot%d(pos=%s yaw=%s mode=%s safe=%s geo=%s)" % [rot, pos_ok, yaw_ok, mode_ok, logic_kept_safe, geo_ok])
		p.stand()
		views._sync_players(0.016)
		world.remove_building(bench.cell)
	var resumed := ap == null or ap.active
	var diag := summary if failures.is_empty() else "; ".join(failures)
	check(all_ok and resumed,
		"StopgapViews seats player on bench with live pose and zero clipping across all 4 rotations (clip=%s resumed=%s %s)" % [clip_present, resumed, diag])

	# Bonfire must stay on the procedural ground pose (the sit clip floats 0.49 m above ground).
	var fire_cell := _spot_near(world, "bonfire", world.gen.spawn_cell + Vector2i(5, 0))
	var fire := world.place_building("bonfire", fire_cell) as Bonfire
	fire.interact(p)
	views._sync_players(0.016)
	var fire_uses_ground_pose := ap == null or not ap.active
	var fire_hips_y := _bone_model_pos(model, skel, "anim_pelvis").y - Decor.COLONIST_HIPS_BOTTOM_BELOW_PELVIS
	p.stand()
	views._sync_players(0.016)
	var fire_resumed := ap == null or ap.active
	check(fire_uses_ground_pose and absf(fire_hips_y) <= SEAT_TOLERANCE_M and fire_resumed,
		"StopgapViews uses procedural ground pose for bonfire instead of floating chair clip (ground_pose=%s hips_y=%.3f resumed=%s)" % [fire_uses_ground_pose, fire_hips_y, fire_resumed])
	GameClock.set_speed_index(0)
	main.queue_free()
	await get_tree().process_frame
