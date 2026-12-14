class_name WorkPanel
extends GlassPanel
## The Work panel, opened from the pause menu's colony card: one row per settler (portrait, a job
## icon per row of Jobs.JOBS, what they are doing now; haulers also pick a route), the
## "Let settlers choose" switch and the deposits prospectors have marked. Picking a job by hand
## turns the switch off. Closes with Esc; game time keeps running.

const WIDTH := 640.0
const PORTRAIT := Vector2(52, 52)
const ICON := Vector2(38, 38)
const ICON_REACH := 0.3  # half the icon's drawing size, as a share of the button
const ICON_LINE := 2.5
const NAME_WIDTH := 150.0
const LIST_HEIGHT := 360.0  # the settler rows scroll beyond this
const TITLE_SIZE := 22
const TEXT_SIZE := 15
const GAP := 8
const PAD := 20
const REFRESH := 0.25  # s between updates of what the settlers are doing
const MARKS_SHOWN := 4  # newest prospected deposits listed
const ROUTE_REACH := 20  # cells from home a route end may lie, inside the settlers' path grid
const DIRECTIONS: Array[String] = ["east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east"]

var world: World
var auto_box: CheckButton
var job_buttons := {}  # Settler -> {job id: Button}
var activity_labels := {}  # Settler -> Label
var route_boxes := {}  # hauler Settler -> [from OptionButton, to OptionButton]
var mark_labels: Array[Label] = []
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
	_box.add_theme_constant_override("separation", GAP)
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


## "Iron ore, 23 cells north-east": a marked deposit seen from the crash pod.
func mark_text(p_world: World, cell: Vector2i) -> String:
	var pod := p_world.find_building("crash_pod")
	var offset := Vector2(cell - (p_world.gen.spawn_cell if pod == null else pod.cell))
	# angle() is 0 to the east and grows clockwise on screen; one eighth turn per name
	var direction := DIRECTIONS[posmod(roundi(offset.angle() / (TAU / DIRECTIONS.size())), DIRECTIONS.size())]
	return "%s, %d cells %s" % [Items.deposit_name(p_world.prospected[cell]), roundi(offset.length()), direction]


## The marked deposits that are still in the ground, newest first.
func marked_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c: Vector2i in world.prospected:
		if not world.deposit_at(c).is_empty():
			out.push_front(c)
	return out


func _state() -> String:
	var parts: PackedStringArray = [str(world.colony.auto_jobs), str(marked_cells().size()), str(world.colony.grid_version)]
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
	mark_labels.clear()
	_box.add_child(MenuTheme.title_row("Work", TITLE_SIZE))
	auto_box = CheckButton.new()
	auto_box.text = "Let settlers choose"
	auto_box.focus_mode = Control.FOCUS_NONE  # Space must keep meaning "use"
	auto_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	auto_box.add_theme_font_size_override("font_size", TEXT_SIZE + 2)
	auto_box.button_pressed = world.colony.auto_jobs
	auto_box.toggled.connect(func(on: bool) -> void:
		world.colony.set_auto_jobs(on)
		world.colony.rebalance_if_needed())
	_box.add_child(auto_box)
	if world.colony.settlers.is_empty():
		_box.add_child(MenuTheme.label("No settlers yet. Build a habitat and stock its pantry.", TEXT_SIZE, MenuTheme.DIM, 1))
	else:
		var scroll := ScrollContainer.new()
		var rows := VBoxContainer.new()
		rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rows.add_theme_constant_override("separation", GAP)
		for s in world.colony.settlers:
			rows.add_child(_row(s))
		scroll.add_child(rows)
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_box.add_child(scroll)
		# Measured once in the tree, where the theme's real font sizes apply.
		scroll.custom_minimum_size.y = minf(rows.get_combined_minimum_size().y, LIST_HEIGHT)
	_add_marks()
	_box.add_child(MenuTheme.label("Esc to close", TEXT_SIZE - 2, MenuTheme.DIM, 1))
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
	who.add_child(MenuTheme.label(s.settler_name, TEXT_SIZE + 2, MenuTheme.SUN, 2, 0.4))
	who.add_child(MenuTheme.label(Jobs.JOBS[s.job_id].name, TEXT_SIZE - 1, Jobs.JOBS[s.job_id].color, 1))
	row.add_child(who)
	job_buttons[s] = {}
	for id: String in Jobs.JOBS:
		var b := _job_button(s, id)
		job_buttons[s][id] = b
		row.add_child(b)
	var now := MenuTheme.label(s.activity_text(), TEXT_SIZE, MenuTheme.TEXT, 1)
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
			route.add_child(MenuTheme.label(pair[0], TEXT_SIZE, MenuTheme.DIM, 1))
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
			b.draw_rect(Rect2(Vector2.ZERO, b.size), colour, false, 2.0)
		for line: Array in row.icon:
			var points := PackedVector2Array()
			for p: Vector2 in line:
				points.append(centre + p * b.size.x * ICON_REACH)
			b.draw_polyline(points, colour, ICON_LINE, true))
	b.pressed.connect(choose.bind(s, id))
	return b


## The player picks a job: the settlers stop choosing for themselves.
func choose(s: Settler, id: String) -> void:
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
		var gap := maxi(absi(b.cell.x - s.home.cell.x), absi(b.cell.y - s.home.cell.y))
		if gap > ROUTE_REACH or not (b.is_storage() or (not is_to and b.has_output())):
			continue
		cells.append(b.cell)
		box.add_item("%s (%d, %d)" % [b.display_name(), b.cell.x - s.home.cell.x, b.cell.y - s.home.cell.y])
		if b.cell == chosen:
			box.select(box.item_count - 1)
	box.item_selected.connect(func(i: int) -> void: set_route_end(s, is_to, cells[i]))
	return box


func set_route_end(s: Settler, is_to: bool, cell: Vector2i) -> void:
	s.release_haul()
	if is_to:
		s.haul_to = cell
	else:
		s.haul_from = cell
	s.job_wait = 0.0


func _add_marks() -> void:
	var cells := marked_cells()
	if cells.is_empty():
		return
	_box.add_child(MenuTheme.label("Prospected deposits (%d)" % cells.size(), TEXT_SIZE + 2, MenuTheme.TEAL, 2))
	for c in cells.slice(0, MARKS_SHOWN):
		var line := MenuTheme.label(mark_text(world, c), TEXT_SIZE, MenuTheme.TEXT, 1)
		mark_labels.append(line)
		_box.add_child(line)
