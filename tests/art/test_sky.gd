extends "res://tests/test_base.gd"
## Night sky material and event controls.


func run() -> bool:
	var saved_elapsed := GameClock.elapsed
	var light := WorldLight.new()
	add_child(light)
	check(light.sky_mat.shader != null and light.env.sky.sky_material == light.sky_mat, "night sky shader and material load")
	GameClock.elapsed = GameClock.DAY_LENGTH * 2.0
	light.comet_intensity = 0.6
	light.eclipse_factor = 0.4
	light._process(0.0)
	check(is_equal_approx(float(light.sky_mat.get_shader_parameter("moon_phase_a")), 3.0 / 8.0), "first moon phase follows the game day")
	check(is_equal_approx(float(light.sky_mat.get_shader_parameter("moon_phase_b")), 3.0 / 13.0), "second moon phase follows the game day")
	check(is_equal_approx(float(light.sky_mat.get_shader_parameter("comet_intensity")), 0.6), "comet intensity reaches the shader")
	check(is_equal_approx(float(light.sky_mat.get_shader_parameter("eclipse_factor")), 0.4), "eclipse factor reaches the shader")
	GameClock.elapsed = saved_elapsed
	light.free()
	return true
