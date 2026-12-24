class_name FrameBudget
## Time per frame for visual rebuilds that may trail the world by a few frames (meadow chunks, the yard's trails). The
## systems share it, so together they add at most BUDGET_USEC to a frame (#616: placing a machine hitched the game).
## A run that is built behind the loading screen has no game to keep smooth and takes LOADING_SLICE_USEC a frame.

const BUDGET_USEC := 3000  # 3 ms of a 16.7 ms frame: with a placement (about 3 ms) the frame stays under 16 ms
const LOADING_SLICE_USEC := 12000  # 12 ms of building, then a frame: the loading planet keeps 60 frames a second
const NONE := -1  # a deadline that never passes: do all the work now

static var _frame := -1  # Engine.get_process_frames() when _deadline was set
static var _deadline := 0


## The Time.get_ticks_usec() at which this frame's share is used up. The first caller in a frame starts the clock.
static func deadline() -> int:
	var frame := Engine.get_process_frames()
	if frame != _frame:
		_frame = frame
		_deadline = Time.get_ticks_usec() + BUDGET_USEC
	return _deadline


## The Time.get_ticks_usec() at which build work that starts now has had its share of a loading-screen frame.
static func loading_slice_end() -> int:
	return Time.get_ticks_usec() + LOADING_SLICE_USEC


## True once `deadline_usec` has passed; never for NONE.
static func passed(deadline_usec: int) -> bool:
	return deadline_usec != NONE and Time.get_ticks_usec() >= deadline_usec


## Runs `work`, which must not touch the scene tree: at once, or with the `frames` of a loading screen on a worker
## thread while they go by. That keeps the screen moving through work that takes tenths of a second.
static func off_main(work: Callable, frames: SceneTree) -> void:
	if frames == null:
		work.call()
		return
	var task := WorkerThreadPool.add_task(work, true)
	while not WorkerThreadPool.is_task_completed(task):
		await frames.process_frame
	WorkerThreadPool.wait_for_task_completion(task)
