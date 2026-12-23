extends "res://tests/test_base.gd"
## Pickaxe swing timing.

const DT := 1.0 / 60.0


func run() -> bool:
	_test_swing_phases()
	await _test_strike_lands_with_the_resource()
	return true


## Issue #741: wind-up, strike and recovery for every deposit, each stepped by hand at 60 ticks per second.
func _test_swing_phases() -> void:
	print("Pick swing")
	var late: Array[String] = []
	var jumps: Array[String] = []
	for type: String in Items.DEPOSITS:
		var seconds: float = Items.DEPOSITS[type].hit_time
		var fastest := 1.0 / minf(seconds, PickSwing.CLIP_SECONDS) * DT * 1.05  # one clip per hit, or its natural speed
		var swing := PickSwing.new()
		var progress := 0.0
		for tick in ceili(seconds / DT) * 3:
			var before := swing.phase
			progress += DT / seconds
			if progress >= 1.0:  # Player sets it back to 0 on the tick the hit lands, and shows no swing for that tick
				progress = 0.0
				swing.release(DT)
				if not is_equal_approx(swing.phase, PickSwing.IMPACT):
					late.append("%s %.3f" % [type, swing.phase])
			else:
				swing.follow(progress, seconds)
			if fposmod(swing.phase - before, 1.0) > fastest:
				jumps.append("%s %.3f to %.3f" % [type, before, swing.phase])
	check(late.is_empty(), "the pick is at its impact pose when each deposit's hit lands %s" % [late])
	check(jumps.is_empty(), "the swing runs from recovery into the next wind-up without a jump %s" % [jumps])

	var swing := PickSwing.new()
	swing.follow(0.3, PickSwing.CLIP_SECONDS)
	swing.release(DT)
	check(not swing.is_active(), "letting go during the wind-up drops the swing")
	swing.follow(0.99, PickSwing.CLIP_SECONDS)
	swing.release(DT)
	var recovering := swing.is_active()
	for tick in ceili(PickSwing.CLIP_SECONDS / DT):
		swing.release(DT)
	check(recovering and not swing.is_active(), "after the last hit the pick recovers, then the swing ends")


## The same through the real game: hold use on a rock and look at the clip when the resource is granted.
func _test_strike_lands_with_the_resource() -> void:
	var main := await _fresh_run()
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var view: Dictionary = main.views._players[p]
	var clip: AnimationPlayer = view.anim
	GameClock.set_speed_index(1)
	await get_tree().process_frame
	await get_tree().process_frame
	check(clip.current_animation == "idle_pick" and (view.picks as Array).all(func(mi: MeshInstance3D) -> bool: return mi.visible),
		"the colonist stands with the pick in both hands")
	var rock := Vector2i(-1, -1)
	for c: Vector2i in world.gen.deposits:
		if world.gen.deposits[c].type == "iron" and world.gen.is_walkable(c + Vector2i.LEFT):
			rock = c
			break
	p.global_position = world.center_of(rock + Vector2i.LEFT)
	p.facing = Vector2.RIGHT
	var hits: Array[int] = []
	world.deposit_mined.connect(func(_cell: Vector2i, _item: String) -> void: hits.append(Engine.get_physics_frames()))
	Input.action_press("p1_use")
	var phases: Array[float] = []
	var seen := 0
	for tick in 60 * 3:
		await get_tree().process_frame
		if hits.size() > seen:
			seen = hits.size()
			phases.append((view.motion as StopgapViews.PlayerMotion).swing.phase)
	Input.action_release("p1_use")
	var frame := 2.0 * DT / PickSwing.CLIP_SECONDS
	check(phases.size() >= 2 and phases.all(func(at: float) -> bool: return absf(at - PickSwing.IMPACT) <= frame),
		"mining iron in the game grants each ore as the pick strikes %s" % [phases])
	GameClock.set_speed_index(0)
	main.queue_free()
	await get_tree().process_frame
