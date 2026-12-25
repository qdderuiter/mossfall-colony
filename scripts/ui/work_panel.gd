class_name WorkPanel
extends GlassPanel
## The Work panel, opened from the pause menu's colony card: one row per settler (portrait, a job
## icon per row of Jobs.JOBS, what they are doing now; haulers also pick a route) and the
## "Let settlers choose" switch. Picking a job by hand turns the switch off. Closes with Esc;
## game time keeps running.

## This panel's row in the HUD: see PANEL_SHAPE in hud.gd.
const HUD_PANEL := {"name": "WorkPanel", "when": "start", "order": 1200, "closes_on": "p1_cancel"}
const WIDTH := 640.0
const PORTRAIT := Vector2(52, 52)
const ICON := Vector2(38, 38)
const ICON_REACH := 0.3  # half the icon's drawing size, as a share of the button
const ICON_LINE := 2.5
const NAME_WIDTH := 150.0
const LIST_HEIGHT := 360.0  # the settler rows scroll beyond this
const TITLE_SIZE := 22
const TEXT_SIZE := 15
const HEADING_SIZE := TEXT_SIZE + 2  # settler names and the auto switch
const JOB_NAME_SIZE := TEXT_SIZE - 1  # the job under a settler's name
const HINT_SIZE := TEXT_SIZE - 2  # the "Esc to close" line
const TEXT_SPACING := 1  # extra px between glyphs of body text
const HEADING_SPACING := 2  # extra px between glyphs of a settler's name
const HEADING_BOLD := 0.4  # embolden strength of a settler's name
const SELECTED_OUTLINE := 2.0  # px border round the current job's icon
const GAP := UiSpace.S
const PAD := UiSpace.L
const REFRESH := 0.25  # s between updates of what the settlers are doing

var world: World
var auto_box: CheckButton
var job_buttons := {}  # Settler -> {job id: Button}
var activity_labels := {}  # Settler -> Label
var route_boxes := {}  # hauler Settler -> [from OptionButton, to OptionButton]
var _box: VBoxContainer
var _shown := ""  # what the rows were built from
var _age := 0.0


func _init() -> void:
	theme = MenuTheme.make()
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size.x = WIDTH
	var margins := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margins.add_theme_constant_override("margin_" + side, PAD)
	add_child(margins)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", UiSpace.M)
	margins.add_child(_box)


func open(p_world: World) -> void:
	world = p_world
	visible = true
	_rebuild()


func close() -> void:
	visible = false


func _process(delta: float) -> void:
	super._process(delta)
	if not visible or world == null:
		return
	_age += delta
	if _age < REFRESH:
		return
	_age = 0.0
	refresh()


## Brings the panel up to date: rebuilds the rows when settlers, jobs or marks changed.
func refresh() -> void:
	if _state() != _shown:
		_rebuild()
		return
	for s: Settler in activity_labels:
		if is_instance_valid(s):
			activity_labels[s].text = s.activity_text()


func _state() -> String:
	var parts: PackedStringArray = [str(world.colony.auto_jobs), str(world.colony.grid_version)]
	for s in world.colony.settlers:
		parts.append("%d:%s" % [s.get_instance_id(), s.job_id])
	return "|".join(parts)


func _rebuild() -> void:
	_shown = _state()
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	job_buttons.clear()
	activity_labels.clear()
	route_boxes.clear()
	_box.add_child(MenuTheme.title_row("Work", TITLE_SIZE))
	auto_box = CheckButton.new()
	auto_box.text = "Let settlers choose"
	auto_box.focus_mode = Control.FOCUS_NONE  # Space must keep meaning "use"
	auto_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	auto_box.add_theme_font_size_override("font_size", HEADING_SIZE)
	auto_box.button_pressed = world.colony.auto_jobs
	auto_box.toggled.connect(_let_choose)
	_box.add_child(auto_box)
	if world.colony.settlers.is_empty():
		_box.add_child(MenuTheme.label("No settlers yet. Build a habitat and stock its pantry.", TEXT_SIZE, MenuTheme.DIM, TEXT_SPACING))
	else:
		var scroll := ScrollContainer.new()
		var rows := VBoxContainer.new()
		rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rows.add_theme_constant_override("separation", UiSpace.M)
		for s in world.colony.settlers:
			rows.add_child(_row(s))
		scroll.add_child(rows)
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_box.add_child(scroll)
		# Measured once in the tree, where the theme's real font sizes apply.
		scroll.custom_minimum_size.y = minf(rows.get_combined_minimum_size().y, LIST_HEIGHT)
	_box.add_child(MenuTheme.label(InputSetup.with_keys("{cancel} to close"), HINT_SIZE, MenuTheme.DIM, TEXT_SPACING))
	size = Vector2.ZERO  # shrink to the content
	position = ((get_viewport_rect().size - get_combined_minimum_size()) / 2.0).floor() if is_inside_tree() else Vector2.ZERO


func _row(s: Settler) -> Control:
	var column := VBoxContainer.new()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", GAP)
	column.add_child(row)
	var portrait := Control.new()
	portrait.custom_minimum_size = PORTRAIT
	portrait.clip_contents = true
	portrait.draw.connect(SettlerCard.draw_portrait.bind(portrait, s))
	row.add_child(portrait)
	var who := VBoxContainer.new()
	who.custom_minimum_size.x = NAME_WIDTH
	who.add_child(MenuTheme.label(s.settler_name, HEADING_SIZE, MenuTheme.SUN, HEADING_SPACING, HEADING_BOLD))
	who.add_child(MenuTheme.label(Jobs.JOBS[s.job_id].name, JOB_NAME_SIZE, Jobs.JOBS[s.job_id].color, TEXT_SPACING))
	row.add_child(who)
	job_buttons[s] = {}
	for id: String in Jobs.JOBS:
		var b := _job_button(s, id)
		job_buttons[s][id] = b
		row.add_child(b)
	var now := MenuTheme.label(s.activity_text(), TEXT_SIZE, MenuTheme.TEXT, TEXT_SPACING)
	now.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	now.clip_text = true
	activity_labels[s] = now
	row.add_child(now)
	if s.job_id == "hauler":
		var route := HBoxContainer.new()
		route.add_theme_constant_override("separation", GAP)
		var from := _route_box(s, false)
		var to := _route_box(s, true)
		route_boxes[s] = [from, to]
		for pair: Array in [["From", from], ["to", to]]:
			route.add_child(MenuTheme.label(pair[0], TEXT_SIZE, MenuTheme.DIM, TEXT_SPACING))
			route.add_child(pair[1])
		column.add_child(route)
	return column


## One job icon; the settler's current job is lit.
func _job_button(s: Settler, id: String) -> Button:
	var row: Dictionary = Jobs.JOBS[id]
	var b := Button.new()
	b.custom_minimum_size = ICON
	b.tooltip_text = row.name
	b.focus_mode = Control.FOCUS_NONE
	b.toggle_mode = true
	b.button_pressed = s.job_id == id
	b.draw.connect(func() -> void:
		var centre := b.size / 2.0
		var colour: Color = row.color if s.job_id == id else MenuTheme.DIM
		if s.job_id == id:
			b.draw_rect(Rect2(Vector2.ZERO, b.size), colour, false, SELECTED_OUTLINE)
		for line: Array in row.icon:
			var points := PackedVector2Array()
			for p: Vector2 in line:
				points.append(centre + p * b.size.x * ICON_REACH)
			b.draw_polyline(points, colour, ICON_LINE, true))
	b.pressed.connect(choose.bind(s, id))
	return b


## The "Let settlers choose" switch was used.
func _let_choose(on: bool) -> void:
	if world.requests != null:
		world.requests.ask(Requests.Act.AUTO_JOBS, [on])
		return
	world.colony.set_auto_jobs(on)
	world.colony.rebalance_if_needed()


## The player picks a job: the settlers stop choosing for themselves.
func choose(s: Settler, id: String) -> void:
	if world.requests != null:
		world.requests.ask(Requests.Act.JOB, [world.requests.settler_id(s), id])
		return
	world.colony.set_auto_jobs(false)
	s.set_job(id)
	refresh()


## A picker for one end of a haul: "Auto" or a storage (also a producer for "from") near home.
func _route_box(s: Settler, is_to: bool) -> OptionButton:
	var box := OptionButton.new()
	box.focus_mode = Control.FOCUS_NONE
	box.add_theme_font_size_override("font_size", TEXT_SIZE)
	box.add_item("any full machine" if not is_to else "best storage")
	var cells: Array[Vector2i] = [Settler.NO_CELL]
	var chosen := s.haul_to if is_to else s.haul_from
	for b: Building in world.buildings.values():
		if not s.can_haul_at(b, is_to):
			continue
		cells.append(b.cell)
		box.add_item("%s (%d, %d)" % [b.display_name(), b.cell.x - s.home.cell.x, b.cell.y - s.home.cell.y])
		if b.cell == chosen:
			box.select(box.item_count - 1)
	box.item_selected.connect(func(i: int) -> void: set_route_end(s, is_to, cells[i]))
	return box


func set_route_end(s: Settler, is_to: bool, cell: Vector2i) -> void:
	if world.requests != null:
		world.requests.ask(Requests.Act.ROUTE, [world.requests.settler_id(s), is_to, cell])
	else:
		s.set_route_end(is_to, cell)
