class_name DrillPage
extends BuildingPage
## The page of a drill's panel: its deposit and the ore waiting, then its upgrade.

const NOTHING_READY := "Nothing to take yet"
const FASTEST := "The fastest drill"

var drill: Drill
var take_button := PanelButton.new("Take")
var upgrade := UpgradeBlock.new()
var deposit_pile: MachinePage.Pile
var ore_pile: MachinePage.Pile
var _flow := MenuTheme.stack(HBoxContainer.new(), UiSpace.M)
var _arrow := FlowArrow.new()


func _init(p_screen: DrillScreen) -> void:
	super(p_screen)
	drill = p_screen.drill
	var goods := add_section()
	goods.add_child(_flow)
	goods.add_child(bind(take_button, DrillScreen.take.bind(player, drill)))
	add_section().add_child(upgrade)
	bind(upgrade.button, p_screen.press_key.bind("prev"))


func refresh() -> void:
	if deposit_pile == null:  # `icons` is set after the page is made
		_build_flow()
	var mult: float = WorldGen.PURITY[drill.purity()].mult
	deposit_pile.show_count("%s, %sx speed" % [drill.purity(), str(mult).trim_suffix(".0")])
	ore_pile.show_count("%d / %d ready" % [drill.storage.count(drill.item_id()), Drill.CAPACITY])
	_arrow.ratio = drill.progress_ratio()
	var paused := BuildingScreen.PAUSED if GameClock.is_paused() else ""
	take_button.why = paused if paused != "" else "" if drill.has_output() else NOTHING_READY
	take_button.kind = PanelButton.Kind.MAIN
	_refresh_upgrade(paused)


func _build_flow() -> void:
	deposit_pile = MachinePage.Pile.new(drill.item_id(), MachinePage.ONE_ICON, icons, true)
	deposit_pile.show_name(Items.deposit_name(drill.deposit_type))
	ore_pile = MachinePage.Pile.new(drill.item_id(), MachinePage.ONE_ICON, icons, true)
	for part: Control in [deposit_pile, _arrow, ore_pile]:
		if part != _arrow:
			part.size_flags_horizontal = SIZE_EXPAND_FILL
		_flow.add_child(part)


func _refresh_upgrade(paused: String) -> void:
	var offer := drill.upgrade_offer(player)
	if offer.is_empty():
		upgrade.show_last(drill.display_name(), FASTEST)
		return
	var rate: float = Buildings.def(Buildings.upgrade_of(drill.id).to).rate / Buildings.def("drill").rate
	var gain := "Mines twice as fast as a Drill" if is_equal_approx(rate, 2.0) \
		else "Mines %d%% faster than a Drill" % roundi((rate - 1.0) * 100.0)
	upgrade.show_offer(offer.title, gain, offer.cost, player, icons)
	if paused != "":
		upgrade.button.why = paused


func state_text() -> String:
	if drill.link_text() != "":
		return drill.link_text()
	if drill.is_full():
		return "Full, take the ore"
	if drill.lacks_power():
		return "No power"
	var parts: PackedStringArray = ["Drilling"]
	for extra: String in [drill.tended_text(), drill.bonus_text()]:
		if extra != "":
			parts.append(extra)
	return ", ".join(parts)


func state_color() -> Color:
	return MenuTheme.SUN if drill.is_full() or drill.lacks_power() else MenuTheme.TEAL


func first_focus(_left_view: Variant) -> PanelButton:
	return take_button if take_button.why == "" else null


## The upgrade button goes with the last tier.
func focus_after(_gone: PanelButton) -> PanelButton:
	return first_focus(null)
