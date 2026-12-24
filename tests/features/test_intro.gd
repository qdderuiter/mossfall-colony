extends "res://tests/test_base.gd"
## The intro cinematic (#311, #312, #313) and how a new game plays it (#765).

const INTRO := preload("res://scenes/intro/intro_cinematic.tscn")
const SHOT_STARTS := {"shot_01": 0.0, "shot_02": 5.0, "shot_03": 9.0, "shot_04": 12.5, "shot_05": 16.5}  # docs/art-direction/intro-cinematic.md
const SAMPLES_PER_SECOND := 30.0
const MAX_SHAKE := 1.0  # CinematicShot.SHAKE_DEGREES at its fullest
const MAX_GLOW := 0.6  # glow_intensity of any environment in the intro
const MAX_BITS := 450  # pieces of soil, leaf, dust and spark in the whole crash
const MAX_FLASH_SECONDS := 0.35
const CUT_OUTS: Array[BaseMaterial3D.Transparency] = [
	BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR, BaseMaterial3D.TRANSPARENCY_ALPHA_HASH,
]
const HANDOFF_ZOOMS: Array[float] = [1.25, 2.0]
const CLEAR_FILM: Array[String] = ["fade", "flash", "letterbox", "vignette", "grain"]  # each hides or tints the picture above 0
const FAST := 40.0  # times normal speed, so the whole Timeline runs in under a second
const OPTIONS := preload("res://scenes/menu/game_options.tscn")
const MAIN_MENU := preload("res://scenes/menu/main_menu.tscn")
const CHOSEN := 2  # a character preset that is not the default one
const SAVE_SLOT := 3
const LAST_SHOT := 0.5  # seconds before the handoff, inside the shot that films the run

var _finished := 0
var _skipped := 0


func run() -> bool:
	var intro: IntroCinematic = INTRO.instantiate()
	add_child(intro)
	intro.finished.connect(func() -> void: _finished += 1)
	intro.skipped.connect(func() -> void: _skipped += 1)
	_test_shots(intro)
	await _test_play_and_skip(intro)
	_test_fire_and_crash(intro)
	await _test_handoff(intro)
	intro.free()
	await _test_waits_for_play()
	await _test_new_game()
	await _test_skip_devices()
	await _test_setting()
	await _test_load_and_join()
	return true


func _test_shots(intro: IntroCinematic) -> void:
	var timeline := intro.get_node("Timeline") as AnimationPlayer
	var animation := timeline.get_animation(IntroCinematic.ANIMATION)
	timeline.play(IntroCinematic.ANIMATION)
	timeline.pause()
	var on_time := true
	var on_camera := true
	for marker: String in SHOT_STARTS:
		var start: float = SHOT_STARTS[marker]
		on_time = on_time and animation.has_marker(marker) and is_equal_approx(animation.get_marker_time(marker), start)
		timeline.seek(start, true, true)
		var camera := get_viewport().get_camera_3d()
		on_camera = on_camera and camera != null and String(camera.get_parent().name).begins_with(marker)
	check(on_time, "intro: Timeline has a marker for every shot at the cue sheet's times (#311)")
	check(on_camera, "intro: each shot marker switches to that shot's own camera (#311)")


func _test_play_and_skip(intro: IntroCinematic) -> void:
	var timeline := intro.get_node("Timeline") as AnimationPlayer
	var length := timeline.get_animation(IntroCinematic.ANIMATION).length
	var flight := intro.get_node("Sound/Approach") as AudioStreamPlayer

	intro.skip()
	check(_skipped == 0, "intro: skip() does nothing before play() (#311)")

	intro.play()
	await get_tree().process_frame
	await get_tree().process_frame
	check(flight.playing and intro.clock < 1.0, "intro: play() starts from the first frame with the flight sound (#311)")
	intro.skip()
	intro.skip()
	await get_tree().process_frame
	check(_skipped == 1 and _finished == 0 and is_equal_approx(intro.clock, length),
		"intro: skip() holds the last frame and emits skipped once (#311)")

	intro.play()
	timeline.speed_scale = FAST
	await intro.finished
	await get_tree().process_frame
	check(_finished == 1 and _skipped == 1 and is_equal_approx(intro.clock, length),
		"intro: playing again after a skip runs to the last frame and emits finished once (#311)")


## The two acceptance bullets of #312.
func _test_fire_and_crash(intro: IntroCinematic) -> void:
	var timeline := intro.get_node("Timeline") as AnimationPlayer
	var animation := timeline.get_animation(IntroCinematic.ANIMATION)
	var film := (intro.get_node("Film/Picture") as CanvasItem).material as ShaderMaterial
	timeline.play(IntroCinematic.ANIMATION)
	timeline.pause()
	var shake := 0.0
	var flash_starts: Array[float] = []
	var flash_frames := 0
	var lit := false
	for i in int(animation.length * SAMPLES_PER_SECOND) + 1:
		var time := i / SAMPLES_PER_SECOND
		timeline.seek(time, true, true)
		var shot := get_viewport().get_camera_3d().get_parent() as CinematicShot
		shake = maxf(shake, shot.shake)
		var flash: float = film.get_shader_parameter("flash")
		if flash > 0.0:
			flash_frames += 1
			if not lit:
				flash_starts.append(time)
		lit = flash > 0.0
	var bits := 0
	for burst: Burst in intro.find_children("*", "Burst", true, false):
		bits += burst.multimesh.instance_count
	var glow := 0.0
	for camera: Camera3D in intro.find_children("*", "Camera3D", true, false):
		if camera.environment:
			glow = maxf(glow, camera.environment.glow_intensity)
	var one_flash := flash_starts.size() == 1 and flash_starts[0] > animation.get_marker_time("impact") \
			and flash_frames / SAMPLES_PER_SECOND <= MAX_FLASH_SECONDS
	check(one_flash and shake <= MAX_SHAKE and glow <= MAX_GLOW and bits > 0 and bits <= MAX_BITS,
		"intro: reentry and impact stay within the caps for shake, bloom and bits, with one brief flash (#312) %s"
		% [{"flashes": flash_starts, "shake": shake, "glow": glow, "bits": bits}])
	var bad := _bare_or_cut_out(intro)
	check(bad.is_empty(), "intro: every surface has a material and shader, and none is a cut-out card (#312) %s" % [bad])


## The last shot films a real run and gives it back (#313).
func _test_handoff(intro: IntroCinematic) -> void:
	var main: Node3D = await _fresh_run()
	var timeline := intro.get_node("Timeline") as AnimationPlayer
	var rig: CameraRig = main.get("camera")
	var hud: CanvasLayer = main.get("hud")
	var animation := timeline.get_animation(IntroCinematic.ANIMATION)

	intro.play(main)
	var held := not main.visible and not main.can_process() and not hud.visible and GameSession.typing
	intro.skip()
	var given_back: bool = main.visible and main.can_process() and hud.visible and not GameSession.typing \
			and rig.current and not GameClock.is_paused()
	check(held and given_back and animation.has_marker("hatch_open")
			and is_equal_approx(animation.get_marker_time("handoff"), intro.length()),
		"intro: the run stands still and hidden until the handoff, which returns its camera, HUD and keys (#313)")

	var same := true
	for zoom in HANDOFF_ZOOMS:
		rig.base_zoom = zoom
		rig.snap_to_target()
		intro.play(main)
		timeline.seek(intro.length(), true, true)
		same = same and _matches(get_viewport().get_camera_3d(), rig) and _picture_is_clear(intro)
		intro.skip()
	check(same, "intro: the last frame has the CameraRig's place, angle and size at zoom 1.25 and 2.0, with nothing over it (#313)")
	# Seeking to the end can leave skip() nothing to stop, and later areas need the keys (GameSession.typing).
	(intro.get_node("Shots/shot_05_aftermath/Set") as AftermathSet).hand_over()
	main.free()


## The run's own build adds the intro some frames before the loading screen lifts.
func _test_waits_for_play() -> void:
	var main: Node3D = await _fresh_run()
	var playback := IntroPlayback.new(main)
	main.add_child(playback)
	var timeline := playback.get_child(0).get_node("Timeline") as AnimationPlayer
	var waits := not timeline.is_playing() and not playback.is_processing_input() and main.visible
	playback.play()
	check(waits and timeline.is_playing() and playback.is_processing_input() and not main.visible,
		"intro: added to a run it is built and waits, leaving the clicks to the loading screen, until play() starts it")
	(playback.get_child(0) as IntroCinematic).skip()  # gives the keys back for the areas that follow
	main.free()


func _matches(shot: Camera3D, rig: CameraRig) -> bool:
	return shot != rig and shot.global_transform == rig.global_transform and shot.projection == rig.projection \
			and shot.size == rig.size and shot.near == rig.near and shot.far == rig.far


## Nothing of the intro covers the game: no film effect, no smoke, and the colonist stands where the game has it.
func _picture_is_clear(intro: IntroCinematic) -> bool:
	var film := (intro.get_node("Film/Picture") as CanvasItem).material as ShaderMaterial
	for effect in CLEAR_FILM:
		if not is_zero_approx(film.get_shader_parameter(effect)):
			return false
	for burst: Burst in intro.get_node("Shots/shot_05_aftermath/Set/Bursts").get_children():
		# The headless renderer keeps no instance transforms, so go by the moment the last bit dies.
		if burst.life <= 0.0 or burst.starts + burst.lasts + burst.life > intro.length():
			return false
	var body := get_tree().root.find_child("Colonist1", true, false).get_node("footprint") as Node3D
	return body.is_visible_in_tree() and body.transform.is_equal_approx(Transform3D.IDENTITY)


## A missing shader or texture draws magenta, and an alpha cut-out leaves a hard edge.
func _bare_or_cut_out(intro: IntroCinematic) -> Array[String]:
	var bad: Array[String] = []
	for node: GeometryInstance3D in intro.find_children("*", "GeometryInstance3D", true, false):
		for material in _materials_of(node):
			var shaded := material as ShaderMaterial
			var plain := material as BaseMaterial3D
			if material == null or (shaded and shaded.shader == null) or (plain and plain.transparency in CUT_OUTS):
				bad.append(String(node.name))
	return bad


func _materials_of(node: GeometryInstance3D) -> Array[Material]:
	if node.material_override:
		return [node.material_override]
	var materials: Array[Material] = []
	var single := node as MeshInstance3D
	var many := node as MultiMeshInstance3D
	var mesh: Mesh = many.multimesh.mesh if many else single.mesh
	for i in mesh.get_surface_count():
		materials.append(single.get_active_material(i) if single else mesh.surface_get_material(i))
	return materials


## Presses Launch on the options screen, with a loading planet standing in so `Transition.go` leaves the
## test scene alone, and builds the run behind it as the game does.
func _launch() -> Node3D:
	var planet := LoadingPlanet.new()
	add_child(planet)
	Transition.loading = planet
	var options: Control = OPTIONS.instantiate()
	add_child(options)
	options.launch()
	options.free()
	var done: Array[bool] = [false]
	planet.finished.connect(func() -> void: done[0] = true)
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	main.set("world_seed", 42)
	add_child(main)
	while not done[0]:
		await get_tree().process_frame
	Transition.loading = null
	planet.free()
	await get_tree().process_frame
	return main


func _playing(main: Node3D) -> IntroCinematic:
	var playback := main.get_node_or_null("IntroPlayback")
	return playback.get_child(0) as IntroCinematic if playback else null


## True when the models of the run have the detail tier for the first picture of the last shot, which shows the
## ground bigger than the game camera does.
func _ready_for_last_shot(main: Node3D, intro: IntroCinematic) -> bool:
	var shot := intro.get_node("Shots/shot_05_aftermath") as AftermathShot
	var seen_px_per_m: float = (main.get("views") as StopgapViews).get("_view_ppm")
	return shot.view_share < 1.0 and is_equal_approx(seen_px_per_m, Space.px_per_metre(main.get("camera")) / shot.view_share)


## The HUD, the keys, the sound and the camera are the player's and the clock runs.
func _in_play(main: Node3D) -> bool:
	var rig: CameraRig = main.get("camera")
	var hud: CanvasLayer = main.get("hud")
	return main.visible and main.can_process() and hud.visible and rig.current and not GameSession.typing \
			and not GameSession.menu_open and not GameClock.is_paused() and main.get_node("Ambience").can_process() \
			and main.get_node("Music").can_process()


## Waits for the intro to remove itself, which it does once its sound has faded.
func _gone(main: Node3D) -> bool:
	await get_tree().create_timer(IntroCinematic.SOUND_FADE_SECONDS * 2.0).timeout
	return main.get_node_or_null("IntroPlayback") == null


func _test_new_game() -> void:
	GameSession.set_character(1, Characters.PRESETS[CHOSEN].id)
	var main := await _launch()
	var intro := _playing(main)
	var player: Player = main.get_node("Logic/Objects/Player1")
	var started := intro != null and intro.clock < 1.0 and not main.visible and not main.can_process() \
			and player.suit_color == Characters.PRESETS[CHOSEN].suit
	check(started and _ready_for_last_shot(main, intro),
		"intro: behind the loading screen the run's models get ready for the closer picture its last shot opens with")
	if started:
		(intro.get_node("Timeline") as AnimationPlayer).speed_scale = FAST
		await intro.finished
	check(started and _in_play(main) and await _gone(main),
		"intro: a new game plays it over the loaded run with the chosen colonist, then HUD, input and audio are back (#765)")
	main.free()
	GameSession.character_ids.clear()


func _send(event: InputEvent, down: bool) -> void:
	event.set("pressed", down)
	Input.parse_input_event(event)
	for i in 2:
		await get_tree().physics_frame
	await get_tree().process_frame


func _test_skip_devices() -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_SPACE
	key.physical_keycode = KEY_SPACE  # also p1_use, which must not fire in the game
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = get_viewport().get_visible_rect().size / 2.0
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_A
	var same: Array[String] = []
	for event: InputEvent in [key, click, pad]:
		var main := await _launch()
		var intro := _playing(main)
		if intro == null:
			main.free()
			continue
		(intro.get_node("Timeline") as AnimationPlayer).seek(intro.length() - LAST_SHOT, true, true)
		var player: Player = main.get_node("Logic/Objects/Player1")
		await _send(event, true)
		var held: bool = not _in_play(main) and not player.get("_mine_click")
		await _send(event, false)
		if held and _in_play(main) and not player.get("_mine_click") and not Input.is_action_pressed("p1_use") \
				and is_equal_approx(intro.clock, intro.length()) and await _gone(main):
			same.append(event.get_class())
		main.free()
	# A button held through the natural end of the last shot does not mine either.
	var main := await _launch()
	var intro := _playing(main)
	var no_carry := false
	if intro != null:
		var timeline := intro.get_node("Timeline") as AnimationPlayer
		timeline.seek(intro.length() - LAST_SHOT, true, true)
		await _send(click, true)
		await intro.finished
		await get_tree().physics_frame
		no_carry = not (main.get_node("Logic/Objects/Player1") as Player).get("_mine_click")
		await _send(click, false)
		no_carry = no_carry and _in_play(main)
	main.free()
	check(same.size() == 3 and no_carry,
		"intro: keyboard, mouse and gamepad skip to the same play state as the end, with no click or use carried over (#765) %s" % [same])


func _test_setting() -> void:
	var was := GameSettings.play_intro
	GameSettings.reset_defaults()
	var on_by_default := GameSettings.play_intro
	var menu: Control = MAIN_MENU.instantiate()
	add_child(menu)
	await get_tree().process_frame
	menu._on_settings()
	var toggle: CheckButton = null
	for button: CheckButton in menu.find_children("*", "CheckButton", true, false):
		if button.text == "PLAY INTRO":
			toggle = button
	var listed := toggle != null
	if listed:
		toggle.button_pressed = false
	menu.free()
	GameSettings.play_intro = true
	GameSettings.load_and_apply()
	var saved_off := not GameSettings.play_intro
	InputSetup.set_menu_pad(false)
	var main := await _launch()
	check(on_by_default and listed and saved_off and _playing(main) == null and _in_play(main),
		"intro: a saved settings toggle, on by default, turns it off (#765)")
	main.free()
	GameSettings.play_intro = was
	GameSettings.save()


func _test_load_and_join() -> void:
	var first: Node3D = await _fresh_run()
	var plain := _playing(first) == null and not GameSession.play_intro
	first.save_to(SAVE_SLOT)
	var data: Dictionary = first.save_data()
	first.free()
	var clean := true
	for joined: bool in [false, true]:
		GameSession.pending_load = SaveSystem.read(SAVE_SLOT)
		if joined:
			GameSession.pending_load = data.duplicate(true)
			GameSession.pending_load["mirror"] = true
			GameSession.pending_load["seat"] = 1
		GameSession.play_intro = true  # even if a launch had asked for it
		var main: Node3D = await _fresh_run()
		clean = clean and _playing(main) == null and not GameSession.play_intro and main.visible
		main.free()
	SaveSystem.delete(SAVE_SLOT)
	check(plain and clean, "intro: loading a save and joining a co-op game never play it (#765)")
