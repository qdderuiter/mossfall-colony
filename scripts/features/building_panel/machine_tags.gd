class_name MachineTags
extends Control
## One MachineTag per local player, over the machine they face with free hands or have open. The HUD owns it and lays
## its name tags around `rects()`.

const GAP_M := 0.5  # metres between the tag and the lamp over the machine

var _tags: Array[MachineTag] = []


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_FULL_RECT)


## The machine `p` faces with free hands or has open, null when there is none.
static func machine_of(p: Player) -> Machine:
	if p.panel_building != null:
		return p.panel_building as Machine
	if p.world == null or p.screen != null or p.build_state != Player.BuildState.NONE or p.rover.is_driving():
		return null
	return p.world.building_at(p.target_cell) as Machine


func update(cam: Camera3D, players: Array[Player], icons: ModelIcons) -> void:
	while _tags.size() < players.size():
		var tag := MachineTag.new()
		add_child(tag)
		_tags.append(tag)
	for i in _tags.size():
		var tag := _tags[i]
		var m := machine_of(players[i]) if i < players.size() else null
		tag.visible = m != null and cam != null
		if not tag.visible:
			continue
		var top := StatusLamps.badge_row(m.id, m.rot).height as float + StatusLamps.LAMP_SIZE_M * 0.5 + GAP_M
		var anchor := Space.to_3d(m.global_position, m.world.terrain_view.height_at_px(m.global_position) + top)
		tag.visible = not cam.is_position_behind(anchor)
		if not tag.visible:
			continue
		tag.show_machine(m, players[i], icons, players[i].panel_building == m)
		tag.size = tag.get_combined_minimum_size()
		tag.position = (cam.unproject_position(anchor) - Vector2(tag.size.x * 0.5, tag.size.y)) \
			.clamp(Vector2.ZERO, (get_viewport_rect().size - tag.size).max(Vector2.ZERO))


func tag(player: int) -> MachineTag:
	return _tags[player] if player < _tags.size() and _tags[player].visible else null


## The screen space the shown tags take.
func rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for t in _tags:
		if t.visible:
			out.append(t.get_rect())
	return out
