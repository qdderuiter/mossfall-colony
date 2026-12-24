class_name UpgradeCard
extends GlassPanel
## The card over an upgradable structure a player faces: the upgrade's name, each material's icon over have/need,
## and the key that pays. `offer` is `Building.upgrade_offer`.

const ICON := 40
const COLUMN := 56  # least width of a material, so short names do not crowd their neighbours
const TITLE_FONT := 16
const AMOUNT_FONT := 16
const NAME_FONT := 12
const SHORT_TEXT := "Not enough materials"

var title := ""
var amounts: Array[Label] = []  # "have/need", one per material
var footer := ""
var _shown := []  # what the labels were built from
var _pictures := {}  # item id -> TextureRect


func _init() -> void:
	super()
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # clicks go on to the world
	var margins := StyleBoxEmpty.new()  # GlassPanel paints the panel itself
	margins.content_margin_left = UiSpace.M
	margins.content_margin_right = UiSpace.M
	margins.content_margin_top = UiSpace.S
	margins.content_margin_bottom = UiSpace.S
	add_theme_stylebox_override("panel", margins)


## Fills the card with `offer` as `player` sees it, rebuilding only when something on it changed.
func show_offer(offer: Dictionary, player: Player, icons: ModelIcons) -> void:
	var cost: Dictionary = offer.cost
	var sources := player.count_sources()
	var have := {}
	for item: String in cost:
		have[item] = Recipes.in_stock(item, sources)
	var key := InputSetup.with_keys("{prev}", player)
	var shown := [offer.title, cost, have, offer.blocked, key]
	if shown != _shown:
		_shown = shown
		_build(offer, have, key)
	for item: String in _pictures:  # an icon starts as a swatch and turns into its model render
		(_pictures[item] as TextureRect).texture = icons.icon_for(item)


func _build(offer: Dictionary, have: Dictionary, key: String) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	amounts.clear()
	_pictures.clear()
	var column := _box(VBoxContainer.new(), UiSpace.TIGHT)
	add_child(column)
	title = offer.title
	column.add_child(_text(title, TITLE_FONT, MenuTheme.TEXT, 0.6))
	var cost: Dictionary = offer.cost
	var materials := _box(HBoxContainer.new(), UiSpace.M)
	column.add_child(materials)
	var short := false
	for item: String in cost:
		var material := _box(VBoxContainer.new(), 0)
		material.custom_minimum_size.x = COLUMN
		materials.add_child(material)
		var picture := TextureRect.new()
		picture.custom_minimum_size = Vector2(ICON, ICON)
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		material.add_child(picture)
		_pictures[item] = picture
		var enough: bool = have[item] >= cost[item]
		short = short or not enough
		var amount := _text("%d/%d" % [have[item], cost[item]], AMOUNT_FONT,
			MenuTheme.ENOUGH if enough else BuildGhost.COST_MISSING, 0.6)
		material.add_child(amount)
		amounts.append(amount)
		material.add_child(_text(Items.item_name(item), NAME_FONT, MenuTheme.DIM))
	var blocked: String = offer.blocked
	footer = blocked if blocked != "" else SHORT_TEXT if short else "%s upgrade" % key
	if blocked != "" or short:
		column.add_child(_text(footer, NAME_FONT, BuildGhost.COST_MISSING))
		return
	var row := _box(HBoxContainer.new(), UiSpace.S)
	column.add_child(row)
	var cap := PanelContainer.new()
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = MenuTheme.TEXT
	box.set_corner_radius_all(UiSpace.TIGHT)
	box.content_margin_left = UiSpace.S
	box.content_margin_right = UiSpace.S
	cap.add_theme_stylebox_override("panel", box)
	cap.add_child(_text(key, NAME_FONT, MenuTheme.INDIGO, 0.6))
	row.add_child(cap)
	row.add_child(_text("upgrade", NAME_FONT, MenuTheme.DIM))


func _box(box: BoxContainer, gap: int) -> BoxContainer:
	box.add_theme_constant_override("separation", gap)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return box


func _text(text: String, size: int, color: Color, bold := 0.0) -> Label:
	var label := MenuTheme.label(text, size, color, 0, bold)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label
