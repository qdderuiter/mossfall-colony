extends Node
## Captures frames of the intro cinematic, or times it. Needs a display (not --headless):
##   godot --path . --resolution 1600x900 --fixed-fps 60 res://tests/intro_screenshot.tscn -- out=/tmp/intro times=3.5,9.6
## out: folder for the stills, named by their Timeline second. times: seconds to capture.
## perf=1 plays the Timeline once in real time instead and prints average and worst frame times per shot.
## Run that with --disable-vsync in place of --fixed-fps, through the exclusive lane of tools/local-compute.ps1.

const INTRO := preload("res://scenes/intro/intro_cinematic.tscn")
const SETTLE_FRAMES := 3  # The sky renders its gas one frame behind the camera.
const WARMUP_FRAMES := 30
const USEC_PER_MS := 1000.0

var args := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	GameSettings.apply_to_viewport(get_viewport())
	var intro: IntroCinematic = INTRO.instantiate()
	add_child(intro)
	for i in WARMUP_FRAMES:
		await get_tree().process_frame
	if args.get("perf") == "1":
		await _time(intro)
	else:
		await _capture(intro)
	get_tree().quit()


func _capture(intro: IntroCinematic) -> void:
	var timeline := intro.get_node("Timeline") as AnimationPlayer
	timeline.play(IntroCinematic.ANIMATION)
	timeline.pause()
	for text in String(args.get("times", "3")).split(",", false):
		timeline.seek(float(text), true, true)
		for i in SETTLE_FRAMES:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/t%05.2f.png" % [args.get("out", "/tmp"), float(text)])


func _time(intro: IntroCinematic) -> void:
	var timeline := intro.get_node("Timeline") as AnimationPlayer
	var intro_animation := timeline.get_animation(IntroCinematic.ANIMATION)
	var root := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(root, true)
	var frames := {}  # marker -> frame times in ms
	var gpu := {}  # marker -> GPU times in ms
	intro.play()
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
