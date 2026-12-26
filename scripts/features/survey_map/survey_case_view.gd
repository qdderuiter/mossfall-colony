class_name SurveyCaseView
extends Node3D
## Draws the survey case of SurveyMap on the map until it is picked up, with its lamp blinking day and night.

const MODEL := "res://assets/models/props/survey_case.glb"
const BLINK_SECONDS := 1.6  # one bright phase and one dim phase
const BRIGHT_PART := 0.55  # share of a blink the lamp is bright
const DIM := 0.15  # lens and lamp in the dim phase, as a share of bright
const LENS_ENERGY := 2.6
const LIGHT_ENERGY := 1.6
const LIGHT_RANGE_M := 3.0
const LIGHT_COLOR := Color(0.25, 0.85, 1.0)

var world: World
var _case: Node3D
var _light: OmniLight3D
var _lens: StandardMaterial3D
var _clock := 0.0


func setup(p_world: World, p_terrain: TerrainView) -> void:
	world = p_world
	name = "SurveyCaseView"
	var cell := world.survey_map.cell
	if cell == Player.NO_CELL:
		return
	var px := world.center_of(cell)
	_case = ModelLoader.instance(MODEL)
	_case.position = Space.to_3d(px, p_terrain.height_at_px(px))
	add_child(_case)
	for mesh in ModelLoader.mesh_instances(_case):
		for i in mesh.mesh.get_surface_count():
			var mat := mesh.mesh.surface_get_material(i) as StandardMaterial3D
			if mat != null and mat.resource_name.begins_with("emit_"):
				_lens = mat.duplicate()
				_lens.emission_enabled = true
				mesh.set_surface_override_material(i, _lens)
	_light = OmniLight3D.new()
	_light.light_color = LIGHT_COLOR
	_light.omni_range = LIGHT_RANGE_M
	(_case.find_child("lamp_beacon", true, false) as Node3D).add_child(_light)
	world.survey_map.changed.connect(_refresh)
	_refresh()


## Whether the case is on screen (for tests).
func shows_case() -> bool:
	return _case != null and _case.visible


func _refresh() -> void:
	_case.visible = not world.survey_map.has_map()
	set_process(_case.visible)


func _process(delta: float) -> void:
	if _case == null:
		return
	_clock = fposmod(_clock + delta, BLINK_SECONDS)
	var level := 1.0 if _clock < BLINK_SECONDS * BRIGHT_PART else DIM
	_light.light_energy = LIGHT_ENERGY * level
	if _lens != null:
		_lens.emission_energy_multiplier = LENS_ENERGY * level
