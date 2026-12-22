extends "res://tests/test_base.gd"
## Building paint tool (#244): paint_ material filter, Shift paint-all, save/legacy load, undo, and dock picker.


func run() -> bool:
	_test_material_list_filter()
	_test_mesh_paint_override_and_clear()
	_test_imported_accents()
	_test_palette_and_normalization()
	await _test_shift_paint_save_and_undo()
	return true


func _test_material_list_filter() -> void:
	var base_paint := Color(0.5, 0.5, 0.5)
	var base_body := Color(0.9, 0.88, 0.82)
	var base_emit := Color(0.2, 0.8, 1.0)
	var m_paint := StandardMaterial3D.new()
	m_paint.resource_name = "paint_accent"
	m_paint.albedo_color = base_paint
	var m_body := StandardMaterial3D.new()
	m_body.resource_name = "body_ivory"
	m_body.albedo_color = base_body
	var m_emit := StandardMaterial3D.new()
	m_emit.resource_name = "emit_lamp"
	m_emit.albedo_color = base_emit
	var target := Color(0.91, 0.36, 0.29)
	var changed := ModelLoader.recolor_material_list([m_paint, m_body, m_emit, null], target)
	check(changed == 1 and m_paint.albedo_color.is_equal_approx(target)
		and m_body.albedo_color.is_equal_approx(base_body)
		and m_emit.albedo_color.is_equal_approx(base_emit),
		"recolouring changes only paint_ materials in a material list")


func _test_mesh_paint_override_and_clear() -> void:
	var mesh := ArrayMesh.new()
	var st_paint := SurfaceTool.new()
	st_paint.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_paint.add_vertex(Vector3.ZERO)
	st_paint.add_vertex(Vector3.RIGHT)
	st_paint.add_vertex(Vector3.UP)
	var m_paint := StandardMaterial3D.new()
	m_paint.resource_name = "paint_trim"
	m_paint.albedo_color = Color(0.5, 0.5, 0.5)
	st_paint.set_material(m_paint)
	st_paint.commit(mesh)

	var st_hull := SurfaceTool.new()
	st_hull.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_hull.add_vertex(Vector3.ZERO)
	st_hull.add_vertex(Vector3.FORWARD)
	st_hull.add_vertex(Vector3.UP)
	var m_hull := StandardMaterial3D.new()
	m_hull.resource_name = "hull_ivory"
	m_hull.albedo_color = Color(0.9, 0.9, 0.85)
	st_hull.set_material(m_hull)
	st_hull.commit(mesh)

	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	root.add_child(mi)
	var painted := ModelLoader.paint_materials(root, Color(0.22, 0.75, 0.92))
	check(painted == 1 and mi.get_surface_override_material(0) != null
		and mi.get_surface_override_material(1) == null,
		"paint_materials overrides only paint_ mesh surfaces")
	var cleared := ModelLoader.clear_paint_materials(root)
	check(cleared == 1 and mi.get_surface_override_material(0) == null,
		"clear_paint_materials restores default paint_ mesh surfaces")
	root.free()


func _test_imported_accents() -> void:
	# Include the alternate meshes even while some tiers still share a model.
	var paths: Array[String] = []
	for id: String in Buildings.DEFS:
		var path: String = Buildings.def(id).get("model", "")
		if not path.is_empty() and not paths.has(path):
			paths.append(path)
	for id: String in ["beacon", "wind_turbine", "habitat_cottage", "habitat_lodge", "grow_dome_lod", "refinery_lod", "silo_lod"]:
		paths.append("res://assets/models/buildings/%s.glb" % id)
	for path: String in paths:
		var model := ModelLoader.instance(path)
		var painted := ModelLoader.paint_materials(model, Color.CYAN)
		check(painted > 0 and ModelLoader.clear_paint_materials(model) == painted,
			path.get_file() + " has paintable surfaces that can be reset")
		model.free()


func _accent_colors(model: Node3D) -> Array[Color]:
	var colors: Array[Color] = []
	for mesh in ModelLoader.mesh_instances(model):
		for surface in mesh.mesh.get_surface_count():
			if ModelLoader.is_paint_material(mesh.mesh.surface_get_material(surface)):
				var active := mesh.get_active_material(surface) as StandardMaterial3D
				colors.append(active.albedo_color)
	return colors


func _test_palette_and_normalization() -> void:
	check(ModelLoader.PAINT_PALETTE.size() == 12, "paint palette provides exactly 12 swatches")
	var seen_hex := {}
	var valid := true
	for s: Dictionary in ModelLoader.PAINT_PALETTE:
		var h := ModelLoader.normalize_paint_hex(s.get("hex", ""))
		if h == "" or seen_hex.has(h):
			valid = false
		seen_hex[h] = true
	check(valid, "all 12 paint swatch hex codes are unique and valid")
	check(ModelLoader.normalize_paint_hex("#E85D4A") == "e85d4a"
		and ModelLoader.normalize_paint_hex("bad") == ""
		and ModelLoader.normalize_paint_hex("") == "",
		"normalize_paint_hex accepts valid hex and defaults invalid input to empty")


func _test_shift_paint_save_and_undo() -> void:
	var main := await _fresh_run()
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var menu: BuildMenu = p.menu
	p.inventory = Inventory.new(8)
	p.inventory.add("regolith", 20)

	var c1 := _spot_near(world, "crate", world.gen.spawn_cell + Vector2i(-6, -4))
	var b1 := world.place_building("crate", c1)
	var c2 := _spot_near(world, "crate", c1 + Vector2i(2, 0))
	var b2 := world.place_building("crate", c2)
	var c3 := _spot_near(world, "smelter", c1 + Vector2i(0, 3))
	var b3 := world.place_building("smelter", c3)
	var model: Node3D = main.views._buildings[b1]
	var original := _accent_colors(model)
	var regolith_before := p.inventory.count("regolith")

	# Dock exposes 12 swatches + Reset button and enters PAINTING mode on click.
	var rects := menu.paint_swatch_rects()
	check(rects.size() == 13, "build dock exposes 12 paint swatches plus Reset")
	var swatch_hex := String(ModelLoader.PAINT_PALETTE[0]["hex"])
	var swatch_hex_2 := String(ModelLoader.PAINT_PALETTE[5]["hex"])
	p.start_painting(swatch_hex)
	check(p.build_state == Player.BuildState.PAINTING and p.paint_color == swatch_hex,
		"start_painting activates PAINTING mode with the chosen swatch")

	# Single paint changes only the targeted building at no cost.
	var n1 := p.paint_at(b1.cell, false)
	check(n1 == 1 and b1.paint_color == swatch_hex and b2.paint_color == "" and b3.paint_color == ""
		and p.inventory.count("regolith") == regolith_before,
		"single paint recolours only the clicked building at no cost")
	var painted := _accent_colors(model)
	check(painted != original and _accent_colors(main.views._buildings[b2]) == original,
		"painting one imported crate leaves the other crate's shared materials alone")

	# Undo restores the old colour.
	check(p.can_undo() and p.undo_last() and b1.paint_color == "",
		"undo restores the previous building colour after single paint")

	# Paint b1 first colour, then Shift-paint b2 to a second colour (paints all crates, leaves smelter untouched).
	p.paint_at(b1.cell, false)
	p.start_painting(swatch_hex_2)
	var n_all := p.paint_at(b2.cell, true)
	check(n_all == 2 and b1.paint_color == swatch_hex_2 and b2.paint_color == swatch_hex_2 and b3.paint_color == "",
		"Shift paint recolours all buildings of that type and leaves other types unchanged")

	# Undo restores each building's own prior colour.
	check(p.undo_last() and b1.paint_color == swatch_hex and b2.paint_color == "" and b3.paint_color == "",
		"undo after Shift paint restores each building's prior colour")

	# Persist per building; legacy saves without "paint" load default ("").
	var saved_b1: Dictionary = JSON.parse_string(JSON.stringify(b1.to_save()))
	var saved_b2: Dictionary = JSON.parse_string(JSON.stringify(b2.to_save()))
	check(str(saved_b1.get("paint", "")) == swatch_hex and not saved_b2.has("paint"),
		"painted building saves its hex colour and default building omits paint")
	b1.set_paint("")
	b1.from_save(saved_b1)
	check(b1.paint_color == swatch_hex and _accent_colors(model) == painted,
		"loading a painted save restores its colour on the placed model")
	saved_b1.erase("paint")
	b1.from_save(saved_b1)
	check(b1.paint_color == "" and _accent_colors(model) == original,
		"old saves without a paint field load default colour")

	# Resetting paint through start_painting("") clears custom colour and supports undo.
	p.start_painting(swatch_hex)
	p.paint_at(b1.cell, false)
	p.start_painting("")
	var n_reset := p.paint_at(b1.cell, false)
	check(n_reset == 1 and b1.paint_color == "" and p.undo_last() and b1.paint_color == swatch_hex,
		"Reset swatch clears paint and can be undone")

	var cottage := world.place_building("cottage", _spot_near(world, "cottage", world.gen.spawn_cell))
	var home: Node3D = main.views._buildings[cottage]
	var tier_colors := _accent_colors(home)
	cottage.set_paint(swatch_hex)
	var painted_home := _accent_colors(home)
	cottage.set_paint("")
	check(painted_home != tier_colors and _accent_colors(home) == tier_colors,
		"reset restores the cottage's tier tint on its accent surfaces")

	var cable := world.place_building(Buildings.CABLE, _spot_near(world, Buildings.CABLE, c1 + Vector2i(0, 6)))
	var said: Array[String] = []
	p.message.connect(func(text: String) -> void: said.append(text))
	p.start_painting(swatch_hex)
	check(p.paint_at(cable.cell) == 0 and p.paint_at(cable.cell, true) == 0 and cable.paint_color == ""
		and said.has("Power cable can't be painted"),
		"a power cable is not offered for painting: click and Shift+click say so and leave it unpainted")

	main.queue_free()
	await get_tree().process_frame
