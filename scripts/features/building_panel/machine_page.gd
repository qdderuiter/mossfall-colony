class_name MachinePage
extends BuildingPage
## The first page of a machine's panel: what goes in and out, what it makes, and its settings.

const NOTHING_READY := "Nothing to take yet"
const NO_CRYSTAL := "Crystals fall with meteors"
const ONE_ICON := 56.0  # for the product, and for the input when there is only one
const MANY_ICON := 52.0
const COUNT_FONT := 13
const TILE := 40.0  # the rounded square behind a setting's sign
const SIGN := 24.0

var machine: Machine
var load_button := PanelButton.new("Load")
var take_button := PanelButton.new("Take")
var change_button := PanelButton.new("Change")
var clear_button := PanelButton.new("Clear")
var overdrive_switch := PanelSwitch.new()
var refill_switch := PanelSwitch.new()
var crystal_button := PanelButton.new("Insert")
var _flow := MenuTheme.stack(HBoxContainer.new(), UiSpace.M)
var _flow_recipe := ""  # the recipe `_flow` was built for
var _inputs := {}  # item -> its Pile
var _output: Pile
var _arrow: FlowArrow
var _recipe_icon := MenuTheme.picture(ROW_ICON)
var _recipe_lines: Array[Label]
var _queue_row := MenuTheme.stack(HBoxContainer.new(), UiSpace.S)
var _queue_label := MenuTheme.label("", DETAIL, MenuTheme.DIM, 0, 0.3)
var _queue_chips := MenuTheme.stack(HBoxContainer.new(), UiSpace.S)
var _overdrive_lines: Array[Label]
var _refill_lines: Array[Label]
var _crystal_icon := MenuTheme.picture(ROW_ICON)
var _crystal_lines: Array[Label]


## An item with its name and how many there are.
class Pile extends VBoxContainer:
	var _name: Label
	var _count: Label

	func _init(item: String, icon: float, icons: ModelIcons, has_name: bool) -> void:
		MenuTheme.stack(self, 0)
		var picture := MenuTheme.picture(icon)
		picture.texture = icons.icon_for(item)
		add_child(picture)
		_name = BuildingPage.line(BuildingPage.DETAIL)
		_name.text = Items.item_name(item)
		_name.visible = has_name
		_count = BuildingPage.line(COUNT_FONT, MenuTheme.DIM)
		if not has_name:
			_count.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		for text: Label in [_name, _count]:
			text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			add_child(text)

	func show_count(text: String) -> void:
		_count.text = text

	## What stands under the picture in place of the item's name.
	func show_name(text: String) -> void:
		_name.text = text


func _init(p_screen: MachineScreen) -> void:
	super(p_screen)
	machine = p_screen.machine
	var goods := add_section()
	goods.add_child(_flow)
	add_pair(goods, bind(load_button, p_screen.press_key.bind("load")), bind(take_button, MachineScreen.take.bind(player, machine)))

	var recipe := add_section()
	_recipe_lines = add_row(recipe, _recipe_icon, bind(change_button, _change))
	_queue_chips.size_flags_horizontal = SIZE_EXPAND_FILL
	for part: Control in [_queue_label, _queue_chips, bind(clear_button, MachineScreen.clear_queue.bind(player, machine))]:
		_queue_row.add_child(part)
	recipe.add_child(_queue_row)

	var settings := add_section()
	_overdrive_lines = add_row(settings, _tile(PanelGlyph.Shape.BOLT), bind(overdrive_switch, p_screen.press_key.bind("prev", true)))
	_refill_lines = add_row(settings, _tile(PanelGlyph.Shape.DRONE), bind(refill_switch, p_screen.press_key.bind("prev")))
	_crystal_lines = add_row(settings, _crystal_icon, bind(crystal_button, MachineScreen.toggle_crystal.bind(player, machine)))
	_overdrive_lines[0].text = "Overdrive"
	_refill_lines[0].text = "Refill by drone"
	_crystal_lines[0].text = "Crystal slot"


func _change() -> void:
	(screen as MachineScreen).picked = machine.recipe
	screen.view = MachineScreen.RECIPES


func _tile(shape: PanelGlyph.Shape) -> PanelContainer:
	var tile := PanelContainer.new()
	tile.custom_minimum_size = Vector2(TILE, TILE)
	tile.size_flags_vertical = SIZE_SHRINK_CENTER
	tile.mouse_filter = MOUSE_FILTER_IGNORE
	tile.add_theme_stylebox_override("panel", MenuTheme.flat_box(MenuTheme.BLOCK, UiSpace.RADIUS_CONTROL))
	var glyph := PanelGlyph.new(shape, SIGN)
	glyph.size_flags_horizontal = SIZE_SHRINK_CENTER
	tile.add_child(glyph)
	return tile


func refresh() -> void:
	if machine.recipe != _flow_recipe:
		_build_flow()
	_refresh_goods()
	_refresh_recipe()
	_refresh_settings()


## The inputs, the arrow and the product of the recipe it has now.
func _build_flow() -> void:
	_flow_recipe = machine.recipe
	for old in _flow.get_children():
		_flow.remove_child(old)
		old.queue_free()
	_inputs.clear()
	var recipe: Dictionary = Recipes.RECIPES[machine.recipe]
	var takes: Dictionary = recipe["in"]
	var sources := MenuTheme.stack(HBoxContainer.new(), UiSpace.S)
	sources.alignment = BoxContainer.ALIGNMENT_CENTER
	for item: String in takes:
		var pile := Pile.new(item, ONE_ICON if takes.size() == 1 else MANY_ICON, icons, takes.size() == 1)
		pile.alignment = BoxContainer.ALIGNMENT_CENTER
		sources.add_child(pile)
		_inputs[item] = pile
	if takes.size() == 1:
		(_inputs.values()[0] as Pile).size_flags_horizontal = SIZE_EXPAND_FILL
	_arrow = FlowArrow.new()
	_output = Pile.new(_product(), ONE_ICON, icons, true)
	for part: Control in [sources, _arrow, _output]:
		if part != _arrow:
			part.size_flags_horizontal = SIZE_EXPAND_FILL
		_flow.add_child(part)


func _product() -> String:
	return StatusLamps.output_item(machine.recipe)


func _refresh_goods() -> void:
	for item: String in _inputs:
		var have: int = machine.inputs.get(item, 0)
		(_inputs[item] as Pile).show_count("%d / %d" % [have, maxi(have, machine.input_cap(item))])
	_arrow.ratio = machine.progress_ratio()
	var ready := "%d / %d ready" % [machine.storage.count(_product()), Machine.OUTPUT_MAX]
	for stack in machine.storage.stacks():
		if stack != null and stack.id != _product():
			ready += ", %d %s" % [stack.count, Items.item_name(stack.id).to_lower()]
	_output.show_count(ready)
	load_button.why = BuildingScreen.PAUSED if GameClock.is_paused() else _load_problem()
	take_button.why = BuildingScreen.PAUSED if GameClock.is_paused() else "" if machine.has_output() else NOTHING_READY
	take_button.kind = PanelButton.Kind.MAIN
	load_button.kind = PanelButton.Kind.PLAIN if take_button.why == "" else PanelButton.Kind.MAIN


func _load_problem() -> String:
	if not machine.loadable(player).is_empty():
		return ""
	for item: String in machine.input_caps():
		if machine.accepts_delivery(item):
			return "No %s in your bag or crates" % Items.item_name(item).to_lower()
	return "Everything is loaded"


func _refresh_recipe() -> void:
	var recipe: Dictionary = Recipes.RECIPES[machine.recipe]
	_recipe_icon.texture = icons.icon_for(_product())
	_recipe_lines[0].text = Recipes.recipe_name(machine.recipe)
	var queue := queue_entries(machine, player)
	var is_short: bool = not queue.is_empty() and queue[0][2]
	if not queue.is_empty():
		_recipe_lines[1].text = "%d to go" % queue[0][1]
	else:
		_recipe_lines[1].text = "Finished" if machine.is_done() else "Makes %d every %d s" % [recipe.out[_product()], roundi(recipe.time)]
	_recipe_lines[1].add_theme_color_override("font_color", MenuTheme.CORAL if is_short else MenuTheme.DIM)
	_queue_row.visible = machine.can_clear()
	if queue.is_empty():
		var left := machine.unused_inputs()
		for item: String in left:
			queue.append([item, left[item], false])
		_queue_label.text = "Left over"
	else:
		queue.remove_at(0)
		_queue_label.text = "Then it stops" if queue.is_empty() else "Next"
	RecipeChip.fill(_queue_chips, queue, icons)


## The queue of `m` as RecipeChip entries. One is short when `player`, the storages and the machine together miss
## materials for all that is queued.
static func queue_entries(m: Machine, player: Player) -> Array[Array]:
	var sources := player.count_sources()
	var caps := m.input_caps()
	var out: Array[Array] = []
	for entry in m.queue:
		var recipe := String(entry.recipe)
		var is_short := false
		for item: String in Recipes.RECIPES[recipe]["in"]:
			is_short = is_short or Inventory.total_in(sources, item) + int(m.inputs.get(item, 0)) < int(caps[item])
		out.append([StatusLamps.output_item(recipe), m.queued_batches(recipe), is_short])
	return out


func _refresh_settings() -> void:
	overdrive_switch.is_on = machine.overdrive
	overdrive_switch.why = BuildingScreen.PAUSED if GameClock.is_paused() \
		else Machine.NO_OVERDRIVE if not machine.overdrive and machine.is_power_short() else ""
	_overdrive_lines[1].text = overdrive_switch.why if overdrive_switch.why != "" \
		else "%sx speed for %sx power" % [Machine.OVERDRIVE_SPEED, Machine.OVERDRIVE_POWER]
	var problem := machine.restock_problem()
	refill_switch.is_on = machine.auto_restock and problem != Machine.NO_HUB
	refill_switch.why = problem if problem == Machine.NO_HUB else BuildingScreen.PAUSED if GameClock.is_paused() else ""
	_refill_lines[1].text = problem if problem != "" else "Drones bring what it needs"
	var held := MachineScreen.held_crystal(player)
	var shown := machine.crystal if machine.crystal != "" else held
	_crystal_icon.texture = icons.icon_for(shown if shown != "" else Items.CRYSTAL_AMBER)
	_crystal_icon.modulate.a = 1.0 if shown != "" else 0.4
	crystal_button.text = "Insert" if machine.crystal == "" else "Remove"
	crystal_button.why = NO_CRYSTAL if shown == "" else ""
	if machine.crystal != "":
		_crystal_lines[1].text = "%s: %s" % [Items.item_name(shown), Items.crystal_effect(shown)]
	elif held != "":
		_crystal_lines[1].text = "You have one: %s" % Items.crystal_effect(held)
	else:
		_crystal_lines[1].text = NO_CRYSTAL


func state_text() -> String:
	if machine.is_done():
		return "All done"
	match machine.status_state():
		Building.State.NO_POWER:
			return machine.link_text() if machine.link_text() != "" else "No power"
		Building.State.NO_INPUT:
			var missing := machine.missing_inputs().map(func(item: String) -> String: return Items.item_name(item).to_lower())
			return "Needs %s" % " and ".join(missing)
		Building.State.OUTPUT_FULL:
			return "Full, take the items"
	if machine.is_power_short():
		return "Low power"
	var parts: PackedStringArray = ["Running"]
	if machine.burst_left > 0.0:
		parts.append("double speed for %d s" % ceili(machine.burst_left))
	for extra: String in [machine.tended_text(), machine.bonus_text()]:
		if extra != "":
			parts.append(extra)
	return ", ".join(parts)


func state_color() -> Color:
	if machine.is_done():
		return MenuTheme.DIM
	return MenuTheme.TEAL if machine.status() == "" and machine.hums() else MenuTheme.SUN


## Back from the recipe screen it is the button that led there.
func first_focus(left_view: Variant) -> PanelButton:
	if left_view != null:
		return change_button
	for button: PanelButton in [take_button, load_button]:
		if button.why == "":
			return button
	return null


func focus_after(gone: PanelButton) -> PanelButton:
	return change_button if gone == clear_button else null
