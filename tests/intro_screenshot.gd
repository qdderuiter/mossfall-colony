extends Node
## Captures frames of the intro cinematic, or times it. Needs a display (not --headless):
##   godot --path . --resolution 1600x900 --fixed-fps 60 res://tests/intro_screenshot.tscn -- out=/tmp/intro times=3.5,9.6
## out: folder for the stills, named by their Timeline second. times: seconds to capture.
## seed=42 also starts that run, for the last shot. Add zooms=1.25,2.0 to save the last frame (handoff_z1.25_intro.png) and
## the game right after the handoff (_game.png, HUD hidden; _hud.png) at each zoom, and print how many pixels differ.
## perf=1 plays the Timeline once in real time instead and prints average and worst frame times per shot.
## Run that with --disable-vsync in place of --fixed-fps, through the exclusive lane of tools/local-compute.ps1.

const INTRO := preload("res://scenes/intro/intro_cinematic.tscn")
const SETTLE_FRAMES := 3  # The sky renders its gas one frame behind the camera.
const WARMUP_FRAMES := 30
const USEC_PER_MS := 1000.0
const ZOOM_SETTLE_FRAMES := 10  # Shadows, plants and temporal effects catch up with a new zoom.
const VISIBLE_STEP := 8  # Two pixels count as different from this many levels of 255 in any channel.

var args := {}
var _main: Node3D  # The run the last shot films, or null.


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	GameSettings.apply_to_viewport(get_viewport())
	if args.has("seed"):
		SaveSystem.dir = "user://screenshot_saves"  # never touch the real saves
		GameSettings.path = "user://screenshot_settings.cfg"
		_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
		_main.set("world_seed", int(args.seed))
		add_child(_main)
	var intro: IntroCinematic = INTRO.instantiate()
	add_child(intro)
	await _frames(WARMUP_FRAMES)
	if args.get("perf") == "1":
		await _time(intro)
	else:
		await _capture(intro)
		for zoom in String(args.get("zooms", "")).split(",", false):
			await _capture_handoff(intro, zoom)
	get_tree().quit()


func _capture(intro: IntroCinematic) -> void:
	var timeline := intro.get_node("Timeline") as AnimationPlayer
	intro.play(_main)
	timeline.pause()
	for text in String(args.get("times", "3")).split(",", false):
		timeline.seek(float(text), true, true)
		await _frames(SETTLE_FRAMES)
		await _save("t%05.2f" % float(text))


## The last frame of the intro and the same moment in the game, with the clock stopped so nothing else moves.
func _capture_handoff(intro: IntroCinematic, zoom: String) -> void:
	var timeline := intro.get_node("Timeline") as AnimationPlayer
	var rig: CameraRig = _main.get("camera")
	rig.base_zoom = float(zoom)
	rig.snap_to_target()
	intro.play(_main)
	timeline.seek(intro.length(), true, true)
	timeline.pause()
	GameClock.set_speed_index(0)
	await _frames(ZOOM_SETTLE_FRAMES)
	var last := await _save("handoff_z%s_intro" % zoom)
	timeline.play()
	intro.skip()
	GameClock.set_speed_index(0)
	var covers: Array[CanvasLayer] = []
	for layer: CanvasLayer in _main.find_children("*", "CanvasLayer", true, false):
		if layer.visible:
			covers.append(layer)
			layer.hide()
	await _frames(ZOOM_SETTLE_FRAMES)
	var game := await _save("handoff_z%s_game" % zoom)
	for layer in covers:
		layer.show()
	await _frames(SETTLE_FRAMES)
	await _save("handoff_z%s_hud" % zoom)
	print("MATCH zoom %s: %d of %d pixels differ" % [zoom, _differing(last, game), last.get_width() * last.get_height()])


func _differing(a: Image, b: Image) -> int:
	var count := 0
	for y in a.get_height():
		for x in a.get_width():
			var one := a.get_pixel(x, y)
			var other := b.get_pixel(x, y)
			var step := maxi(absi(one.r8 - other.r8), maxi(absi(one.g8 - other.g8), absi(one.b8 - other.b8)))
			if step >= VISIBLE_STEP:
				count += 1
	return count


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _save(file: String) -> Image:
	await RenderingServer.frame_post_draw
	var picture := get_viewport().get_texture().get_image()
	picture.save_png("%s/%s.png" % [args.get("out", "/tmp"), file])
	return picture


func _time(intro: IntroCinematic) -> void:
	var timeline := intro.get_node("Timeline") as AnimationPlayer
	var intro_animation := timeline.get_animation(IntroCinematic.ANIMATION)
	var root := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(root, true)
	var frames := {}  # marker -> frame times in ms
	var gpu := {}  # marker -> GPU times in ms
	intro.play(_main)
	await get_tree().process_frame
	var last := Time.get_ticks_usec()
	while timeline.is_playing():
		var shot := intro_animation.get_prev_marker(intro.clock + 0.001)
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		if not frames.has(shot):
			frames[shot] = []
			gpu[shot] = 0.0
		(frames[shot] as Array).append((now - last) / USEC_PER_MS)
		gpu[shot] += RenderingServer.viewport_get_measured_render_time_gpu(root)
		last = now
	for shot: StringName in frames:
		var times: Array = frames[shot]
		var total: float = times.reduce(func(sum: float, ms: float) -> float: return sum + ms, 0.0)
		print("PERF %s: %d frames, average %.2f ms, worst %.2f ms, GPU average %.2f ms" % [
			shot, times.size(), total / times.size(), float(times.max()), float(gpu[shot]) / times.size()])
