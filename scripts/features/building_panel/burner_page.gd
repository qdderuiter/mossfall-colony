class_name BurnerPage
extends BuildingPage
## The page of a burner's panel: how long its fuel lasts over a bar of the hopper, and the three fuels to add. The line
## under the name says whether it makes power.

const CLOCK := 20.0
const BAR_HEIGHT := 10.0
const EMPTY := "Empty"
const NO_POWER := "No fuel, so no power"
const FULL := "The burner is full"

## A tall button: the fuel's picture, its name and how many you carry.
class FuelButton extends PanelButton:
	const SIZE := Vector2(112, 128)
	const PICTURE := 56.0

	var item := ""
	var picture := MenuTheme.picture(PICTURE)
	var name_label := BuildingPage.line(BuildingPage.HEADING)
	var count_label := BuildingPage.line(BuildingPage.DETAIL, MenuTheme.DIM)

	func _init(p_item: String) -> void:
		super()
		item = p_item
		custom_minimum_size = SIZE
		size_flags_horizontal = SIZE_EXPAND_FILL
		var column := MenuTheme.stack(VBoxContainer.new(), UiSpace.TIGHT)
		column.alignment = BoxContainer.ALIGNMENT_CENTER
		column.mouse_filter = MOUSE_FILTER_IGNORE
		column.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		picture.size_flags_horizontal = SIZE_SHRINK_CENTER
		name_label.text = Items.item_name(item)
		for part: Control in [picture, name_label, count_label]:
			column.add_child(part)
		for text_line: Label in [name_label, count_label]:
			text_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		add_child(column)

	func show_count(carried: int, icons: ModelIcons) -> void:
		picture.texture = icons.icon_for(item)
		picture.modulate.a = 1.0 if why == "" else 0.5
		name_label.add_theme_color_override("font_color", MenuTheme.TEXT if why == "" else MenuTheme.DIM)
		count_label.text = "You have %d" % carried if carried > 0 else "None"


var burner: BurnerGen
var fuel_buttons: Array[FuelButton] = []  # in BurnerGen.FUELS order
var clock := PanelGlyph.new(PanelGlyph.Shape.CLOCK, CLOCK, MenuTheme.TEAL)
var time_label := line(HEADING)
var hopper_label := line(DETAIL, MenuTheme.DIM)
var share := 0.0  # of the hopper, as the bar shows it
var _bar := Control.new()


func _init(p_screen: BurnerScreen) -> void:
	super(p_screen)
	burner = p_screen.burner
	var hopper := add_section()
	var head := MenuTheme.stack(HBoxContainer.new(), UiSpace.S)
	hopper_label.size_flags_horizontal = SIZE_SHRINK_END
	hopper_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	for part: Control in [clock, time_label, hopper_label]:
		head.add_child(part)
	hopper.add_child(head)
	_bar.custom_minimum_size = Vector2(0, BAR_HEIGHT)
	_bar.mouse_filter = MOUSE_FILTER_IGNORE
	_bar.draw.connect(func() -> void: BuildingPage.draw_bar(_bar, share, MenuTheme.TEAL))
	hopper.add_child(_bar)

	var fuels := add_section()
	var heading := line(HEADING)
	heading.text = "Add fuel"
	fuels.add_child(heading)
	var row := MenuTheme.stack(HBoxContainer.new(), UiSpace.M)
	for item: String in BurnerGen.FUELS:
		var button := FuelButton.new(item)
		bind(button, BurnerScreen.load_fuel.bind(player, burner, item))
		row.add_child(button)
		fuel_buttons.append(button)
	fuels.add_child(row)


func refresh() -> void:
	var paused := GameClock.is_paused()
	var seconds := burner.seconds_left()
	clock.visible = seconds > 0
	time_label.text = MachineTag.clock_text(seconds) if seconds > 0 else EMPTY
	var held := burner.fuel_count()
	var full := held >= BurnerGen.MAX_FUEL
	hopper_label.text = "%s%d / %d" % ["Full, " if full else "", held, BurnerGen.MAX_FUEL]
	share = float(held) / BurnerGen.MAX_FUEL
	_bar.queue_redraw()
	for button in fuel_buttons:
		var carried := player.inventory.count(button.item)
		button.why = BuildingScreen.PAUSED if paused else FULL if full \
			else "" if carried > 0 else "You carry no %s" % Items.item_name(button.item).to_lower()
		button.show_count(carried, icons)


func state_text() -> String:
	return "Generates %d power" % roundi(BurnerGen.POWER) if burner.is_burning() else NO_POWER


func state_color() -> Color:
	return MenuTheme.DIM if burner.is_burning() else MenuTheme.CORAL


## The first fuel you carry, else Close.
func first_focus(_left_view: Variant) -> PanelButton:
	for button in fuel_buttons:
		if player.inventory.count(button.item) > 0:
			return button
	return null
