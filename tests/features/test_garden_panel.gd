extends "res://tests/features/test_building_panel.gd"
## The panel of a garden plot and the tag over it (#1124), driven with real keys, pad buttons and clicks. One test for
## each acceptance criterion; the co-op presses are in test_requests.

const CARD_CROPS: Array[String] = ["moss_berry", "sun_bean", "glow_root"]

var _plot: GardenPlot


func run() -> bool:
	print("Garden plot panel")
	_main = await _fresh_run()
	_world = _main.world
	_player = _main.get_node("Logic/Objects/Player1")
	_panel = _player.building_panel
	_main.coop.pads.assign([PAD])
	_main.coop.devices.erase(1)
	_main.coop.adopt(_player)
	_player.message.connect(func(text: String) -> void: _said.append(text))
	for item: String in Items.ITEMS:
		_world.note_item(item)
	for s in _world.colony.settlers:
		s.set_job("prospector")  # a farmer would sow the bed
	GameClock.set_speed_index(1)  # the building keys wait while the game is paused
	_plot = _world.place_building("garden_plot", _calm_cell()) as GardenPlot
	await _test_use()
	await _test_tag()
	await _test_empty()
	await _test_no_seeds()
	await _test_focused_crop()
	await _test_growing_and_ripe()
	await _test_pictures()
	await _test_inputs()
	_main.queue_free()
	await get_tree().process_frame
	return true


## The first placeable anchor without the fertile bonus.
func _calm_cell() -> Vector2i:
	for y in WorldGen.BASE_GRID:
		for x in WorldGen.BASE_GRID:
			var c := Vector2i(x, y)
			if Buildings.zone_mult("garden_plot", _world.gen, Buildings.footprint("garden_plot", c, 0)) == 1.0 \
					and _world.placement_error("garden_plot", c) == "" and _world.colony.is_open(c + Vector2i.LEFT):
				return c
	return Vector2i(-1, -1)


## Puts the clock on the first hour from day two with no bloom and no rain, with or without a dust storm.
func _weather(storm: float) -> void:
	for h in range(24, 2000):
		var at := h + 0.5
		var s := Weather.world_seed
		if Weather.intensity(s, "jungle_bloom", at) == 0.0 and Weather.intensity(s, "rain", at) == 0.0 \
				and is_equal_approx(Weather.intensity(s, "dust_storm", at), storm):
			GameClock.elapsed = (at / Weather.HOURS_PER_DAY - GameClock.START_TIME) * GameClock.DAY_LENGTH
			GameClock.sync_day()
			return


## A storm warning or a finished goal pauses the game by itself, and the buttons wait while it is paused.
func _run_clock() -> void:
	GameClock.set_speed_index(1)


## An empty bed that last had moss berry, the player left of it facing it, `seeds` in the bag and nothing open.
func _bed(seeds := {}) -> void:
	_player.screen = null
	_player.inventory.clear()
	_player.close_build()
	for p in get_tree().get_nodes_in_group("pickups"):
		p.free()
	_weather(0.0)
	_plot.crop = ""
	_plot.growth = 0.0
	_plot.choice = "moss_berry"
	for item: String in seeds:
		_player.inventory.add(item, seeds[item])
	_player._taken_ago = INF
	_player.global_position = _world.center_of(_plot.cell + Vector2i.LEFT)
	_player.facing = Vector2.RIGHT
	_player.target_cell = _plot.cell
	_said.clear()
	await _frames(3)
	_run_clock()


func _sow(crop: String, share: float) -> void:
	_plot.crop = crop
	_plot.growth = _plot.days_needed() * share


func _show_plot() -> GardenPage:
	_run_clock()
	GardenScreen.open(_player, _plot)
	await _frames(2)
	_run_clock()
	return _panel.page as GardenPage


func _is_open() -> bool:
	return _player.panel_building == _plot and _panel.page is GardenPage


func _test_use() -> void:
	await _bed()
	_sow("moss_berry", 1.0)
	await _tap("use")
	var harvested := _plot.crop == "" and _player.inventory.count("moss_berry") == 3 and _player.screen == null
	await _tap("use")
	var after_take := _is_open()
	await _bed()
	await _tap("use")
	var empty := _is_open()
	await _bed()
	_sow("sun_bean", 0.5)
	await _tap("use")
	var growing := _is_open() and _plot.crop == "sun_bean"
	check(harvested and after_take and empty and growing,
		"use: a ripe plot is harvested and the next use opens the panel; an empty or growing plot opens it at once (%s)"
		% [[harvested, after_take, empty, growing]])


func _test_tag() -> void:
	var seen := []
	for share: float in [-1.0, 0.5, 1.0]:  # empty, growing, ripe
		await _bed()
		if share >= 0.0:
			_sow("moss_berry", share)
		await _frames(3)
		var tag: MachineTag = _main.hud.machine_tags.tag(0)
		var action := "Harvest moss berry" if share >= 1.0 else "Open"
		var by_key := tag != null and _texts(tag) == [_key_name("use"), action]
		var was_pad := ControlHints.pad_in_use
		ControlHints.pad_in_use = true
		await _frames(1)
		var by_pad := tag != null and _texts(tag) == [ControlHints.fill("{use}"), action] and _texts(tag)[0] != _key_name("use")
		ControlHints.pad_in_use = was_pad
		var none_under: bool = _main.hud.prompt_chip(_world, _plot.cell) == "" and _main.hud.status_toast(0) == "" \
			and _main.hud.should_suppress_status_tag(_plot)
		await _show_plot()
		var hidden := tag != null and _texts(tag).is_empty()
		seen.append([by_key, by_pad, none_under, hidden])
	check(seen == [[true, true, true, true], [true, true, true, true], [true, true, true, true]],
		"tag: one action only, \"Harvest moss berry\" on a ripe plot and \"Open\" else, nothing under it, and none while the panel is open (%s)"
		% [seen])


func _test_empty() -> void:
	await _bed({"moss_berry_seed": 2, "sun_bean_seed": 1, "glow_root_seed": 3})
	var page := await _show_plot()
	var cards := page.crop_cards
	var shown := cards.map(func(c: CropCard) -> Array: return [c.crop, c.picture == _main.hud.icons.icon_for(c.crop), c.seeds_text(), c.is_visible_in_tree()])
	check(not page.harvest_button.is_visible_in_tree(), "empty: no Harvest button on an empty plot")
	var listed := shown == [["moss_berry", true, "2 seeds", true], ["sun_bean", true, "1 seed", true], ["glow_root", true, "3 seeds", true]]
	var last := _panel.focused == cards[0]
	await _press_with_mouse(cards[1])
	var planted := _plot.crop == "sun_bean" and _player.inventory.count("sun_bean_seed") == 0 and _plot.choice == "sun_bean" \
		and _player.screen == null
	await _bed({"glow_root_seed": 1})
	_plot.choice = "sun_bean"
	var first_seed := (await _show_plot()).crop_cards[2] == _panel.focused
	await _bed({"sun_bean_seed": 1, "glow_root_seed": 1})
	_plot.choice = "glow_root"
	var planted_last := (await _show_plot()).crop_cards[2] == _panel.focused
	check(listed and last and planted and first_seed and planted_last,
		"empty: three crops with picture and seeds carried; pressing one plants it, takes one seed and closes; focus on the crop planted last, else the first with a seed (%s)"
		% [[shown, last, planted, first_seed, planted_last]])


func _test_no_seeds() -> void:
	await _bed({"moss_berry_seed": 1})
	var page := await _show_plot()
	var card := page.crop_cards[1]
	await _press_with_mouse(card)
	var glow := page.crop_cards[2]
	await _press_with_mouse(glow)
	check(card.is_visible_in_tree() and card.seeds_text() == "No seeds" and _plot.crop == "" and _is_open()
		and _said == ["Pick wild sun herb to get a seed", "Pick wild glow petal to get a seed"],
		"no seeds: the crop stays visible, and pressing it says which wild plant gives the seed (%s)" % [_said])


func _test_focused_crop() -> void:
	await _bed({"moss_berry_seed": 1, "sun_bean_seed": 1})
	var page := await _show_plot()
	var first := page.info.text
	await _tap("right")
	var second := page.info.text
	await _tap("right")
	var third := page.info.text
	_weather(1.0)
	await _frames(2)
	check(first == "Ripe in 2 days. Gives 3 moss berry, 1 biomass, 1 seed."
		and second == "Ripe in 3 days. Gives 3 sun bean, 2 biomass, 1 seed."
		and third == "Ripe in 4 days. Gives 3 glow root, 3 biomass, 1 seed."
		and page.info.text.begins_with("Paused by the storm. Gives 3 glow root") and page.info.is_visible_in_tree(),
		"focused crop: a line says in how many days it is ripe and what it gives, and that a storm pauses it (%s)"
		% [[first, second, third, page.info.text]])


func _test_growing_and_ripe() -> void:
	await _bed()
	_sow("sun_bean", 0.5)
	var page := await _show_plot()
	var growing := [page.crop_name.text, page.days.text, page.gives.text, snappedf(page.growth, 0.1),
		page.harvest_button.is_visible_in_tree(), _panel.focused == _panel.close_button]
	_weather(1.0)
	await _frames(2)
	var storm := page.days.text
	_weather(0.0)
	_sow("sun_bean", 1.0)
	await _frames(2)
	var ripe := [page.days.text, snappedf(page.growth, 0.1), page.harvest_button.is_visible_in_tree()]
	_player.screen = null
	page = await _show_plot()
	var focus := _panel.focused == page.harvest_button and page.harvest_button.kind == PanelButton.Kind.MAIN
	_run_clock()
	var harvest := page.harvest_button.get_global_rect()
	var close := _panel.close_button.get_global_rect()
	check(is_equal_approx(harvest.position.y, close.position.y) and harvest.position.x >= close.end.x
		and harvest.position.x - close.end.x <= UiSpace.MID and harvest.get_center().x > _panel.get_global_rect().get_center().x,
		"ripe: the Harvest button is in the bottom right corner, right of Close (%s, %s)" % [harvest, close])
	await _press_with_mouse(page.harvest_button)
	await _frames(2)
	var harvested := _plot.crop == "" and _player.inventory.count("sun_bean") == 3 and _is_open() \
		and _panel.focused == page.crop_cards[1]  # the seed it gave back
	check(growing == ["Sun bean", "Ripe in 1.5 days", "Gives 3 sun bean, 2 biomass, 1 seed", 0.5, false, true]
		and storm == "Paused by the storm" and ripe == ["Ripe", 1.0, true] and focus and harvested,
		"growing and ripe: the crop, a growth bar, the days left and the harvest; a ripe plot has a Harvest button (%s)"
		% [[growing, storm, ripe, focus, harvested]])


func _test_pictures() -> void:
	var atlas := StatusLamps.icon_atlas_image()
	var sheet: Image = (load(StatusLamps.CROP_ICON_SHEET_PATH) as Texture2D).get_image()
	sheet.decompress()
	sheet.convert(Image.FORMAT_RGBA8)
	var tile_px := StatusLamps.ATLAS_TILE_PX
	var tiles := []
	var own := []
	for item: String in ["moss_berry", "sun_bean", "glow_root", "moss_berry_seed", "sun_bean_seed", "glow_root_seed"]:
		var tile := StatusLamps.icon_tile(item)
		var drawn := atlas.get_region(Rect2i(Vector2i(tile % StatusLamps.ICON_COLUMNS, tile / StatusLamps.ICON_COLUMNS) * tile_px,
			Vector2i(tile_px, tile_px))).get_data().slice(0, tile_px * tile_px * 4)  # without mipmaps
		var rendered := sheet.get_region(Rect2i(StatusLamps.CROP_SHEET.find(item) * tile_px, 0, tile_px, tile_px)).get_data()
		own.append(drawn == rendered and drawn not in tiles and _main.hud.icons.icon_for(item) == StatusLamps.item_icon(item))
		tiles.append(drawn)
	check(own == [true, true, true, true, true, true],
		"pictures: the three crops and their seeds each have their own rendered icon wherever items are shown (%s)" % [own])


func _test_inputs() -> void:
	for how: String in ["mouse", "keyboard", "gamepad"]:
		var failed: Array[String] = []
		for id: String in ["moss_berry", "sun_bean", "glow_root", "harvest", "remove", "close"]:
			await _bed({"moss_berry_seed": 1, "sun_bean_seed": 1, "glow_root_seed": 1})
			if id == "harvest":
				_sow("glow_root", 1.0)
			var page := await _show_plot()
			var button: PanelButton = page.harvest_button if id == "harvest" else _panel._foot_left.get_child(0) if id == "remove" \
				else _panel.close_button if id == "close" else page.crop_cards[CARD_CROPS.find(id)]
			var is_reached := true
			if how == "mouse":
				await _press_with_mouse(button)
			else:
				is_reached = await _press_with_keys(button, how == "gamepad")
			await _frames(1)
			var done: bool = _player.inventory.count("glow_root") == 3 if id == "harvest" else _player.removal_cell == _plot.cell if id == "remove" \
				else _player.screen == null if id == "close" else _plot.crop == id
			if not is_reached or not done:
				failed.append("%s (%s, %s)" % [id, is_reached, _said])
			if _player.removal_cell != Player.NO_CELL:
				await _tap("cancel", how == "gamepad")
		check(failed.is_empty(), "input: the three crops, Harvest, Remove and Close each work with the %s (%s)" % [how, failed])
	_player.screen = null
