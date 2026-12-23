class_name FaunaView
extends Node3D
## Draws the animals of Fauna: one rigged model each, playing the clip of its state, with a glow that
## follows day and night like the lamps do.

const EMIT_PREFIX := "emit_"
const DAY_GLOW := 0.6  # share of the exported emission in full daylight
const NIGHT_GLOW := 1.6  # the same at night
const FOG_GLOW_BOOST := 1.5  # extra share in full fog, like BuildingView gives lamps
const CLIP_BLEND := 0.3  # seconds
const TURN_RATE := 6.0  # exponential yaw response per second
## Logic px per second the gait clips cover at speed 1, to keep hooves planted (hart_motion.py GAITS).
const CLIP_SPEED := {"walk": 58.0, "gallop": 218.0}

var world: World
var terrain: TerrainView
var _nodes: Array[Dictionary] = []  # per animal: {model, anim, glows}


func setup(p_world: World, p_terrain: TerrainView) -> void:
	world = p_world
	terrain = p_terrain
	name = "FaunaView"
	for a in world.fauna.animals:
		_add(a)
	_sync(0.0)


## The model drawn for animal number `i`.
func model_of(i: int) -> Node3D:
	return _nodes[i].model


## The clip animal number `i` is playing.
func clip_of(i: int) -> String:
	return (_nodes[i].anim as AnimationPlayer).assigned_animation


## Emission strength of animal number `i`'s glowing parts, as a share of the exported one.
func glow_of(i: int) -> float:
	var g: Dictionary = _nodes[i].glows[0]
	return (g.mat as StandardMaterial3D).emission_energy_multiplier / float(g.base)


func _add(a: Fauna.Animal) -> void:
	var model := ModelLoader.instance(Fauna.SPECIES[a.species].model)
	add_child(model)
	var anim := ModelLoader.find_animation_player(model)
	for clip in anim.get_animation_list():
		anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	var glows: Array[Dictionary] = []
	for mi in ModelLoader.mesh_instances(model):
		for i in mi.mesh.get_surface_count():
			var sm := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if sm != null and sm.resource_name.begins_with(EMIT_PREFIX):
				var copy := sm.duplicate() as StandardMaterial3D
				mi.set_surface_override_material(i, copy)
				glows.append({"mat": copy, "base": copy.emission_energy_multiplier})
	var facing := world.fauna.facing_of(a)
	model.rotation.y = atan2(facing.x, facing.y)
	_nodes.append({"model": model, "anim": anim, "glows": glows})


func _process(delta: float) -> void:
	_sync(delta)


func _sync(delta: float) -> void:
	var glow := lerpf(NIGHT_GLOW, DAY_GLOW, GameClock.daylight()) * (1.0 + FOG_GLOW_BOOST * Weather.intensity_now("fog"))
	for i in mini(_nodes.size(), world.fauna.animals.size()):
		var a := world.fauna.animals[i]
		var model: Node3D = _nodes[i].model
		var anim: AnimationPlayer = _nodes[i].anim
		var px := world.fauna.position_of(a)
		model.position = Space.to_3d(px, terrain.height_at_px(px))
		var facing := world.fauna.facing_of(a)
		if not GameClock.is_paused():
			model.rotation.y = lerp_angle(model.rotation.y, atan2(facing.x, facing.y), 1.0 - exp(-TURN_RATE * delta))
		var clip := a.clip()
		if anim.assigned_animation != clip:
			anim.play(clip, CLIP_BLEND)
		var rate := 1.0
		if CLIP_SPEED.has(a.state):
			rate = float(Fauna.SPECIES[a.species][a.state + "_speed"]) / float(CLIP_SPEED[a.state])
		anim.speed_scale = rate * GameClock.speed()
		for g: Dictionary in _nodes[i].glows:
			(g.mat as StandardMaterial3D).emission_energy_multiplier = float(g.base) * glow
