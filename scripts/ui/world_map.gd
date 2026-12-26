class_name WorldMap
extends Control
## Full world map overlay (#372) with up to 12 saved named pins & 6 icons (#373).
## Toggled with M, zooms 1x..4x, pans with drag or keys. Reuses Minimap's terrain texture.

signal pins_changed(pins: Array[Dictionary])
signal jump_requested(cell: Vector2i)

## This panel's row in the HUD: see PANEL_SHAPE in hud.gd.
const HUD_PANEL := {
	"name": "WorldMap", "when": "start", "order": 1500, "anchor": Control.PRESET_CENTER,
	"at": Vector2(-PANEL_SIZE.x * 0.5, -PANEL_SIZE.y * 0.5 + 32.0),
	"gets": {"minimap": "Minimap"}, "sends": {"pins_changed": "Minimap.set_pins"}, "first_player": "bind",
	"toggle": "toggle_world_map", "closes_on": "p1_cancel", "cancel_order": 700,  # after the settler card (800), before the recipe book (500)
}
const PANEL_SIZE := Vector2(912.0, 668.0)
const DEPOSIT_DOT := 2.0  # px radius of a marked deposit in Creative
const MAP_AREA := Vector2(600.0, 600.0)
const MAP_ORIGIN := Vector2(20.0, 50.0)
const SIDEBAR_ORIGIN := Vector2(636.0, 50.0)
const SIDEBAR_SIZE := Vector2(256.0, 600.0)
const ZOOM_MIN := 1.0
const ZOOM_MAX := 4.0
const ZOOM_STEP := 1.25
const PAN_KEY_SPEED := 380.0
const DRAG_THRESHOLD_PX := 6.0  # mouse motion below this counts as a click to jump the camera
const NAME_FONT := 11
const PIN_HIT_PX := 12.0  # click tolerance around a drawn pin marker
const MAX_PINS := SaveSystem.MAX_MAP_PINS
const MAX_NAME_LENGTH := SaveSystem.MAX_MAP_PIN_NAME

const WARN_COLOR := Color(1.0, 0.74, 0.40)

const PIN_ICONS: Array[Dictionary] = [
	{"id": "marker", "label": "Beacon", "glyph": "◆", "color": Color(0.36, 0.88, 1.0)},
	{"id": "ore", "label": "Ore", "glyph": "■", "color": Color(0.94, 0.70, 0.33)},
	{"id": "water", "label": "Water", "glyph": "●", "color": Color(0.30, 0.66, 1.0)},
	{"id": "home", "label": "Base", "glyph": "⌂", "color": Color(0.49, 0.88, 0.47)},
	{"id": "danger", "label": "Danger", "glyph": "▲", "color": Color(1.0, 0.42, 0.34)},
	{"id": "star", "label": "Landmark", "glyph": "★", "color": Color(1.0, 0.88, 0.40)},
]

var is_open := false
var world: World = null
var player: Player = null
var minimap: Minimap = null  # lends the map its terrain texture
var texture: ImageTexture = null
var zoom := 1.0
var pan_offset := Vector2.ZERO  # in unscaled map-area pixels from center
var pins: Array[Dictionary] = []  # [{"cell": Vector2i, "name": String, "icon": String, "color": Color}]
var selected_pin := -1

var _new_pin_icon: String = "marker"
var _dragging := false
var _press_pos := Vector2.ZERO
var _press_moved := false
var _last_mouse := Vector2.ZERO
var _status_notice := ""
var _storage_redraw_timer := 0.0

var _sidebar: PanelContainer = null
var _pin_header: Label = null
var _pin_hint: Label = null
var _pin_list: VBoxContainer = null
var _icon_buttons: Array[Button] = []
var _name_edit: LineEdit = null
var _rename_btn: Button = null
var _delete_btn: Button = null
var _close_btn: PanelButton = null


static func icon_def(icon_id: String) -> Dictionary:
	for def: Dictionary in PIN_ICONS:
		if str(def.get("id", "")) == icon_id:
			return def
	return PIN_ICONS[0]


static func icon_color(icon_id: String) -> Color:
	var def := icon_def(icon_id)
	return def.get("color", Minimap.DEFAULT_PIN_COLOR) as Color


static func icon_ids() -> Array[String]:
	var ids: Array[String] = []
	for def: Dictionary in PIN_ICONS:
		ids.append(str(def.get("id", "marker")))
	return ids


func _init() -> void:
	visible = false
	custom_minimum_size = PANEL_SIZE
	size = PANEL_SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = MenuTheme.make_dialog()
	_build_frame()
	_build_sidebar()


## The glass behind the map drawing, and the title on it.
func _build_frame() -> void:
	var glass := GlassPanel.new()
	glass.name = "Glass"
	glass.size = PANEL_SIZE
	glass.show_behind_parent = true  # this control draws the map on the glass
	glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(glass)
	var title := MenuTheme.title_row("World map", MenuTheme.DIALOG_TITLE_SIZE)
	title.name = "Title"
	title.position = Vector2(MAP_ORIGIN.x, UiSpace.S)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(title)


func _build_sidebar() -> void:
	_sidebar = PanelContainer.new()
	_sidebar.name = "PinSidebar"
	_sidebar.position = SIDEBAR_ORIGIN
	_sidebar.size = SIDEBAR_SIZE
	_sidebar.add_theme_stylebox_override("panel", MenuTheme.flat_box(MenuTheme.BLOCK, UiSpace.RADIUS_PANEL, UiSpace.S, UiSpace.S))
	add_child(_sidebar)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", UiSpace.S)
	_sidebar.add_child(vbox)

	_pin_header = Label.new()
	_pin_header.add_theme_font_size_override("font_size", 15)
	_pin_header.add_theme_color_override("font_color", MenuTheme.TEXT)
	vbox.add_child(_pin_header)

	_pin_hint = Label.new()
	_pin_hint.add_theme_font_size_override("font_size", 11)
	_pin_hint.add_theme_color_override("font_color", MenuTheme.DIM)
	vbox.add_child(_pin_hint)

	_pin_list = VBoxContainer.new()
	_pin_list.name = "PinList"
	_pin_list.add_theme_constant_override("separation", UiSpace.TIGHT)
	_pin_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(_pin_list)

	var sep := HSeparator.new()
	vbox.add_child(sep)

	var icon_lbl := Label.new()
	icon_lbl.text = "Icon"
	icon_lbl.add_theme_font_size_override("font_size", 11)
	icon_lbl.add_theme_color_override("font_color", MenuTheme.DIM)
	vbox.add_child(icon_lbl)

	var icon_row := HBoxContainer.new()
	icon_row.add_theme_constant_override("separation", UiSpace.TIGHT)
	vbox.add_child(icon_row)
	_icon_buttons.clear()
	for def: Dictionary in PIN_ICONS:
		var id: String = str(def.get("id", "marker"))
		var btn := Button.new()
		btn.text = str(def.get("glyph", "◆"))
		btn.tooltip_text = str(def.get("label", id))
		btn.custom_minimum_size = Vector2(34.0, 28.0)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.toggle_mode = true
		var col: Color = def.get("color", Minimap.DEFAULT_PIN_COLOR) as Color
		btn.add_theme_color_override("font_color", col)
		btn.pressed.connect(func() -> void: _on_icon_picked(id))
		icon_row.add_child(btn)
		_icon_buttons.append(btn)

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", UiSpace.TIGHT)
	vbox.add_child(name_row)

	_name_edit = LineEdit.new()
	_name_edit.name = "PinNameEdit"
	_name_edit.placeholder_text = "Pin name"
	_name_edit.max_length = MAX_NAME_LENGTH
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_edit.focus_entered.connect(func() -> void: GameSession.typing = true)
	_name_edit.focus_exited.connect(func() -> void: GameSession.typing = false)
	_name_edit.text_submitted.connect(func(_text: String) -> void: _apply_rename())
	name_row.add_child(_name_edit)

	_rename_btn = Button.new()
	_rename_btn.text = "Rename"
	_rename_btn.custom_minimum_size = Vector2(64.0, 28.0)
	_rename_btn.pressed.connect(_apply_rename)
	name_row.add_child(_rename_btn)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", UiSpace.S)
	vbox.add_child(foot)

	_delete_btn = Button.new()
	_delete_btn.text = "Delete pin"
	_delete_btn.custom_minimum_size = Vector2(0.0, 28.0)
	_delete_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_delete_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_delete_btn.pressed.connect(func() -> void:
		if selected_pin >= 0:
			remove_pin(selected_pin)
	)
	foot.add_child(_delete_btn)

	_close_btn = PanelButton.new("Close")
	_close_btn.chosen.connect(close)
	foot.add_child(_close_btn)

	_refresh_sidebar()


## Remembers whose map `toggle` opens.
func bind(p_world: World, p_player: Player) -> void:
	world = p_world
	player = p_player


func open(p_world: World, p_player: Player, p_tex: ImageTexture = null) -> void:
	world = p_world
	player = p_player
	if p_tex != null:
		texture = p_tex
	elif texture == null and world != null and world.gen != null:
		var img := Minimap.build_image(world.gen.regions, world.gen.grid)
		if img != null and not img.is_empty():
			texture = ImageTexture.create_from_image(img)
	is_open = true
	visible = true
	GameSession.map_open = true
	_status_notice = ""
	_clamp_pan()
	_refresh_sidebar()
	queue_redraw()


func close() -> void:
	is_open = false
	visible = false
	_dragging = false
	# Releasing focus clears the lock through focus_exited. Another field (the dev chat) may own the lock now.
	if _name_edit != null and _name_edit.has_focus():
		_name_edit.release_focus()
		GameSession.typing = false
	GameSession.map_open = false


func _exit_tree() -> void:
	if is_open:
		GameSession.map_open = false
	if _name_edit != null and _name_edit.has_focus():
		GameSession.typing = false


func toggle() -> void:
	if is_open:
		close()
	elif player != null and world != null and not world.survey_map.has_map():
		player.message.emit(SurveyMap.NO_MAP_TEXT)
	elif player != null:
		open(world, player, minimap.texture)


func set_zoom(z: float) -> void:
	zoom = clampf(z, ZOOM_MIN, ZOOM_MAX)
	_clamp_pan()
	queue_redraw()


func pan_by(delta_px: Vector2) -> void:
	pan_offset += delta_px
	_clamp_pan()
	queue_redraw()


func pin_count() -> int:
	return pins.size()


## Adds a new named pin with one of the 6 icon ids. Returns false if MAX_PINS is reached.
func add_pin(cell: Vector2i, pin_name: String = "", icon_id: String = "") -> bool:
	if pins.size() >= MAX_PINS:
		_status_notice = "Pin limit reached (%d/%d)" % [MAX_PINS, MAX_PINS]
		_refresh_sidebar()
		queue_redraw()
		return false
	var chosen_icon := icon_id if not icon_id.is_empty() else _new_pin_icon
	if not chosen_icon in SaveSystem.MAP_PIN_ICONS:
		chosen_icon = SaveSystem.MAP_PIN_ICONS[0]
	var clean_name := pin_name.strip_edges().left(MAX_NAME_LENGTH)
	if clean_name.is_empty():
		clean_name = "Pin %d" % (pins.size() + 1)
	var clamped_cell := Vector2i(
		clampi(cell.x, 0, _grid() - 1),
		clampi(cell.y, 0, _grid() - 1)
	)
	pins.append({
		"cell": clamped_cell,
		"name": clean_name,
		"icon": chosen_icon,
		"color": icon_color(chosen_icon),
	})
	selected_pin = pins.size() - 1
	_status_notice = ""
	_emit_pins_changed()
	return true


## Renames an existing pin. Returns false if index is invalid or name is blank.
func rename_pin(index: int, new_name: String) -> bool:
	if index < 0 or index >= pins.size():
		return false
	var clean_name := new_name.strip_edges().left(MAX_NAME_LENGTH)
	if clean_name.is_empty():
		return false
	pins[index]["name"] = clean_name
	_emit_pins_changed()
	return true


## Updates a pin's icon to one of the 6 valid icons.
func set_pin_icon(index: int, icon_id: String) -> bool:
	if index < 0 or index >= pins.size():
		return false
	if not icon_id in SaveSystem.MAP_PIN_ICONS:
		return false
	pins[index]["icon"] = icon_id
	pins[index]["color"] = icon_color(icon_id)
	_emit_pins_changed()
	return true


## Cycles the pin's icon through the 6 available icons.
func cycle_pin_icon(index: int) -> bool:
	if index < 0 or index >= pins.size():
		return false
	var cur_icon: String = str(pins[index].get("icon", SaveSystem.MAP_PIN_ICONS[0]))
	var idx: int = SaveSystem.MAP_PIN_ICONS.find(cur_icon)
	var next_icon: String = SaveSystem.MAP_PIN_ICONS[(idx + 1) % SaveSystem.MAP_PIN_ICONS.size()]
	return set_pin_icon(index, next_icon)


## Deletes the pin at `index`.
func remove_pin(index: int) -> bool:
	if index < 0 or index >= pins.size():
		return false
	pins.remove_at(index)
	if pins.is_empty():
		selected_pin = -1
	elif selected_pin >= pins.size():
		selected_pin = pins.size() - 1
	_status_notice = ""
	_emit_pins_changed()
	return true


func select_pin(index: int) -> void:
	if index < -1 or index >= pins.size():
		return
	selected_pin = index
	_refresh_sidebar()
	queue_redraw()


## Returns JSON-safe pin entries for SaveSystem.
func pins_to_save() -> Array[Dictionary]:
	return SaveSystem.normalize_map_pins(pins)


## Loads saved pins backward-compatibly (missing/invalid data clears pins).
func load_pins(raw: Variant) -> void:
	pins.clear()
	var normalized := SaveSystem.normalize_map_pins(raw)
	for entry: Dictionary in normalized:
		var cell_arr: Array = entry.get("cell", [0, 0])
		var icon_id: String = str(entry.get("icon", SaveSystem.MAP_PIN_ICONS[0]))
		var pin_name: String = str(entry.get("name", "Pin"))
		pins.append({
			"cell": Vector2i(int(cell_arr[0]), int(cell_arr[1])),
			"name": pin_name,
			"icon": icon_id,
			"color": icon_color(icon_id),
		})
	selected_pin = 0 if not pins.is_empty() else -1
	_status_notice = ""
	_emit_pins_changed()


func _emit_pins_changed() -> void:
	_refresh_sidebar()
	queue_redraw()
	pins_changed.emit(pins)


func _on_icon_picked(icon_id: String) -> void:
	_new_pin_icon = icon_id
	if selected_pin >= 0 and selected_pin < pins.size():
		set_pin_icon(selected_pin, icon_id)
	else:
		_refresh_sidebar()


func _apply_rename() -> void:
	if selected_pin < 0 or selected_pin >= pins.size() or _name_edit == null:
		return
	rename_pin(selected_pin, _name_edit.text)
	if _name_edit.has_focus():
		_name_edit.release_focus()


func _refresh_sidebar() -> void:
	if _pin_header == null:
		return
	_pin_header.text = "Pins (%d/%d)" % [pins.size(), MAX_PINS]
	if not _status_notice.is_empty():
		_pin_hint.text = _status_notice
		_pin_hint.add_theme_color_override("font_color", WARN_COLOR)
	elif pins.size() >= MAX_PINS:
		_pin_hint.text = "Limit reached · delete one to add"
		_pin_hint.add_theme_color_override("font_color", WARN_COLOR)
	else:
		_pin_hint.text = "Right-click map to add pin"
		_pin_hint.add_theme_color_override("font_color", MenuTheme.DIM)

	for child: Node in _pin_list.get_children():
		child.queue_free()

	for i in pins.size():
		var pin: Dictionary = pins[i]
		var icon_id: String = str(pin.get("icon", "marker"))
		var def := icon_def(icon_id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", UiSpace.TIGHT)
		_pin_list.add_child(row)

		var idx := i
		var icon_btn := Button.new()
		icon_btn.text = str(def.get("glyph", "◆"))
		icon_btn.tooltip_text = "%s (click to cycle)" % str(def.get("label", icon_id))
		icon_btn.custom_minimum_size = Vector2(28.0, 26.0)
		var col: Color = def.get("color", Minimap.DEFAULT_PIN_COLOR) as Color
		icon_btn.add_theme_color_override("font_color", col)
		icon_btn.pressed.connect(func() -> void: cycle_pin_icon(idx))
		row.add_child(icon_btn)

		var name_btn := Button.new()
		name_btn.text = str(pin.get("name", "Pin %d" % (i + 1)))
		name_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		name_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_btn.custom_minimum_size = Vector2(0.0, 26.0)
		name_btn.clip_text = true
		if i == selected_pin:
			name_btn.add_theme_color_override("font_color", col)
		name_btn.pressed.connect(func() -> void:
			select_pin(idx)
			var p_cell: Vector2i = pins[idx].cell as Vector2i
			centre_view_on_cell(p_cell)
			jump_to_cell(p_cell)
		)
		row.add_child(name_btn)

		var del_btn := Button.new()
		del_btn.text = "×"
		del_btn.tooltip_text = "Delete pin"
		del_btn.custom_minimum_size = Vector2(26.0, 26.0)
		del_btn.pressed.connect(func() -> void: remove_pin(idx))
		row.add_child(del_btn)

	var active_icon := _new_pin_icon
	var has_sel := selected_pin >= 0 and selected_pin < pins.size()
	if has_sel:
		active_icon = str(pins[selected_pin].get("icon", "marker"))
	for i in _icon_buttons.size():
		var id: String = str(PIN_ICONS[i].get("id", "marker"))
		_icon_buttons[i].button_pressed = (id == active_icon)

	if _name_edit != null and not _name_edit.has_focus():
		_name_edit.text = str(pins[selected_pin].get("name", "")) if has_sel else ""
		_name_edit.editable = has_sel
	if _rename_btn != null:
		_rename_btn.disabled = not has_sel
	if _delete_btn != null:
		_delete_btn.disabled = not has_sel


func _clamp_pan() -> void:
	var max_x := maxf(0.0, (MAP_AREA.x * zoom - MAP_AREA.x) * 0.5)
	var max_y := maxf(0.0, (MAP_AREA.y * zoom - MAP_AREA.y) * 0.5)
	pan_offset.x = clampf(pan_offset.x, -max_x, max_x)
	pan_offset.y = clampf(pan_offset.y, -max_y, max_y)


func _map_draw_rect() -> Rect2:
	var scaled := MAP_AREA * zoom
	var center := MAP_ORIGIN + MAP_AREA * 0.5 + pan_offset
	return Rect2(center - scaled * 0.5, scaled)


## Cells a side of the shown world's grid.
func _grid() -> int:
	return world.gen.grid if world != null and world.gen != null else WorldGen.BASE_GRID


## Converts a map cell to local pixel coordinates inside this control.
func cell_to_map(cell: Vector2i) -> Vector2:
	var dr := _map_draw_rect()
	var u := clampf((float(cell.x) + 0.5) / float(_grid()), 0.0, 1.0)
	var v := clampf((float(cell.y) + 0.5) / float(_grid()), 0.0, 1.0)
	return dr.position + Vector2(u * dr.size.x, v * dr.size.y)


## Converts a local pixel coordinate inside the map area to a WorldGen cell.
func local_to_cell(local_pos: Vector2) -> Vector2i:
	var dr := _map_draw_rect()
	var u := clampf((local_pos.x - dr.position.x) / maxf(dr.size.x, 1.0), 0.0, 0.9999)
	var v := clampf((local_pos.y - dr.position.y) / maxf(dr.size.y, 1.0), 0.0, 0.9999)
	return Vector2i(int(u * _grid()), int(v * _grid()))


## Returns the index of the closest pin within PIN_HIT_PX of `local_pos`, or -1.
func pick_pin_at(local_pos: Vector2) -> int:
	var best_idx := -1
	var best_dist := PIN_HIT_PX
	for i in pins.size():
		var pin: Dictionary = pins[i]
		if not pin.has("cell"):
			continue
		var d := cell_to_map(pin.cell as Vector2i).distance_to(local_pos)
		if d <= best_dist:
			best_dist = d
			best_idx = i
	return best_idx


## Pans the zoomed map view so `cell` sits near the centre of the map area.
func centre_view_on_cell(cell: Vector2i) -> void:
	var u := clampf((float(cell.x) + 0.5) / float(_grid()), 0.0, 1.0)
	var v := clampf((float(cell.y) + 0.5) / float(_grid()), 0.0, 1.0)
	pan_offset = (Vector2(0.5, 0.5) - Vector2(u, v)) * (MAP_AREA * zoom)
	_clamp_pan()
	queue_redraw()


## Centres the active CameraRig on `cell` and emits `jump_requested`.
func jump_to_cell(cell: Vector2i) -> void:
	if world == null:
		return
	var clamped := Vector2i(
		clampi(cell.x, 0, _grid() - 1),
		clampi(cell.y, 0, _grid() - 1)
	)
	var cam := get_viewport().get_camera_3d() as CameraRig if is_inside_tree() else null
	if cam != null:
		cam.centre_on(world.center_of(clamped), true)
	Sfx.trigger("ui_click")
	jump_requested.emit(clamped)


func _gui_input(event: InputEvent) -> void:
	if not is_open:
		return
	var map_rect := Rect2(MAP_ORIGIN, MAP_AREA)
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed and map_rect.has_point(mb.position):
			set_zoom(zoom * ZOOM_STEP)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed and map_rect.has_point(mb.position):
			set_zoom(zoom / ZOOM_STEP)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and map_rect.has_point(mb.position):
				if _name_edit != null and _name_edit.has_focus():
					_name_edit.release_focus()
				_dragging = true
				_press_pos = mb.position
				_press_moved = false
				_last_mouse = mb.position
				accept_event()
			elif not mb.pressed:
				var was_click := _dragging and not _press_moved
				_dragging = false
				if was_click and map_rect.has_point(mb.position):
					var hit_pin := pick_pin_at(mb.position)
					if hit_pin >= 0:
						select_pin(hit_pin)
						jump_to_cell(pins[hit_pin].cell as Vector2i)
					else:
						jump_to_cell(local_to_cell(mb.position))
				accept_event()
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed and map_rect.has_point(mb.position):
			add_pin(local_to_cell(mb.position))
			accept_event()
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		if not _press_moved and mm.position.distance_to(_press_pos) >= DRAG_THRESHOLD_PX:
			_press_moved = true
		pan_by(mm.position - _last_mouse)
		_last_mouse = mm.position
		accept_event()


func _process(delta: float) -> void:
	if not is_open:
		return
	if world != null:
		_storage_redraw_timer += delta
		if _storage_redraw_timer >= 0.25:
			_storage_redraw_timer = 0.0
			queue_redraw()
	if GameSession.typing:
		return
	var move := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		move.x += 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		move.x -= 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		move.y += 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		move.y -= 1.0
	if not move.is_zero_approx():
		pan_by(move.normalized() * PAN_KEY_SPEED * delta)


func _draw_pin_icon(pt: Vector2, icon_id: String, p_col: Color, selected: bool) -> void:
	var r := 7.5 if selected else 6.0
	if selected:
		draw_circle(pt, r + 3.5, Color(1.0, 1.0, 1.0, 0.35))
	var outline := Minimap.PLAYER_RING
	match icon_id:
		"ore":
			var sq := Rect2(pt - Vector2(r * 0.85, r * 0.85), Vector2(r * 1.7, r * 1.7))
			draw_rect(sq, p_col, true)
			draw_rect(sq, outline, false, 1.3)
		"water":
			draw_circle(pt, r, p_col)
			draw_arc(pt, r, 0.0, TAU, 16, outline, 1.3)
		"home":
			var house := PackedVector2Array([
				pt + Vector2(0, -r),
				pt + Vector2(r, -r * 0.1),
				pt + Vector2(r * 0.72, -r * 0.1),
				pt + Vector2(r * 0.72, r * 0.9),
				pt + Vector2(-r * 0.72, r * 0.9),
				pt + Vector2(-r * 0.72, -r * 0.1),
				pt + Vector2(-r, -r * 0.1),
			])
			draw_colored_polygon(house, p_col)
			house.append(house[0])
			draw_polyline(house, outline, 1.2)
		"danger":
			var tri := PackedVector2Array([
				pt + Vector2(0, -r),
				pt + Vector2(r, r * 0.85),
				pt + Vector2(-r, r * 0.85),
			])
			draw_colored_polygon(tri, p_col)
			tri.append(tri[0])
			draw_polyline(tri, outline, 1.2)
		"star":
			var pts := PackedVector2Array()
			for k in 8:
				var ang := -PI * 0.5 + float(k) * PI * 0.25
				var rad := r * 1.1 if k % 2 == 0 else r * 0.45
				pts.append(pt + Vector2(cos(ang) * rad, sin(ang) * rad))
			draw_colored_polygon(pts, p_col)
			pts.append(pts[0])
			draw_polyline(pts, outline, 1.2)
		_:
			var diamond := PackedVector2Array([
				pt + Vector2(0, -r),
				pt + Vector2(r, 0),
				pt + Vector2(0, r),
				pt + Vector2(-r, 0),
			])
			draw_colored_polygon(diamond, p_col)
			diamond.append(diamond[0])
			draw_polyline(diamond, outline, 1.2)


## `text` beside the map mark at `at`, with a shadow so it reads on any ground.
func _draw_place_name(at: Vector2, text: String) -> void:
	var font := ThemeDB.fallback_font
	var baseline := at + Vector2(10.0, 4.0)
	draw_string(font, baseline + Vector2.ONE, text, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_FONT, Color(0, 0, 0, 0.85))
	draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_FONT, MenuTheme.TEXT)


## {cell, text} of every building a player named (beacons always are), beacons first so their names win the room.
func named_places() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if world != null:
		for b: Building in world.buildings.values():
			if b == null or b.given_name() == "":
				continue
			var entry := {"cell": b.cell, "text": b.given_name()}
			if b is Beacon:
				out.push_front(entry)
			else:
				out.append(entry)
	return out


## Returns counts of storage fullness badges shown on the world map (used by tests).
func storage_marker_counts() -> Dictionary:
	var full := 0
	var nearly_full := 0
	if world != null:
		for b: Building in world.buildings.values():
			if b == null or not b.is_storage():
				continue
			var st := b.status_state()
			if st == Building.State.STORAGE_FULL:
				full += 1
			elif st == Building.State.STORAGE_NEARLY_FULL:
				nearly_full += 1
	return {"storage_full": full, "storage_nearly_full": nearly_full}


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var status := "Zoom %.1fx  ·  Scroll zoom  ·  Drag / WASD pan  ·  Right-click pin" % zoom
	draw_string(font, Vector2(140.0, 31.0), status, HORIZONTAL_ALIGNMENT_RIGHT, PANEL_SIZE.x - 160.0, 12, MenuTheme.DIM)

	var clip := Rect2(MAP_ORIGIN, MAP_AREA)
	draw_set_transform(Vector2.ZERO)
	draw_rect(clip, Color(0.03, 0.06, 0.10, 1.0), true)

	var dr := _map_draw_rect()
	if texture != null:
		# Sample only the visible sub-region of the texture so zoomed views stay cleanly clipped.
		var vis := clip.intersection(dr)
		if vis.has_area():
			var src_x := (vis.position.x - dr.position.x) / dr.size.x * float(texture.get_width())
			var src_y := (vis.position.y - dr.position.y) / dr.size.y * float(texture.get_height())
			var src_w := vis.size.x / dr.size.x * float(texture.get_width())
			var src_h := vis.size.y / dr.size.y * float(texture.get_height())
			draw_texture_rect_region(texture, vis, Rect2(src_x, src_y, src_w, src_h))

	if world != null:
		var full_pts: Array[Vector2] = []
		var near_pts: Array[Vector2] = []
		for b: Building in world.buildings.values():
			if b == null:
				continue
			var pt := cell_to_map(b.cell)
			if not clip.has_point(pt):
				continue
			if b.id == "crash_pod":
				draw_rect(Rect2(pt - Vector2(4.0, 4.0), Vector2(8.0, 8.0)), Minimap.PLAYER_RING, true)
				draw_rect(Rect2(pt - Vector2(2.8, 2.8), Vector2(5.6, 5.6)), Minimap.POD_COLOR, true)
			else:
				draw_rect(Rect2(pt - Vector2(2.2, 2.2), Vector2(4.4, 4.4)), Minimap.BUILDING_COLOR, true)
				if b.is_storage():
					var st := b.status_state()
					if st == Building.State.STORAGE_FULL:
						full_pts.append(pt)
					elif st == Building.State.STORAGE_NEARLY_FULL:
						near_pts.append(pt)
		for pt: Vector2 in near_pts:
			Minimap.draw_storage_badge(self, pt, Building.State.STORAGE_NEARLY_FULL, 4.8)
		for pt: Vector2 in full_pts:
			Minimap.draw_storage_badge(self, pt, Building.State.STORAGE_FULL, 5.2)
		for cell: Vector2i in world.poi.mapped_cells():
			var site := cell_to_map(cell)
			if clip.has_point(site):
				Minimap.draw_site_marker(self, site, world.poi.is_opened(cell), 5.0)
		for cell: Vector2i in world.vents.mapped_cells():
			var vent := cell_to_map(cell)
			if clip.has_point(vent):
				Minimap.draw_vent_pin(self, vent, 5.0)
		for cell: Vector2i in world.sky_drops.drops:
			var fallen := cell_to_map(cell)
			if clip.has_point(fallen):
				Minimap.draw_sky_marker(self, fallen, world.sky_drops.drops[cell].kind, 7.0)

	# Creative only: what "Reveal map" (CreativePanel) and the scanner have marked.
	if world != null and GameRules.is_creative(GameSession.rules):
		for cell: Vector2i in DepositList.marked_cells(world):
			var mark := cell_to_map(cell)
			if clip.has_point(mark):
				draw_circle(mark, DEPOSIT_DOT, Items.ITEMS[Items.DEPOSITS[world.prospected[cell]].item].color)

	var drawn_names: Array[Rect2] = []
	for place in named_places():
		var at := cell_to_map(place.cell)
		var box := Rect2(at + Vector2(10.0, -7.0), font.get_string_size(place.text, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_FONT))
		# Names that would cover each other are left out; zooming in makes room for them.
		if clip.has_point(at) and not TagLayout.blocked(box, drawn_names, [] as Array[Rect2]):
			drawn_names.append(box)
			_draw_place_name(at, place.text)

	for i in pins.size():
		var pin: Dictionary = pins[i]
		if not pin.has("cell"):
			continue
		var pt := cell_to_map(pin.cell as Vector2i)
		if not clip.has_point(pt):
			continue
		var icon_id: String = str(pin.get("icon", "marker"))
		var p_col: Color = pin.get("color", icon_color(icon_id)) as Color
		_draw_pin_icon(pt, icon_id, p_col, i == selected_pin)
		var label_text: String = str(pin.get("name", ""))
		if not label_text.is_empty():
			_draw_place_name(pt, label_text)

	if player != null and world != null:
		var p_pt := cell_to_map(world.cell_of(player.global_position))
		if clip.has_point(p_pt):
			draw_circle(p_pt, 5.5, Minimap.PLAYER_RING)
			draw_circle(p_pt, 3.8, Minimap.PLAYER_COLOR)

	draw_rect(clip, Color(MenuTheme.DIM, 0.6), false, 1.5)
