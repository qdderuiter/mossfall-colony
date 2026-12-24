extends "res://tests/test_base.gd"
## Graphics presets, individual overrides, persistence, live WorldLight/UI application (#229).


func run() -> bool:
	await _test_graphics_presets()
	check(int(GameSettings.GRAPHICS_PRESETS["Ultra"]["screen_space_aa"]) == Viewport.SCREEN_SPACE_AA_SMAA,
		"Ultra smooths edges with SMAA, like High")
	check(Vector2i(5120, 2160) in GameSettings.RESOLUTIONS, "5120 x 2160 can be picked")
	_test_saved_ultra()
	_test_auto()
	return true


## A settings file from when Ultra used FXAA loads with today's Ultra.
func _test_saved_ultra() -> void:
	var snap := _snapshot()
	GameSettings.apply_graphics_preset("Ultra", false, false)
	GameSettings.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	GameSettings.save()
	GameSettings.load_and_apply()
	check(_matches_preset("Ultra") and GameSettings.screen_space_aa == Viewport.SCREEN_SPACE_AA_SMAA,
		"a saved Ultra picks up its new smoothing")
	_restore(snap)


func _specs(type: int, gpu: String, cores := 16, ram_gib := 32) -> Dictionary:
	return {"type": type, "gpu": gpu, "cores": cores, "ram": ram_gib * HardwareTier.GIB}


## Auto (#796): picked from the specs, steps down on slow frames, and replaces the old default in a saved file.
func _test_auto() -> void:
	var snap := _snapshot()
	var discrete := RenderingDevice.DEVICE_TYPE_DISCRETE_GPU
	var picks := [
		HardwareTier.recommend(_specs(discrete, "AMD Radeon RX 6650 XT")),
		HardwareTier.recommend(_specs(discrete, "NVIDIA GeForce RTX 4090")),
		HardwareTier.recommend(_specs(discrete, "NVIDIA GeForce RTX 4060 Laptop GPU")),
		HardwareTier.recommend(_specs(discrete, "NVIDIA GeForce GTX 1660")),
		HardwareTier.recommend(_specs(discrete, "NVIDIA GeForce RTX 4090", 6)),
		HardwareTier.recommend(_specs(RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU, "Intel(R) UHD Graphics 620")),
		HardwareTier.recommend(_specs(discrete, "NVIDIA GeForce RTX 4090", 16, 4)),
	]
	check(picks == ["High", "High", "Medium", "Medium", "Medium", "Low", "Low"], "Auto picks by GPU, cores and RAM (%s)" % [picks])

	GameSettings.auto_cap = ""
	GameSettings.apply_graphics_preset(GameSettings.PRESET_AUTO, false, false)
	var quality := AutoQuality.new()
	for i in 1600:  # 16 ms frames with the GPU well inside its budget: nothing changes
		quality.sample(16.0, 8.0)
	var held := GameSettings.auto_level()
	for i in 400:  # 6.4 s over the GPU budget: one window, not yet a second
		quality.sample(16.0, 15.0)
	GameSettings.auto_cap = ""
	GameSettings.load_and_apply()
	check(held == "High" and GameSettings.auto_level() == "Medium" and GameSettings.graphics_preset == GameSettings.PRESET_AUTO
		and not GameSettings.ssao_enabled, "slow frames step Auto down one level and it is remembered")
	quality.free()

	var old := ConfigFile.new()
	old.set_value("graphics", "preset", "High")
	old.save(GameSettings.path)
	GameSettings.load_and_apply()
	check(GameSettings.graphics_preset == GameSettings.PRESET_AUTO, "a High saved before Auto existed becomes Auto")
	GameSettings.auto_cap = ""
	_restore(snap)


func _snapshot() -> Dictionary:
	return {
		"graphics_preset": GameSettings.graphics_preset,
		"shadow_atlas_size": GameSettings.shadow_atlas_size,
		"shadow_filter_quality": GameSettings.shadow_filter_quality,
		"shadow_mode": GameSettings.shadow_mode,
		"msaa_3d": GameSettings.msaa_3d,
		"screen_space_aa": GameSettings.screen_space_aa,
		"use_taa": GameSettings.use_taa,
		"render_scale": GameSettings.render_scale,
		"scaling_3d_mode": GameSettings.scaling_3d_mode,
		"anisotropic_filtering": GameSettings.anisotropic_filtering,
		"ssao_enabled": GameSettings.ssao_enabled,
		"ssao_quality": GameSettings.ssao_quality,
		"ssil_enabled": GameSettings.ssil_enabled,
		"sdfgi_enabled": GameSettings.sdfgi_enabled,
		"ssr_enabled": GameSettings.ssr_enabled,
		"volumetric_fog_mode": GameSettings.volumetric_fog_mode,
		"scatter_density": GameSettings.scatter_density,
		"particle_density": GameSettings.particle_density,
		"fps_cap": GameSettings.fps_cap,
	}


func _restore(snap: Dictionary) -> void:
	GameSettings.graphics_preset = String(snap["graphics_preset"])
	GameSettings.shadow_atlas_size = int(snap["shadow_atlas_size"])
	GameSettings.shadow_filter_quality = int(snap["shadow_filter_quality"])
	GameSettings.shadow_mode = int(snap["shadow_mode"])
	GameSettings.msaa_3d = int(snap["msaa_3d"])
	GameSettings.screen_space_aa = int(snap["screen_space_aa"])
	GameSettings.use_taa = bool(snap["use_taa"])
	GameSettings.render_scale = float(snap["render_scale"])
	GameSettings.scaling_3d_mode = int(snap["scaling_3d_mode"])
	GameSettings.anisotropic_filtering = int(snap["anisotropic_filtering"])
	GameSettings.ssao_enabled = bool(snap["ssao_enabled"])
	GameSettings.ssao_quality = int(snap["ssao_quality"])
	GameSettings.ssil_enabled = bool(snap["ssil_enabled"])
	GameSettings.sdfgi_enabled = bool(snap["sdfgi_enabled"])
	GameSettings.ssr_enabled = bool(snap["ssr_enabled"])
	GameSettings.volumetric_fog_mode = int(snap["volumetric_fog_mode"])
	GameSettings.scatter_density = float(snap["scatter_density"])
	GameSettings.particle_density = float(snap["particle_density"])
	GameSettings.fps_cap = int(snap["fps_cap"])
	GameSettings.apply()
	GameSettings.save()


func _matches_preset(preset_name: String) -> bool:
	var p: Dictionary = GameSettings.GRAPHICS_PRESETS[preset_name]
	return (
		GameSettings.graphics_preset == preset_name
		and GameSettings.detect_graphics_preset() == preset_name
		and GameSettings.shadow_atlas_size == int(p["shadow_atlas_size"])
		and GameSettings.shadow_filter_quality == int(p["shadow_filter_quality"])
		and GameSettings.shadow_mode == int(p["shadow_mode"])
		and GameSettings.msaa_3d == int(p["msaa_3d"])
		and GameSettings.screen_space_aa == int(p["screen_space_aa"])
		and GameSettings.use_taa == bool(p["use_taa"])
		and is_equal_approx(GameSettings.render_scale, float(p["render_scale"]))
		and GameSettings.scaling_3d_mode == int(p["scaling_3d_mode"])
		and GameSettings.anisotropic_filtering == int(p["anisotropic_filtering"])
		and GameSettings.ssao_enabled == bool(p["ssao_enabled"])
		and GameSettings.ssao_quality == int(p["ssao_quality"])
		and GameSettings.ssil_enabled == bool(p["ssil_enabled"])
		and GameSettings.sdfgi_enabled == bool(p["sdfgi_enabled"])
		and GameSettings.ssr_enabled == bool(p["ssr_enabled"])
		and GameSettings.volumetric_fog_mode == int(p["volumetric_fog_mode"])
		and is_equal_approx(GameSettings.scatter_density, float(p["scatter_density"]))
		and is_equal_approx(GameSettings.particle_density, float(p["particle_density"]))
		and GameSettings.fps_cap == int(p["fps_cap"])
	)


func _test_graphics_presets() -> void:
	print("Graphics presets")
	var snap := _snapshot()

	# 1. Verify each preset applies the exact table values live without restart.
	for preset_name: String in ["Low", "Medium", "High", "Ultra"]:
		GameSettings.apply_graphics_preset(preset_name, true, false)
		check(_matches_preset(preset_name), "preset %s applies exact table values" % preset_name)

	# 2. Verify live WorldLight updates reflect preset changes & headless safely no-ops.
	var wl := WorldLight.new()
	add_child(wl)
	await get_tree().process_frame
	GameSettings.apply_graphics_preset("Low", true, false)
	check(
		wl.sun.directional_shadow_mode == DirectionalLight3D.SHADOW_ORTHOGONAL
		and not wl.env.ssao_enabled
		and not wl.env.ssil_enabled
		and not wl.env.sdfgi_enabled
		and not wl.env.ssr_enabled
		and not wl.env.volumetric_fog_enabled
		and Engine.max_fps == 60,
		"Low preset updates WorldLight and Engine.max_fps live"
	)
	GameSettings.apply_graphics_preset("Ultra", true, false)
	check(
		wl.sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		and wl.env.ssao_enabled
		and wl.env.ssil_enabled
		and not wl.env.sdfgi_enabled
		and wl.env.ssr_enabled
		and wl.env.volumetric_fog_enabled
		and Engine.max_fps == 0,
		"Ultra preset updates WorldLight and Engine.max_fps live"
	)
	# Opt-in SDFGI switches preset to Custom and enables SDFGI on WorldLight.
	GameSettings.set_graphics_option("sdfgi_enabled", true, true, false)
	check(
		GameSettings.graphics_preset == GameSettings.PRESET_CUSTOM
		and GameSettings.detect_graphics_preset() == GameSettings.PRESET_CUSTOM
		and wl.env.sdfgi_enabled,
		"enabling SDFGI switches preset to Custom and applies live to WorldLight"
	)
	wl.queue_free()
	await get_tree().process_frame

	# 3. Verify persistence across save() / load_and_apply() for every individual graphics key.
	GameSettings.apply_graphics_preset("High", false, false)
	GameSettings.set_graphics_option("shadow_atlas_size", 2048, false, false)
	GameSettings.set_graphics_option("shadow_filter_quality", RenderingServer.SHADOW_QUALITY_SOFT_LOW, false, false)
	GameSettings.set_graphics_option("shadow_mode", DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS, false, false)
	GameSettings.set_graphics_option("msaa_3d", Viewport.MSAA_8X, false, false)
	GameSettings.set_graphics_option("screen_space_aa", Viewport.SCREEN_SPACE_AA_SMAA, false, false)
	GameSettings.set_graphics_option("use_taa", true, false, false)
	GameSettings.set_graphics_option("render_scale", 0.75, false, false)
	GameSettings.set_graphics_option("scaling_3d_mode", Viewport.SCALING_3D_MODE_FSR2, false, false)
	GameSettings.set_graphics_option("anisotropic_filtering", Viewport.ANISOTROPY_16X, false, false)
	GameSettings.set_graphics_option("ssao_enabled", true, false, false)
	GameSettings.set_graphics_option("ssao_quality", RenderingServer.ENV_SSAO_QUALITY_HIGH, false, false)
	GameSettings.set_graphics_option("ssil_enabled", true, false, false)
	GameSettings.set_graphics_option("sdfgi_enabled", true, false, false)
	GameSettings.set_graphics_option("ssr_enabled", true, false, false)
	GameSettings.set_graphics_option("volumetric_fog_mode", GameSettings.VOLUMETRIC_FOG_ON, false, false)
	GameSettings.set_graphics_option("scatter_density", 0.5, false, false)
	GameSettings.set_graphics_option("particle_density", 0.6, false, false)
	GameSettings.set_graphics_option("fps_cap", 120, false, false)
	GameSettings.save()
	# Overwrite in memory with Low before reloading from disk.
	GameSettings.apply_graphics_preset("Low", false, false)
	GameSettings.load_and_apply()
	var persisted_ok := (
		GameSettings.graphics_preset == GameSettings.PRESET_CUSTOM
		and GameSettings.shadow_atlas_size == 2048
		and GameSettings.shadow_filter_quality == RenderingServer.SHADOW_QUALITY_SOFT_LOW
		and GameSettings.shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		and GameSettings.msaa_3d == Viewport.MSAA_8X
		and GameSettings.screen_space_aa == Viewport.SCREEN_SPACE_AA_SMAA
		and GameSettings.use_taa
		and is_equal_approx(GameSettings.render_scale, 0.75)
		and GameSettings.scaling_3d_mode == Viewport.SCALING_3D_MODE_FSR2
		and GameSettings.anisotropic_filtering == Viewport.ANISOTROPY_16X
		and GameSettings.ssao_enabled
		and GameSettings.ssao_quality == RenderingServer.ENV_SSAO_QUALITY_HIGH
		and GameSettings.ssil_enabled
		and GameSettings.sdfgi_enabled
		and GameSettings.ssr_enabled
		and GameSettings.volumetric_fog_mode == GameSettings.VOLUMETRIC_FOG_ON
		and is_equal_approx(GameSettings.scatter_density, 0.5)
		and is_equal_approx(GameSettings.particle_density, 0.6)
		and GameSettings.fps_cap == 120
	)
	check(persisted_ok, "all graphics settings persist across save() and load_and_apply()")

	# 4. Verify SettingsPanel Video tab exposes preset dropdown & editing switches to Custom.
	GameSettings.apply_graphics_preset("High", true, false)
	var holder := VBoxContainer.new()
	add_child(holder)
	var panel := SettingsPanel.build_into(holder, func(): pass, func(_i: int): pass, 0)
	await get_tree().process_frame
	var preset_opt := holder.find_child("GraphicsPresetOption", true, false) as OptionButton
	var density := holder.find_child("ScatterDensitySlider", true, false) as HSlider
	check(preset_opt != null and preset_opt.item_count == 6, "Video tab has GraphicsPresetOption with Auto/Low/Medium/High/Ultra/Custom")
	check(preset_opt != null and String(preset_opt.get_item_metadata(preset_opt.selected)) == "High", "preset dropdown starts on High")
	if density != null:
		density.value = 0.5
	check(
		GameSettings.graphics_preset == GameSettings.PRESET_CUSTOM
		and preset_opt != null
		and String(preset_opt.get_item_metadata(preset_opt.selected)) == GameSettings.PRESET_CUSTOM,
		"changing an individual graphics control switches preset dropdown to Custom"
	)
	if preset_opt != null:
		preset_opt.select(1)  # Low
		preset_opt.item_selected.emit(1)
	check(
		GameSettings.graphics_preset == "Low"
		and density != null and is_equal_approx(density.value, 0.4),
		"selecting Low preset updates controls live"
	)
	panel = null
	holder.queue_free()
	await get_tree().process_frame

	# 5. reset_defaults restores High graphics preset.
	GameSettings.apply_graphics_preset("Low", false, false)
	GameSettings.reset_defaults()
	check(GameSettings.graphics_preset == GameSettings.PRESET_AUTO and GameSettings.auto_level() == "High",
		"reset_defaults restores the Auto graphics preset")
	check(
		GameSettings.msaa_3d == Viewport.MSAA_2X
		and GameSettings.screen_space_aa == Viewport.SCREEN_SPACE_AA_SMAA
		and GameSettings.ssil_enabled
		and GameSettings.volumetric_fog_mode == GameSettings.VOLUMETRIC_FOG_OFF,
		"Auto on High preserves the original anti-aliasing, SSIL and fog defaults"
	)

	_restore(snap)
