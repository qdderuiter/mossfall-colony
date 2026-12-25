extends Node
func _ready() -> void:
	for r in 5:
		var began := Time.get_ticks_usec()
		for i in 1000000:
			BootClock.step("views")
		print("MICRO %d ns per call, switch off, reads=%d" % [(Time.get_ticks_usec() - began) / 1000, BootClock.clock_reads])
	get_tree().quit()
