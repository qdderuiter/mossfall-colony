extends "res://tests/test_base.gd"
## Colour grades and day transitions.


func run() -> bool:
	_test_colour_grades()
	_test_day_grade_transitions()
	return true


func _test_colour_grades() -> void:
	var names := ["dawn", "noon", "dusk", "night", "rain", "fog", "storm"]
	var grades: Array[Environment] = []
	var valid := true
	for grade_name: String in names:
		var grade := load("res://resources/grades/%s.tres" % grade_name) as Environment
		if grade == null:
			valid = false
		else:
			grades.append(grade)
	for first: Environment in grades:
		for second: Environment in grades:
			for weight: float in [0.0, 0.5, 1.0]:
				var blended := Environment.new()
				WorldLight._apply_grade(blended, first, second, weight)
				var exposure := blended.tonemap_exposure
				var tint := blended.ambient_light_color
				valid = valid and is_finite(exposure) and exposure >= 0.0 and exposure <= 16.0
				valid = valid and is_finite(tint.r) and is_finite(tint.g) and is_finite(tint.b)
	check(valid and grades.size() == names.size(), "colour grades load and blend with finite tint and bounded exposure")


func _test_day_grade_transitions() -> void:
	const HOURS_PER_DAY := 24.0
	const SAMPLES_PER_HOUR := 8
	var saved_elapsed := GameClock.elapsed
	var light := WorldLight.new()
	add_child(light)
	var smooth := true
	var ambient_smooth := true
	var transitions := [
		[5, WorldLight.NIGHT, WorldLight.DAWN],
		[6, WorldLight.DAWN, WorldLight.NOON],
		[19, WorldLight.NOON, WorldLight.DUSK],
		[20, WorldLight.DUSK, WorldLight.NIGHT],
	]
	for transition: Array in transitions:
		var start_hour: int = transition[0]
		var first: Environment = transition[1]
		var last: Environment = transition[2]
		for step in range(SAMPLES_PER_HOUR + 1):
			var fraction := float(step) / SAMPLES_PER_HOUR
			# Use the second day so early morning is after the initial spawn.
			var day_fraction := (start_hour + fraction) / HOURS_PER_DAY
			GameClock.elapsed = (1.0 + day_fraction - GameClock.START_TIME) * GameClock.DAY_LENGTH
			light.set_daylight(GameClock.daylight())
			var weight := smoothstep(0.0, 1.0, fraction)
			var expected := lerpf(first.tonemap_exposure, last.tonemap_exposure, weight)
			# Ambient fill follows daylight independently of the preset tint.
			var fill := WorldLight.NIGHT_AMBIENT.lerp(WorldLight.DAY_AMBIENT, GameClock.daylight())
			var tint := first.ambient_light_color.lerp(last.ambient_light_color, weight)
			ambient_smooth = ambient_smooth and light.env.ambient_light_color.is_equal_approx(fill * tint)
			smooth = smooth and is_equal_approx(light.env.tonemap_exposure, expected)
	GameClock.elapsed = saved_elapsed
	light.free()
	check(ambient_smooth, "ambient colour eases through all four one-hour grade transitions")
	check(smooth, "all four grade transitions ease between the scheduled presets over one game hour")
