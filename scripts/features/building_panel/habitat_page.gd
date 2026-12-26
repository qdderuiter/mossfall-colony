class_name HabitatPage
extends BuildingPage
## The page of a home's panel: its beds, its pantry, and the next tier or the better bed. The line under the name says
## who lives there.

const BED_SIZE := 24.0
const BAR_HEIGHT := 10.0
const LOW_FOOD := 3  # below this the bar warns

var habitat: Habitat
var sleep_button := PanelButton.new("Sleep", PanelButton.Kind.MAIN)
var add_button := PanelButton.new("Add biomass")
var upgrade := UpgradeBlock.new()
var beds_label: Label
var why_label: Label
var food_label: Label
var share := 0.0  # of the pantry, as the bar shows it
var _bar := Control.new()
var _food_icon := MenuTheme.picture(ROW_ICON)
var _upgrade_section: Control


func _init(p_screen: HabitatScreen) -> void:
	super(p_screen)
	habitat = p_screen.habitat
	var bed := CenterContainer.new()
	bed.custom_minimum_size = Vector2(ROW_ICON, ROW_ICON)
	bed.mouse_filter = MOUSE_FILTER_IGNORE
	bed.add_child(PanelGlyph.new(PanelGlyph.Shape.BED, BED_SIZE, MenuTheme.DIM))
	var beds := add_row(add_section(), bed, sleep_button)
	beds_label = beds[0]
	why_label = beds[1]

	var food := add_row(add_section(), _food_icon, add_button)
	food_label = food[0]
	food[1].visible = false  # the bar stands in its place
	_bar.custom_minimum_size = Vector2(0, BAR_HEIGHT)
	_bar.mouse_filter = MOUSE_FILTER_IGNORE
	_bar.draw.connect(func() -> void:
		BuildingPage.draw_bar(_bar, share, MenuTheme.CORAL if habitat.pantry < LOW_FOOD else MenuTheme.TEAL))
	food[0].get_parent().add_child(_bar)

	var rows := add_section()
	rows.add_child(upgrade)
	_upgrade_section = rows.get_parent()
	bind(sleep_button, p_screen.sleep)
	bind(add_button, p_screen.press_key.bind("load"))
	bind(upgrade.button, p_screen.press_key.bind("prev"))


func refresh() -> void:
	var paused := GameClock.is_paused()
	var free := habitat.free_beds()
	beds_label.text = "All beds are taken" if free <= 0 else "%d free %s" % [free, "bed" if free == 1 else "beds"]
	var no_sleep := habitat.world.sleep.sleep_why(habitat)
	sleep_button.visible = no_sleep == ""
	sleep_button.why = BuildingScreen.PAUSED if paused else ""
	why_label.text = no_sleep if no_sleep != "" else "Sleep until %02d:00" % (int(NightSleep.WAKE_HOUR))

	_food_icon.texture = icons.icon_for(Habitat.FOOD)
	food_label.text = "Food %d / %d" % [habitat.pantry, Habitat.PANTRY_MAX]
	food_label.add_theme_color_override("font_color", MenuTheme.CORAL if habitat.pantry == 0 else MenuTheme.TEXT)
	share = float(habitat.pantry) / Habitat.PANTRY_MAX
	_bar.queue_redraw()
	var full := habitat.pantry >= Habitat.PANTRY_MAX
	add_button.text = "Full" if full else "Add biomass"
	add_button.why = BuildingScreen.PAUSED if paused else "The pantry is full" if full \
		else "" if player.inventory.count(Habitat.FOOD) > 0 else "You carry no biomass"
	add_button.kind = PanelButton.Kind.PLAIN if sleep_button.visible else PanelButton.Kind.MAIN
	_refresh_upgrade(paused)


func _refresh_upgrade(paused: bool) -> void:
	var offer := habitat.upgrade_offer(player)
	_upgrade_section.visible = not offer.is_empty()
	if offer.is_empty():
		return
	var next := Buildings.upgrade_of(habitat.id)
	var title: String = offer.title
	var gain := ""
	if next.is_empty():
		var piece: Dictionary = Habitat.FURNITURE.bed_upgrade
		title = "Better bed"
		gain = "+%d comfort for everyone here" % piece.comfort
	else:
		var def := Buildings.def(next.to)
		var more: int = def.beds - habitat.beds()
		gain = "%d more %s" % [more, "bed" if more == 1 else "beds"]
		if def.get("furniture_slots", 0) > 0:
			gain += ", and room for a better bed"
	upgrade.button.text = "Add" if next.is_empty() else "Upgrade"
	upgrade.show_offer(title, gain, offer.cost, player, icons, offer.blocked)
	if paused:
		upgrade.button.why = BuildingScreen.PAUSED


func state_text() -> String:
	var names: PackedStringArray = []
	for s in habitat.residents:
		names.append(s.settler_name)
	match names.size():
		0:
			return "Nobody lives here yet, a settler needs %d biomass" % Colony.ARRIVAL_FOOD
		1:
			return "%s lives here" % names[0]
		2:
			return "%s and %s live here" % [names[0], names[1]]
	return "%d settlers live here" % names.size()


## "Sleep" when it shows, else "Add biomass" when it can be used, else Close.
func first_focus(_left_view: Variant) -> PanelButton:
	if sleep_button.visible:
		return sleep_button
	return add_button if add_button.why == "" else null


## Night turned into day under the panel, or the last tier was bought.
func focus_after(_gone: PanelButton) -> PanelButton:
	return first_focus(null)
