class_name PodContents
extends GridContainer
## What stands over the crash pod while a player is near (#1179): every item in it with its count. A count that goes up
## jumps, so a drone's delivery is seen to arrive.

const NEAR_CELLS := 4  # the gap between a player and the pod at which it shows
const COLUMNS := 8
const ICON := 28.0
const POP_SCALE := 1.3
const POP_SECONDS := 0.35

var _drawn := {}  # item id -> count
var _pairs := {}  # item id -> HBoxContainer
var _fresh := true  # the next contents are shown as they are, without a jump
var _pod: Building


func _init() -> void:
	columns = COLUMNS
	visible = false
	mouse_filter = MOUSE_FILTER_IGNORE
	add_theme_constant_override("h_separation", UiSpace.M)
	add_theme_constant_override("v_separation", UiSpace.TIGHT)


## The pod of `world` when one of `players` is near it and none has it open or is placing something, else null.
func pod_to_show(players: Array[Player]) -> Building:
	if players.is_empty() or players[0].world == null:
		return null
	var world := players[0].world
	if not is_instance_valid(_pod) or _pod.world != world or world.building_at(_pod.cell) != _pod:
		_pod = world.find_building("crash_pod")
		_fresh = true
	if _pod == null:
		return null
	var near := false
	for p in players:
		if p.screen != null or p.build_state == Player.BuildState.PLACING:
			return null
		var here: Array[Vector2i] = [world.cell_of(p.global_position)]
		near = near or Logistics.cell_gap(here, _pod.cells()) <= NEAR_CELLS
	return _pod if near else null


## Draws what `storage` holds; nothing when it is empty.
func show_items(storage: Inventory, icons: ModelIcons) -> void:
	var counts := {}
	for stack in storage.stacks():
		if stack != null:
			counts[stack.id] = int(counts.get(stack.id, 0)) + int(stack.count)
	visible = not counts.is_empty()
	var was_fresh := _fresh
	_fresh = false
	if counts == _drawn and not was_fresh:
		return
	var before := _drawn
	_drawn = counts
	for old in get_children():
		remove_child(old)
		old.queue_free()
	_pairs.clear()
	columns = clampi(counts.size(), 1, COLUMNS)
	for item: String in counts:
		var pair := MenuTheme.stack(HBoxContainer.new(), UiSpace.TIGHT)
		var picture := MenuTheme.picture(ICON)
		picture.texture = icons.icon_for(item)
		var count := MachineTag.outlined_text()
		count.text = str(counts[item])
		pair.add_child(picture)
		pair.add_child(count)
		add_child(pair)
		_pairs[item] = pair
		if not was_fresh and int(counts[item]) > int(before.get(item, 0)):
			_pop(pair)


## Hides it; what arrives unseen does not jump later.
func put_away() -> void:
	visible = false
	_fresh = true


## The pair of `item`, null when the pod holds none.
func pair_of(item: String) -> Control:
	return _pairs.get(item)


## The offset transform, because a container puts a child's `scale` back to 1 when it sorts.
func _pop(pair: Control) -> void:
	pair.offset_transform_enabled = true
	pair.offset_transform_pivot_ratio = Vector2(0.5, 0.5)
	pair.offset_transform_scale = Vector2.ONE * POP_SCALE
	pair.modulate = MenuTheme.SUN
	var tween := pair.create_tween().set_parallel()
	tween.tween_property(pair, "offset_transform_scale", Vector2.ONE, POP_SECONDS)
	tween.tween_property(pair, "modulate", Color.WHITE, POP_SECONDS)
