class_name RecipePage
extends BuildingPage
## The recipe screen of a machine. A card shows what its recipe takes, and only the two buttons below queue it.

const COLUMNS := 4
const DETAIL_ICON := 56.0
const DETAIL_FONT := 18
const PART_ICON := 22.0
const PART_FONT := 15
const CLOCK := 20.0
const WRAPS_AT := 3  # with this many ingredients a recipe needs two lines

var machine: Machine
var queue_one := PanelButton.new("Queue 1")
var queue_many := PanelButton.new("Queue %d" % MachineScreen.QUEUE_MANY)
var _cards: Array[RecipeCard] = []
var _grid := GridContainer.new()
var _locked := line(DETAIL, MenuTheme.DIM)
var _detail: VBoxContainer
var _icon := MenuTheme.picture(DETAIL_ICON)
var _name := MenuTheme.label("", DETAIL_FONT, MenuTheme.TEXT, 0, 0.3)
var _amount := line(DETAIL_FONT, MenuTheme.DIM)
var _time := MenuTheme.label("", PART_FONT, MenuTheme.TEXT, 0, 0.3)
var _parts := HFlowContainer.new()
var _part_labels := {}  # ingredient -> its Label
var _shown := ""  # the recipe the details were built for
var _queue_chips: Array[RecipeChip] = []
var _queue_marks: Array[Label] = []  # the sign before each chip


func _init(p_screen: MachineScreen) -> void:
	super(p_screen)
	machine = p_screen.machine
	var list := add_section()
	_grid.columns = COLUMNS
	_grid.mouse_filter = MOUSE_FILTER_IGNORE
	_grid.add_theme_constant_override("h_separation", UiSpace.M)
	_grid.add_theme_constant_override("v_separation", UiSpace.M)
	list.add_child(_grid)
	list.add_child(_locked)
	_detail = add_section()
	_detail.add_child(_build_head())
	add_pair(_detail, bind(queue_one, _queue.bind(false)), bind(queue_many, _queue.bind(true)))


## Icon | name and how many it makes, over the ingredients | how long it takes.
func _build_head() -> HBoxContainer:
	var head := MenuTheme.stack(HBoxContainer.new(), UiSpace.M)
	_icon.size_flags_vertical = SIZE_SHRINK_CENTER
	var texts := MenuTheme.stack(VBoxContainer.new(), UiSpace.TIGHT)
	texts.size_flags_horizontal = SIZE_EXPAND_FILL
	var title := MenuTheme.stack(HBoxContainer.new(), UiSpace.TIGHT)
	for part: Control in [_name, _amount, PanelGlyph.new(PanelGlyph.Shape.CLOCK, CLOCK), _time]:
		title.add_child(part)
	_parts.mouse_filter = MOUSE_FILTER_IGNORE
	_parts.add_theme_constant_override("h_separation", UiSpace.MID)
	_parts.add_theme_constant_override("v_separation", UiSpace.TIGHT)
	texts.add_child(title)
	texts.add_child(_parts)
	head.add_child(_icon)
	head.add_child(texts)
	return head


func header_extra() -> Control:
	var row := MenuTheme.stack(HBoxContainer.new(), UiSpace.TIGHT)
	for i in Machine.MAX_QUEUE:
		var mark := MenuTheme.label("›", DETAIL, MenuTheme.DIM, 0)
		var chip := RecipeChip.new()
		chip.size_flags_vertical = SIZE_SHRINK_CENTER
		row.add_child(mark)
		row.add_child(chip)
		_queue_marks.append(mark)
		_queue_chips.append(chip)
	return row


func footer() -> Array[PanelButton]:
	return [bind(PanelButton.new("Back", PanelButton.Kind.QUIET), func() -> void: screen.view = "")]


func state_text() -> String:
	return "What should it make?"


func first_focus(_left_view: Variant) -> PanelButton:
	for card in _cards:
		if card.recipe == _picked():
			return card
	return null


## An unlock builds the cards again, so the new card of the same recipe takes over.
func focus_after(gone: PanelButton) -> PanelButton:
	for card in _cards:
		if gone is RecipeCard and card.recipe == (gone as RecipeCard).recipe:
			return card
	return null


func refresh() -> void:
	var list := machine.available_recipes()
	if list != _cards.map(func(card: RecipeCard) -> String: return card.recipe):
		_build_cards(list)
	var locked := Recipes.for_machine(machine.machine_type()).size() - list.size()
	_locked.text = "%d more unlock as you find new resources" % locked
	_locked.visible = locked > 0
	_grid.visible = not list.is_empty()
	var queue := MachinePage.queue_entries(machine, player)
	for i in _queue_chips.size():
		_queue_chips[i].visible = i < queue.size()
		_queue_marks[i].visible = i > 0 and i < queue.size()
		if i < queue.size():
			_queue_chips[i].show_entry(queue[i], icons)
	for card in _cards:
		card.icon_texture = icons.icon_for(StatusLamps.output_item(card.recipe))
		card.look = [card.recipe == _picked()] + _badge(card.recipe, queue)
	(_detail.get_parent() as Control).visible = not list.is_empty()
	if not list.is_empty():
		_refresh_detail()


## How many of `recipe` are queued, and whether materials for them are missing. "play" on what it makes without a queue.
func _badge(recipe: String, queue: Array[Array]) -> Array:
	for i in queue.size():
		if machine.queue[i].recipe == recipe:
			return [str(queue[i][1]), queue[i][2]]
	return ["play" if queue.is_empty() and recipe == machine.recipe and not machine.is_done() else "", false]


## The recipe whose details show: the pressed card, else the first.
func _picked() -> String:
	var picked := (screen as MachineScreen).picked
	if _cards.is_empty() or _cards.any(func(card: RecipeCard) -> bool: return card.recipe == picked):
		return picked
	return _cards[0].recipe


func _build_cards(list: Array[String]) -> void:
	for old in _cards:
		_grid.remove_child(old)
		old.queue_free()
	_cards.clear()
	var most := 0
	for recipe in list:
		var card := RecipeCard.new(recipe)
		bind(card, _pick.bind(recipe))
		_grid.add_child(card)
		_cards.append(card)
		most = maxi(most, Recipes.RECIPES[recipe]["in"].size())
	# Room for the longest list, so the panel does not jump from card to card.
	var lines := 2 if most >= WRAPS_AT else 1
	_parts.custom_minimum_size.y = lines * PART_ICON + (lines - 1) * UiSpace.TIGHT


## A card was pressed: its details show and the queue buttons are next.
func _pick(recipe: String) -> void:
	(screen as MachineScreen).picked = recipe
	player.building_panel.focus_on(queue_one)


func _queue(many: bool) -> void:
	MachineScreen.queue_recipe(player, machine, _picked(), many)


func _refresh_detail() -> void:
	var id := _picked()
	var recipe: Dictionary = Recipes.RECIPES[id]
	if id != _shown:
		_shown = id
		_build_parts(recipe["in"])
	var product := StatusLamps.output_item(id)
	_icon.texture = icons.icon_for(product)
	_name.text = Recipes.recipe_name(id)
	_amount.text = "x%d" % recipe.out[product] if recipe.out[product] > 1 else ""
	_time.text = "%d s" % roundi(recipe.time)
	var sources := player.count_sources()
	for item: String in _part_labels:
		var has: int = Inventory.total_in(sources, item) + int(machine.inputs.get(item, 0))
		(_part_labels[item] as Label).add_theme_color_override("font_color", MenuTheme.CORAL if has < recipe["in"][item] else MenuTheme.TEXT)
	var problem := machine.queue_problem(id)
	queue_one.why = problem
	queue_many.why = problem


func _build_parts(takes: Dictionary) -> void:
	for old in _parts.get_children():
		_parts.remove_child(old)
		old.queue_free()
	_part_labels.clear()
	for item: String in takes:
		var part := MenuTheme.stack(HBoxContainer.new(), UiSpace.TIGHT)
		var picture := MenuTheme.picture(PART_ICON)
		picture.texture = icons.icon_for(item)
		var text := MenuTheme.label("%d %s" % [takes[item], Items.item_name(item).to_lower()], PART_FONT, MenuTheme.TEXT, 0, 0.3)
		part.add_child(picture)
		part.add_child(text)
		_parts.add_child(part)
		_part_labels[item] = text
