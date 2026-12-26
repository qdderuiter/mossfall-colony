extends Node
## Renders the mineral item icons from the deposit models into assets/resources/deposit_icons.png (#830), and the
## crop and seed icons from the crop models into assets/resources/crop_icons.png (#1124).
## Run again after one of those models changes (needs a display, so not --headless):
##   godot --path . res://tests/deposit_icons.tscn
## One StatusLamps.ATLAS_TILE_PX tile per item, in Items.DEPOSIT_SHEET or StatusLamps.CROP_SHEET order, with the
## glyphs' dark rim.
## The atlas copies the tiles as they are.


func _ready() -> void:
	var types := Items.DEPOSIT_SHEET.filter(func(type: String) -> bool: return type != "plant")  # biomass has a glyph
	await _render(types.map(func(type: String) -> String: return Items.model_path(type)), StatusLamps.DEPOSIT_ICON_SHEET_PATH)
	await _render(StatusLamps.CROP_SHEET.map(func(item: String) -> String:
		var stage := GardenPlot.STAGE_SEED if item.ends_with("_seed") else GardenPlot.STAGE_RIPE
		return GardenPlot.CROP_MODEL % (item.trim_suffix("_seed") + "_" + stage)), StatusLamps.CROP_ICON_SHEET_PATH)
	get_tree().quit()


func _render(models: Array, path: String) -> void:
	var icons := ModelIcons.new()
	add_child(icons)
	var tile_px := StatusLamps.ATLAS_TILE_PX
	var sheet := Image.create(tile_px * models.size(), tile_px, false, Image.FORMAT_RGBA8)
	for column in models.size():
		var studio := icons.open_studio(ModelLoader.instance(models[column]), 1.0)
		for i in ModelIcons.WARMUP_FRAMES:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var art := studio.get_texture().get_image()
		studio.queue_free()
		art.convert(Image.FORMAT_RGBA8)
		art = art.get_region(art.get_used_rect())
		var fit := float(tile_px - 2 * StatusLamps.ART_PAD_PX) / maxi(art.get_width(), art.get_height())
		art.resize(roundi(art.get_width() * fit), roundi(art.get_height() * fit), Image.INTERPOLATE_LANCZOS)
		var tile := Image.create(tile_px, tile_px, false, Image.FORMAT_RGBA8)
		tile.blit_rect(art, Rect2i(Vector2i.ZERO, art.get_size()), (tile.get_size() - art.get_size()) / 2)
		# ICON_OUTLINE is in tile units, where a tile is 2.0 wide, so this matches the glyph rim.
		ModelIcons.add_rim(tile, StatusLamps.ICON_OUTLINE * tile_px * 0.5)
		sheet.blit_rect(tile, Rect2i(Vector2i.ZERO, tile.get_size()), Vector2i(column * tile_px, 0))
	sheet.save_png(ProjectSettings.globalize_path(path))
	icons.queue_free()
