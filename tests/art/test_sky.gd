extends "res://tests/test_base.gd"
## Night sky material, event controls and the orbital backdrop.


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
	_test_space_backdrop()
	return true


func _test_space_backdrop() -> void:
	var backdrop := preload("res://scenes/cinematic/space_backdrop.tscn").instantiate()
	add_child(backdrop)
	var planet := backdrop.get_node("Planet") as MeshInstance3D
	var clouds := planet.get_node("Clouds") as MeshInstance3D
	var sun := backdrop.get_node("Sun") as DirectionalLight3D
	var flare := sun.get_node("Flare") as MeshInstance3D
	var space := backdrop.get_node("Space") as WorldEnvironment
	check((planet.mesh as SphereMesh).radius < (clouds.mesh as SphereMesh).radius
		and planet.get_instance_shader_parameter("sunlight") == sun.global_basis.z.normalized()
		and clouds.get_instance_shader_parameter("sunlight") == planet.get_instance_shader_parameter("sunlight"),
		"the cloud shell surrounds the planet and shares its sun direction")
	check(_has_shader(planet.get_active_material(0)) and _has_shader(clouds.get_active_material(0))
		and _has_shader(space.environment.sky.sky_material) and _has_shader(flare.get_active_material(0)),
		"the orbital surface, atmosphere, starfield and flare load their materials")
	backdrop.free()


func _has_shader(material: Material) -> bool:
	return material is ShaderMaterial and (material as ShaderMaterial).shader != null
