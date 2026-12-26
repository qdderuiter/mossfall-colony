class_name BeaconPage
extends BuildingPage
## The page of a beacon's panel: a row for every other beacon with its distance, its price in power cells and a Travel
## button, under the cells the player carries.

const COST_ICON := 24.0
const ONLY_ONE := "Build another beacon to travel between them."

var beacon: Beacon
var carried_label := line(DETAIL, MenuTheme.DIM)
var only_label := MenuTheme.label(ONLY_ONE, DETAIL, MenuTheme.DIM, 0, 0.3)
var travel_buttons: Array[PanelButton] = []  # one for each row ever shown; only the first `destinations` show
var _rows: Array[Dictionary] = []  # {row, name, detail, cost} of the same rows
var _list: VBoxContainer
var _cell_icons: Array[TextureRect] = []


func _init(p_screen: BeaconScreen) -> void:
	super(p_screen)
	beacon = p_screen.beacon
	_list = add_section()
	var head := MenuTheme.stack(HBoxContainer.new(), UiSpace.S)
	var heading := line(HEADING)
	heading.text = "Travel to"
	carried_label.size_flags_horizontal = SIZE_SHRINK_END
	carried_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	head.add_child(heading)
	head.add_child(carried_label)
	head.add_child(_cell_icon())
	_list.add_child(head)
	only_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_list.add_child(only_label)


func _cell_icon() -> TextureRect:
	var out := MenuTheme.picture(COST_ICON)
	out.size_flags_vertical = SIZE_SHRINK_CENTER
	_cell_icons.append(out)
	return out


func _add_destination() -> void:
	var at := _rows.size()
	var row := MenuTheme.stack(HBoxContainer.new(), UiSpace.M)
	var texts := MenuTheme.stack(VBoxContainer.new(), 0)
	texts.size_flags_horizontal = SIZE_EXPAND_FILL
	var name_line := line(HEADING)
	var detail := line(DETAIL, MenuTheme.DIM)
	texts.add_child(name_line)
	texts.add_child(detail)
	var cost := line(HEADING)
	cost.size_flags_horizontal = SIZE_SHRINK_END
	cost.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	var button := bind(PanelButton.new("Travel"), _travel.bind(at))
	button.size_flags_vertical = SIZE_SHRINK_CENTER
	for part: Control in [texts, cost, _cell_icon(), button]:
		row.add_child(part)
	_list.add_child(row)
	_rows.append({"row": row, "name": name_line, "detail": detail, "cost": cost})
	travel_buttons.append(button)


func _travel(at: int) -> void:
	(screen as BeaconScreen).travel(beacon.destinations()[at])


func refresh() -> void:
	var paused := GameClock.is_paused()
	var others := beacon.destinations()
	while _rows.size() < others.size():
		_add_destination()
	only_label.visible = others.is_empty()
	carried_label.text = "You have %d" % player.inventory.count(BeaconTravel.FUEL)
	for icon in _cell_icons:
		icon.texture = icons.icon_for(BeaconTravel.FUEL)
	for i in _rows.size():
		var parts := _rows[i]
		parts.row.visible = i < others.size()
		if not parts.row.visible:
			continue
		var to := others[i]
		var why := player.travel.why(player, beacon, to)
		parts.name.text = to.beacon_name
		parts.detail.text = "%d tiles away" % BeaconTravel.distance(beacon, to)
		if not to.world.power.is_linked(to):
			parts.detail.text += " · " + BeaconTravel.NO_POWER
		parts.cost.text = str(BeaconTravel.cost(beacon, to))
		travel_buttons[i].why = BuildingScreen.PAUSED if paused else why


func footer() -> Array[PanelButton]:
	var out := super()
	out.append(bind(PanelButton.new("Rename", PanelButton.Kind.QUIET), player.open_name_editor.bind(beacon)))
	return out


func state_text() -> String:
	var recharging := player.travel.recharging_text()
	return recharging if recharging != "" else "You are here"


func state_color() -> Color:
	return MenuTheme.SUN if player.travel.cooldown_left > 0.0 else MenuTheme.DIM


## The first beacon you can travel to, so that use twice travels, else Close.
func first_focus(_left_view: Variant) -> PanelButton:
	for button in travel_buttons:
		if button.is_visible_in_tree() and button.why == "":
			return button
	return null


## A beacon was removed from under the focus.
func focus_after(_gone: PanelButton) -> PanelButton:
	return first_focus(null)
