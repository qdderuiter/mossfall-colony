class_name AutoQuality
extends Node
## With the Auto preset, watches the running game and steps the quality down when frames lose their headroom.

const GPU_BUDGET_MS := 12.5  # three quarters of a 60 FPS frame, so a quarter stays free for busier moments
const SLOW_FRAME_MS := 20.0  # under 50 FPS: clearly not holding 60, whatever the GPU time says
const HITCH_MS := 250.0  # longer frames are loads or a dragged window, not the quality's cost
const WARMUP_S := 10.0  # a fresh scene is still compiling shaders and building
const WINDOW_S := 5.0
const SLOW_SHARE := 0.25  # this share of slow frames in a window steps the quality down

var _wait_s := WARMUP_S
var _window_s := 0.0
var _frames := 0
var _slow := 0


func _ready() -> void:
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)


func _process(delta: float) -> void:
	if DisplayServer.get_name() == "headless" or not get_window().has_focus():
		return
	if get_parent().get_children().any(func(c: Node) -> bool: return c is IntroPlayback):
		return
	var real_delta := delta / maxf(Engine.time_scale, 0.001)
	sample(real_delta * 1000.0, RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()))


## Counts one frame; `gpu_ms` is 0 where the driver cannot measure it.
func sample(frame_ms: float, gpu_ms: float) -> void:
	if GameSettings.graphics_preset != GameSettings.PRESET_AUTO or frame_ms > HITCH_MS:
		return
	if _wait_s > 0.0:
		_wait_s -= frame_ms / 1000.0
		return
	_window_s += frame_ms / 1000.0
	_frames += 1
	if frame_ms > SLOW_FRAME_MS or gpu_ms > GPU_BUDGET_MS:
		_slow += 1
	if _window_s < WINDOW_S:
		return
	if _slow > _frames * SLOW_SHARE and GameSettings.lower_auto_quality():
		_wait_s = WARMUP_S  # the rebuild the new level causes must not count against it
	_window_s = 0.0
	_frames = 0
	_slow = 0
