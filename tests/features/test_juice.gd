extends "res://tests/test_base.gd"
## Mining juice.


func run() -> bool:
	await _test_mining_juice()
	return true


## Issue #211 (trimmed deterministic checks): chime pitch rules, chunk lifetime/pooling,
## pickup arc + magnet math, and floating label merge/fade. Micro-benchmark and fragile loops removed.
func _test_mining_juice() -> void:
	print("Mining and pickup juice (#211, deterministic)")
	var tag := "juice: "
	var orig_float := GameSettings.floating_numbers
	GameSettings.floating_numbers = false
	GameSettings.save()
	GameSettings.floating_numbers = true
	GameSettings.load_and_apply()
	check(not GameSettings.floating_numbers, tag + "Floating numbers setting saves and loads back")
	GameSettings.floating_numbers = orig_float
	GameSettings.save()

	# Pickup chime: +1 semitone per item within 1.5 s up to +7, resets after 1.5 s idle.
	var chime := PickupChime.new()
	var steps_ok := is_equal_approx(chime.next_pitch(), 1.0)
	for s in range(1, PickupChime.MAX_SEMITONES + 1):
		chime.advance(0.25)
		var ps := chime.next_pitch()
		steps_ok = steps_ok and chime.semitones == s and is_equal_approx(ps, pow(2.0, float(s) / 12.0))
	chime.advance(0.2)
	var p_cap := chime.next_pitch()
	steps_ok = steps_ok and chime.semitones == PickupChime.MAX_SEMITONES and is_equal_approx(p_cap, pow(2.0, float(PickupChime.MAX_SEMITONES) / 12.0))
	chime.advance(PickupChime.RESET_IDLE)
	var p_reset := chime.next_pitch()
	steps_ok = steps_ok and chime.semitones == 0 and is_equal_approx(p_reset, 1.0)
	check(steps_ok, tag + "chime steps +1 semitone up to +7 and resets after idle")
	chime.free()

	var main := await _fresh_run()
	var world: World = main.world
	var juice: Juice = main.juice
	var p: Player = main.get_node("Logic/Objects/Player1")
	check(juice != null and juice._chunk_mmi != null and juice._pickup_mmi != null, tag + "main wires pooled Juice MultiMeshes")

	var copper_col: Color = Items.DEPOSITS.copper.color
	var count_one := juice.emit_chunks(p.global_position, copper_col)
	check(count_one >= 6 and count_one <= 10 and juice.active_chunk_count() == count_one, tag + "mining hit emits 6..10 chunks (%d)" % count_one)
	juice.step(0.75)
	check(juice.active_chunk_count() == count_one, tag + "chunks stay alive at 0.75 s")
	juice.step(0.06)
	check(juice.active_chunk_count() == 0, tag + "chunks clear after 0.8 s")

	# Pickup 0.3 s pop arc and 2.5-cell magnet radius.
	p.inventory.clear()
	p.global_position = world.center_of(world.gen.spawn_cell + Vector2i(0, 4))
	var arc_pk := Pickup.new()
	arc_pk.item_id = "iron_ore"
	main.objects.add_child(arc_pk)
	arc_pk.global_position = p.global_position + Vector2(float(World.TILE), 0.0)
	arc_pk._vel = Vector2.ZERO
	arc_pk.step(0.15)
	check(arc_pk.is_in_arc() and arc_pk.magnet_target == null, tag + "pickup stays in arc at 0.15 s")
	arc_pk.step(0.16)
	check(not arc_pk.is_in_arc() and arc_pk.magnet_target == p, tag + "pickup finishes 0.3 s arc and engages magnet")
	arc_pk.queue_free()

	# Floating text merge within 0.5 s and fade after 1.0 s.
	juice._floats.clear()
	juice.record_pickup("iron_ore", 1, p, false)
	juice.step(0.4)
	juice.record_pickup("iron_ore", 2, p, false)
	check(juice.floating_count() == 1 and juice.floating_text(0) == "+3 Iron ore", tag + "same-item pickup within 0.5 s merges")
	juice.step(0.6)
	juice.record_pickup("iron_ore", 1, p, false)
	check(juice.floating_count() == 2, tag + "pickup after 0.5 s opens a new label")
	juice.step(0.45)
	check(juice.floating_count() == 1, tag + "older label fades after 1.0 s")
	juice.step(0.6)
	check(juice.floating_count() == 0, tag + "second label fades after 1.0 s")
	GameSettings.floating_numbers = false
	juice.record_pickup("iron_ore", 1, p, false)
	check(juice.floating_count() == 0, tag + "Floating numbers off suppresses new labels")
	GameSettings.floating_numbers = true

	main.queue_free()
	await get_tree().process_frame
	_clear_test_saves()
