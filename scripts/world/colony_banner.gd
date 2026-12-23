class_name ColonyBanner
extends Node3D
## The colony's flag on a pole beside the crash pod (#245), built in code. It follows the emblem and colours the
## player picks.

const BANNER_OFFSET_PX := Vector2(88.0, 26.0)  # beside the crash pod, clear of its hull (#245)
const BANNER_POLE_H := 2.35  # height (m) of the colony banner pole
const BANNER_POLE_R := 0.045  # radius (m) of the banner pole
const BANNER_CLOTH_SIZE := Vector2(0.76, 1.12)  # width x height (m) of the hanging banner cloth
const BANNER_BASE_COLOR := Color(0.16, 0.19, 0.23)
const BANNER_METAL_COLOR := Color(0.58, 0.62, 0.66)

var _world: World
var _cloth_mat: StandardMaterial3D


func setup(world: World, terrain: TerrainView, pod: Building) -> void:
	_world = world
	name = "ColonyBanner"
	world.colony_identity_changed.connect(_refresh)
	var base_mesh := CylinderMesh.new()
	base_mesh.top_radius = 0.22
	base_mesh.bottom_radius = 0.28
	base_mesh.height = 0.14
	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = BANNER_BASE_COLOR
	base_mat.roughness = 0.72
	var base := MeshInstance3D.new()
	base.mesh = base_mesh
	base.material_override = base_mat
	base.position = Vector3(0.0, 0.07, 0.0)
	add_child(base)

	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = BANNER_POLE_R * 0.85
	pole_mesh.bottom_radius = BANNER_POLE_R
	pole_mesh.height = BANNER_POLE_H
	var metal_mat := StandardMaterial3D.new()
	metal_mat.albedo_color = BANNER_METAL_COLOR
	metal_mat.metallic = 0.65
	metal_mat.roughness = 0.35
	var pole := MeshInstance3D.new()
	pole.mesh = pole_mesh
	pole.material_override = metal_mat
	pole.position = Vector3(0.0, BANNER_POLE_H * 0.5, 0.0)
	add_child(pole)

	var bar_mesh := CylinderMesh.new()
	bar_mesh.top_radius = BANNER_POLE_R * 0.65
	bar_mesh.bottom_radius = BANNER_POLE_R * 0.65
	bar_mesh.height = BANNER_CLOTH_SIZE.x + 0.18
	var bar := MeshInstance3D.new()
	bar.mesh = bar_mesh
	bar.material_override = metal_mat
	bar.position = Vector3(0.0, BANNER_POLE_H - 0.12, 0.0)
	bar.rotation.z = PI * 0.5
	add_child(bar)

	var finial_mesh := SphereMesh.new()
	finial_mesh.radius = BANNER_POLE_R * 1.5
	finial_mesh.height = BANNER_POLE_R * 3.0
	var finial := MeshInstance3D.new()
	finial.mesh = finial_mesh
	finial.material_override = metal_mat
	finial.position = Vector3(0.0, BANNER_POLE_H + BANNER_POLE_R, 0.0)
	add_child(finial)

	var cloth_mesh := QuadMesh.new()
	cloth_mesh.size = BANNER_CLOTH_SIZE
	var cloth_mat := StandardMaterial3D.new()
	cloth_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	cloth_mat.roughness = 0.82
	var flag_tex := ColonyIdentity.make_flag_texture(world.colony_emblem, world.colony_palette)
	cloth_mat.albedo_texture = flag_tex
	cloth_mat.emission_enabled = true
	cloth_mat.emission_texture = flag_tex
	cloth_mat.emission_energy_multiplier = 0.35
	var cloth := MeshInstance3D.new()
	cloth.name = "FlagCloth"
	cloth.mesh = cloth_mesh
	cloth.material_override = cloth_mat
	cloth.position = Vector3(0.0, BANNER_POLE_H - 0.12 - BANNER_CLOTH_SIZE.y * 0.5, 0.06)
	add_child(cloth)

	var pos_px := pod.global_position + BANNER_OFFSET_PX
	var ground_y := terrain.height_at_px(pos_px)
	position = Space.to_3d(pos_px, ground_y)
	_cloth_mat = cloth_mat


func _refresh() -> void:
	var flag_tex := ColonyIdentity.make_flag_texture(_world.colony_emblem, _world.colony_palette)
	_cloth_mat.albedo_texture = flag_tex
	_cloth_mat.emission_texture = flag_tex
