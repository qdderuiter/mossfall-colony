extends "res://tests/test_base.gd"
## The intro cinematic: what the game flow hooks into (#311, #312, #313).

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
