class_name GardenPage
extends BuildingPage
## The page of a garden plot's panel: the three crops while the bed is empty, else the crop that grows in it.

const PICTURE := 96.0
const BAR_HEIGHT := 10.0
const STORM := "Paused by the storm"

var plot: GardenPlot
var crop_cards: Array[CropCard] = []  # in Crops.CROPS order
var harvest_button := PanelButton.new("Harvest", PanelButton.Kind.MAIN)
var info := MenuTheme.label("", DETAIL, MenuTheme.TEXT, 0, 0.3)  # about the card that has, or last had, the focus
var crop_name := BuildingPage.line(HEADING)
var days := BuildingPage.line(DETAIL, MenuTheme.DIM)
var gives := MenuTheme.label("", DETAIL, MenuTheme.TEXT, 0, 0.3)
var growth := 0.0  # share of the growth days, as the bar shows it
var _picture := MenuTheme.picture(PICTURE)
var _bar := Control.new()
var _empty: Control
var _sown: Control
var _info_crop: String


func _init(p_screen: GardenScreen) -> void:
	super(p_screen)
	plot = p_screen.plot
	var empty := add_section()
	_empty = empty.get_parent()
	var cards := MenuTheme.stack(HBoxContainer.new(), UiSpace.S)
	for id: String in Crops.CROPS:
		var card := CropCard.new(id)
		bind(card, _plant.bind(id))
		cards.add_child(card)
		crop_cards.append(card)
	empty.add_child(cards)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	empty.add_child(info)
	_info_crop = _start_crop()

	var sown := add_section()
	_sown = sown.get_parent()
	var top := MenuTheme.stack(HBoxContainer.new(), UiSpace.MID)
	var texts := MenuTheme.stack(VBoxContainer.new(), UiSpace.S)
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	texts.size_flags_horizontal = SIZE_EXPAND_FILL
	_bar.custom_minimum_size = Vector2(0, BAR_HEIGHT)
	_bar.mouse_filter = MOUSE_FILTER_IGNORE
	_bar.draw.connect(_draw_bar)
	for part: Control in [crop_name, _bar, days]:
		texts.add_child(part)
	top.add_child(_picture)
	top.add_child(texts)
	sown.add_child(top)
	gives.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sown.add_child(gives)
	bind(harvest_button, GardenScreen.harvest.bind(player, plot))


func footer_right() -> Array[PanelButton]:
	return [harvest_button]


func refresh() -> void:
	_empty.visible = plot.crop == ""
	_sown.visible = plot.crop != ""
	harvest_button.visible = plot.is_ripe()  # in the footer, so no section hides it
	if plot.crop == "":
		_refresh_cards()
		return
	var row: Dictionary = Crops.CROPS[plot.crop]
	_picture.texture = icons.icon_for(plot.crop)
	crop_name.text = row.name
	growth = clampf(plot.growth / plot.days_needed(), 0.0, 1.0)
	_bar.queue_redraw()
	days.text = "Ripe" if plot.is_ripe() else _ripe_in(plot.days_needed() - plot.growth)
	gives.text = _gives(plot.crop)
	harvest_button.why = BuildingScreen.PAUSED if GameClock.is_paused() else ""


func _refresh_cards() -> void:
	var panel := player.building_panel
	for card in crop_cards:
		var row: Dictionary = Crops.CROPS[card.crop]
		card.picture = icons.icon_for(card.crop)
		card.seeds = player.inventory.count(row.seed)
		card.why = BuildingScreen.PAUSED if GameClock.is_paused() else "" if card.seeds > 0 \
			else "Pick wild %s to get a seed" % Items.item_name(row.forage).to_lower()
		if panel != null and panel.focused == card:
			_info_crop = card.crop
	info.text = "%s. %s." % [_ripe_in(Crops.CROPS[_info_crop].days), _gives(_info_crop)]


## "Ripe in 1.5 days" for `left` growth days at the speed things grow now.
func _ripe_in(left: float) -> String:
	var rate := plot.rate_now()
	if rate <= 0.0:
		return STORM
	var count := ("%.1f" % maxf(left / rate, 0.1)).trim_suffix(".0")
	return "Ripe in %s %s" % [count, "day" if count == "1" else "days"]


## What this player's harvest of crop `id` gives, their green hands included.
func _gives(id: String) -> String:
	var parts: PackedStringArray = []
	var out: Dictionary = Crops.CROPS[id].yield
	for item: String in out:
		parts.append("%d %s" % [out[item] + int(player.perk("green_hands", 0.0)), Items.item_name(item).to_lower()])
	parts.append("%d seed" % Crops.SEEDS_PER_HARVEST)
	return "Gives " + ", ".join(parts)


## The crop planted last when its seed is in the bag, else the first with a seed there, else the one planted last.
func _start_crop() -> String:
	var bag: Array[Inventory] = [player.inventory]
	var id := Crops.plantable(plot.choice, bag)
	return id if id != "" else plot.choice if Crops.CROPS.has(plot.choice) else Crops.CROPS.keys()[0]


func _plant(id: String) -> void:
	GardenScreen.plant(player, plot, id)
	screen.close()


func _draw_bar() -> void:
	var radius := BAR_HEIGHT * 0.5
	MenuTheme.draw_gradient_box(_bar, Rect2(Vector2.ZERO, _bar.size), radius, MenuTheme.BUTTON, MenuTheme.BUTTON)
	if growth > 0.0:
		var done := Vector2(maxf(BAR_HEIGHT, _bar.size.x * growth), _bar.size.y)
		MenuTheme.draw_gradient_box(_bar, Rect2(Vector2.ZERO, done), radius, MenuTheme.TEAL, MenuTheme.TEAL)


func state_text() -> String:
	if plot.crop == "":
		return "Choose what to plant"
	return "Ready to harvest" if plot.is_ripe() else "Growing"


func state_color() -> Color:
	return MenuTheme.ENOUGH if plot.is_ripe() else MenuTheme.DIM


## "Harvest" on a ripe bed, a crop with a seed on an empty one, else Close.
func first_focus(_left_view: Variant) -> PanelButton:
	if plot.is_ripe():
		return harvest_button
	if plot.crop != "":
		return null
	var card := crop_cards[Crops.CROPS.keys().find(_start_crop())]
	return card if player.inventory.count(Crops.CROPS[card.crop].seed) > 0 else null


## The bed changed under the panel: a harvest, or a farmer's turn.
func focus_after(_gone: PanelButton) -> PanelButton:
	return first_focus(null)
