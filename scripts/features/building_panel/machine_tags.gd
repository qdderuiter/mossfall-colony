class_name MachineTags
extends Control
## One MachineTag per local player, over the machine, drill, drone hub, crate, silo, crash pod, garden plot, home, beacon, burner or rover
## they face with free hands or have open, or over their buddy bot, and the crash pod's contents while a player is near it. The HUD owns it and lays
## its name tags around `rects()`.

const GAP_M := 0.5  # metres between the tag and the lamp over the machine
const BUDDY_TAG_M := StopgapViews.BUDDY_ALT_M + StopgapViews.BUDDY_R_M + GAP_M  # over the hovering bot

var pod_contents := PodContents.new()
var _tags: Array[MachineTag] = []


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_FULL_RECT)
	add_child(pod_contents)


## Does `b` have a tag and a panel of its own, which say what a name tag and a prompt would?
static func has_panel(b: Building) -> bool:
	return b is Machine or b is Drill or b is DroneHub or b is GardenPlot or b is Habitat or b is Beacon or b is BurnerGen or b is Rover or StorageScreen.opens(b)


## The building with a panel that `p` faces with free hands or has open, null when there is none.
static func building_of(p: Player) -> Building:
	var b := p.panel_building
	if b == null:
		if p.world == null or p.screen != null or p.build_state != Player.BuildState.NONE or p.rover.is_driving():
			return null
		b = p.world.building_at(p.target_cell)
	return b if has_panel(b) else null


## `bottlenecks`: the bottleneck view is on, so a full output is marked as StatusLamps marks it.
func update(cam: Camera3D, players: Array[Player], icons: ModelIcons, bottlenecks := false) -> void:
	while _tags.size() < players.size():
		var tag := MachineTag.new()
		add_child(tag)
		_tags.append(tag)
	for i in _tags.size():
		var tag := _tags[i]
		var m := building_of(players[i]) if i < players.size() else null
		var bot := _faced_bot(players[i]) if m == null and i < players.size() else null
		tag.visible = (m != null or bot != null) and cam != null
		if not tag.visible:
			continue
		tag.building = m
		if bot != null:
			_show_bot(tag, bot, cam)
			continue
		tag.mark_full(false)
		var top := _tag_height(m)
		var warning: String = m.call("warning_sign") if m.has_method("warning_sign") else ""
		if bottlenecks and m is DroneHub:
			warning = (m as DroneHub).bottleneck_sign()
		if warning != "":
			top = StatusLamps.sign_base(m.id, m.rot)  # no lamp under it, so the sign stands where the others do
		var anchor := _anchor(m, top)
		tag.visible = not cam.is_position_behind(anchor)
		if not tag.visible:
			continue
		if m is Machine or m is Drill:
			tag.show_producer(m, players[i], icons, players[i].panel_building == m)
			tag.mark_full(bottlenecks and StatusLamps.output_blocked(m, warning))
		elif m is DroneHub or m is Habitat:
			tag.show_sign(warning, icons, players[i].panel_building == m)
		elif m is GardenPlot:
			tag.show_garden(m as GardenPlot, players[i], players[i].panel_building == m)
		elif m is BurnerGen:
			tag.show_burner(m as BurnerGen, icons, players[i].panel_building == m)
		else:
			tag.show_open(players[i].panel_building == m)
		_stand(tag, cam.unproject_position(anchor))
	_update_pod_contents(cam, players, icons)


## The buddy bot `p` could use now, null when there is none.
static func _faced_bot(p: Player) -> BuddyBot:
	if p.world == null or p.screen != null or p.build_state != Player.BuildState.NONE or p.rover.is_driving() \
			or p.is_sitting() or p.fishing.state != Fishing.State.IDLE:
		return null
	return p.buddy if p.faces_buddy() else null


## Only the use key with what it does.
func _show_bot(tag: MachineTag, bot: BuddyBot, cam: Camera3D) -> void:
	var px := bot.global_position
	var anchor := Space.to_3d(px, bot.world.terrain_view.height_at_px(px) + BUDDY_TAG_M)
	tag.visible = not cam.is_position_behind(anchor)
	tag.mark_full(false)
	tag.show_open(false)
	_stand(tag, cam.unproject_position(anchor))


## Over the pod, above any tag it has there.
func _update_pod_contents(cam: Camera3D, players: Array[Player], icons: ModelIcons) -> void:
	var pod := pod_contents.pod_to_show(players) if cam != null else null
	if pod == null:
		pod_contents.put_away()
		return
	var anchor := _anchor(pod, _tag_height(pod))
	if cam.is_position_behind(anchor):
		pod_contents.put_away()
		return
	pod_contents.show_items(pod.storage, icons)
	var foot := cam.unproject_position(anchor)
	for t in _tags:
		if t.visible and t.building == pod:
			foot.y = minf(foot.y, t.position.y - UiSpace.S)
	_stand(pod_contents, foot)


static func _tag_height(b: Building) -> float:
	return StatusLamps.badge_row(b.id, b.rot).height as float + StatusLamps.LAMP_SIZE_M * 0.5 + GAP_M


static func _anchor(b: Building, top: float) -> Vector3:
	return Space.to_3d(b.global_position, b.world.terrain_view.height_at_px(b.global_position) + top)


## Puts the bottom middle of `part` on `foot`, kept on screen.
func _stand(part: Control, foot: Vector2) -> void:
	part.size = part.get_combined_minimum_size()
	part.position = (foot - Vector2(part.size.x * 0.5, part.size.y)) \
		.clamp(Vector2.ZERO, (get_viewport_rect().size - part.size).max(Vector2.ZERO))


## The buildings whose tag is up, so the warning signs in the world leave those to their tag.
func buildings() -> Array[Building]:
	var out: Array[Building] = []
	for t in _tags:
		if t.visible and t.building != null:  # the bot's has none
			out.append(t.building)
	return out


func tag(player: int) -> MachineTag:
	return _tags[player] if player < _tags.size() and _tags[player].visible else null


## The screen space the shown tags take.
func rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for t in _tags:
		if t.visible:
			out.append(t.get_rect())
	if pod_contents.visible:
		out.append(pod_contents.get_rect())
	return out
