class_name BootClock
## Times the steps of a boot of the main scene and prints one line for each (#1055). Only the test runner turns it on,
## with `boot_steps=1`; while it is off a boot does not read the clock.
## A step runs from the previous mark to its own, so the steps leave no gap and their times add up to the boot.

const LINE := "Boot step: "

static var on := false
static var clock_reads := 0
static var _timing := false  # from `start` to `finish`; a world built outside a boot has no steps
static var _last := 0
static var _lines: PackedStringArray = []


static func start() -> void:
	_timing = on
	if _timing:
		_lines.clear()
		_last = _now()


## Ends the step called `what`.
static func step(what: String) -> void:
	if not _timing:
		return
	var now := _now()
	_lines.append("%s%.4f s  %s" % [LINE, (now - _last) / 1e6, what])
	_last = now


## Prints the steps: only now, so that printing is in none of their times.
static func finish() -> void:
	if _timing:
		print("\n".join(_lines))
	_timing = false


static func _now() -> int:
	clock_reads += 1
	return Time.get_ticks_usec()
