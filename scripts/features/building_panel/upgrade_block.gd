class_name UpgradeBlock
extends HBoxContainer
## The upgrade of a building as its panel shows it: the next tier, what it improves and have / need for each material
## at the left, the button at the right.

const CHIP_ICON := 18.0
const SHORT_TEXT := "Not enough materials"

var button := PanelButton.new("Upgrade")
var title := BuildingPage.line(BuildingPage.HEADING)
var gain := BuildingPage.line(BuildingPage.DETAIL, MenuTheme.DIM)
var short := BuildingPage.line(BuildingPage.DETAIL, MenuTheme.CORAL)
var amounts: Array[Label] = []  # "have / need name", one per material
var _materials := MenuTheme.stack(HBoxContainer.new(), UiSpace.MID)
var _pictures: Array[TextureRect] = []
var _items: Array = []  # what the material chips show


func _init() -> void:
	MenuTheme.stack(self, UiSpace.M)
	var texts := MenuTheme.stack(VBoxContainer.new(), UiSpace.TIGHT)
	texts.size_flags_horizontal = SIZE_EXPAND_FILL
	short.text = SHORT_TEXT
	for part: Control in [title, gain, _materials, short]:
		texts.add_child(part)
	button.size_flags_vertical = SIZE_SHRINK_CENTER
	add_child(texts)
	add_child(button)


## `cost` is what the upgrade charges; `player` and every storage count towards it. `blocked` says why the building
## cannot grow where it stands, whatever it costs.
func show_offer(p_title: String, p_gain: String, cost: Dictionary, player: Player, icons: ModelIcons, blocked := "") -> void:
	title.text = p_title
	gain.text = p_gain
	if cost.keys() != _items:
		_build(cost.keys())
	var sources := player.count_sources()
	var is_short := false
	for i in _items.size():
		var item: String = _items[i]
		var have := Recipes.in_stock(item, sources)
		var enough: bool = have >= cost[item]
		is_short = is_short or not enough
		_pictures[i].texture = icons.icon_for(item)
		amounts[i].text = "%d / %d %s" % [have, cost[item], Items.item_name(item).to_lower()]
		amounts[i].add_theme_color_override("font_color", MenuTheme.ENOUGH if enough else MenuTheme.CORAL)
	_materials.visible = true
	short.text = blocked if blocked != "" else SHORT_TEXT
	short.visible = blocked != "" or is_short
	button.visible = true
	button.why = short.text if short.visible else ""


## The last tier: nothing left to buy.
func show_last(p_title: String, p_gain: String) -> void:
	title.text = p_title
	gain.text = p_gain
	for part: Control in [_materials, short, button]:
		part.visible = false


func _build(items: Array) -> void:
	_items = items
	amounts.clear()
	_pictures.clear()
	for old in _materials.get_children():
		_materials.remove_child(old)
		old.queue_free()
	for item: String in items:
		var chip := MenuTheme.stack(HBoxContainer.new(), UiSpace.TIGHT)
		var picture := MenuTheme.picture(CHIP_ICON)
		var amount := MenuTheme.label("", BuildingPage.DETAIL, MenuTheme.TEXT, 0, 0.3)
		chip.add_child(picture)
		chip.add_child(amount)
		_materials.add_child(chip)
		_pictures.append(picture)
		amounts.append(amount)
