class_name TradeDialog
extends GlassPanel
## The trade ship's offers, one row each with give and receive icons (#199). Player's open TradeScreen holds the
## highlighted offer, so keys, mouse and co-op all drive the same panel.

const HUD_PANEL := {
	"name": "TradeDialog", "when": "goals", "order": 2200, "gets": {"icons": "ModelIcons"},
	"each_player": "add_player", "first_player": "bind",
}
const WIDTH := 520.0  # at least; a longer row widens the panel
const GAP := UiSpace.S
const ICON := Vector2(34, 34)
const TEXT_SIZE := 16
const HINT_SIZE := 15
const SUBHEADING_SIZE := 13  # like the chapter titles in the colony log
const RULE_ALPHA := 0.35  # of the lines beside the subheading
const SELECTED_BORDER := 2
const ROW_FILL := Color(0.14, 0.17, 0.26)
const UNAVAILABLE := Color(0.7, 0.7, 0.7, 0.7)  # fades the icons and text of a deal you can't make

var players: Array[Player] = []
var world: World
var icons: ModelIcons
var rows: Array[Button] = []  # one per offer, in Trade.offers() order
var close_button: PanelButton
var _box := VBoxContainer.new()
var _shown := ""  # what the rows were built from


func _ready() -> void:
	theme = MenuTheme.make_dialog()
	visible = false
	custom_minimum_size.x = WIDTH
	_box.add_theme_constant_override("separation", UiSpace.M)
	add_child(_box)


func add_player(p: Player) -> void:
	players.append(p)


func bind(p_world: World, _p_player: Player) -> void:
	world = p_world


## The local player reading the offers, null when nobody is.
func _reader() -> Player:
	for p in players:
		if is_instance_valid(p) and p.trade_open and not p.remote:
			return p
	return null


func _process(delta: float) -> void:
	super(delta)
	var player := _reader()
	visible = player != null
	if player == null:
		_shown = ""
		return
	var offers := world.trade.offers()
	var state := "%d:%d:%s:%s" % [(player.screen as TradeScreen).index, GameClock.day_number(), str(player.inventory.to_save()),
		str(world.trade.to_save())]
	if state != _shown:
		_shown = state
		_rebuild(player, offers)
	size = Vector2(WIDTH, 0.0)
	position = (get_viewport_rect().size - size) * 0.5


func _rebuild(player: Player, offers: Array[Dictionary]) -> void:
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	rows.clear()
	_box.add_child(MenuTheme.title_row("Trade ship", MenuTheme.DIALOG_TITLE_SIZE))
	for i in offers.size():
		var block := VBoxContainer.new()
		block.add_theme_constant_override("separation", UiSpace.S)
		if offers[i].has("ship_only"):
			block.add_child(_subheading("EXCLUSIVE"))
		block.add_child(_row(player, offers[i], i))
		_box.add_child(block)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", GAP)
	var hint := MenuTheme.label(InputSetup.with_keys("{use}: accept"), HINT_SIZE, MenuTheme.DIM)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(hint)
	close_button = PanelButton.new("Close")  # it takes no focus, so Space keeps meaning "use"
	close_button.chosen.connect(_close)
	foot.add_child(close_button)
	_box.add_child(foot)


func _close() -> void:
	var player := _reader()
	if player != null:  # or closed in this same frame
		player.screen.close()


## Centred text between two lines, above the offer it names.
func _subheading(text: String) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", GAP)
	line.add_child(_rule())
	line.add_child(MenuTheme.label(text, SUBHEADING_SIZE, MenuTheme.TEAL, 2, 0.3))
	line.add_child(_rule())
	return line


func _rule() -> HSeparator:
	var rule := HSeparator.new()
	rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := StyleBoxLine.new()
	style.color = Color(MenuTheme.TEAL, RULE_ALPHA)
	style.grow_begin = 0.0  # 1 by default, which sticks out past the rows
	style.grow_end = 0.0
	rule.add_theme_stylebox_override("separator", style)
	return rule


## A PanelContainer, so the row and with it the panel grow with their text; a bare button on top takes the click.
func _row(player: Player, offer: Dictionary, index: int) -> Control:
	var screen := player.screen as TradeScreen  # null when the rows are built with the offers closed
	var row := PanelContainer.new()
	row.add_theme_stylebox_override("panel", _row_style(screen != null and index == screen.index))
	var lines := VBoxContainer.new()
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", GAP)
	_add_amounts(line, offer.give)
	line.add_child(MenuTheme.label("→", TEXT_SIZE))
	if offer.has("upgrade"):
		line.add_child(MenuTheme.label(Trade.UPGRADES[offer.upgrade], TEXT_SIZE, MenuTheme.SUN))
	else:
		_add_amounts(line, offer["get"])
	lines.add_child(line)
	var why := world.trade.refusal(offer, player.inventory)
	if why != "":
		line.modulate = UNAVAILABLE  # the reason below stays at full strength
		lines.add_child(MenuTheme.label(why, HINT_SIZE, MenuTheme.DIM))
	row.add_child(lines)
	var button := Button.new()
	button.flat = true
	button.focus_mode = Control.FOCUS_NONE  # Space must keep meaning "use"
	button.pressed.connect(func() -> void:
		var open := player.screen as TradeScreen  # read on the click: the offers may have been opened again since
		if open == null:  # or closed in this same frame
			return
		open.index = index
		open.accept_offer(index)
		_shown = ""
	)
	rows.append(button)
	row.add_child(button)
	return row


func _row_style(selected: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = ROW_FILL
	style.set_corner_radius_all(UiSpace.RADIUS_CONTROL)
	style.set_content_margin_all(GAP)
	style.border_color = MenuTheme.SUN
	style.set_border_width_all(SELECTED_BORDER if selected else 0)
	return style


func _add_amounts(line: HBoxContainer, amounts: Dictionary) -> void:
	for item: String in amounts:
		var icon := TextureRect.new()
		icon.texture = icons.icon_for(item)
		icon.custom_minimum_size = ICON
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(icon)
		line.add_child(MenuTheme.label("%d %s" % [int(amounts[item]), Items.item_name(item)], TEXT_SIZE))
