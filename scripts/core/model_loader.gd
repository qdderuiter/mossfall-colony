class_name ModelLoader
## Instances the glTF models from assets/models and applies the per-material fixes the exporter
## cannot express in glTF: leaf-card alpha cut-out and the colonist colour slots.

## Colonist recolour slots: material name prefix -> colour (visor is the same for everyone).
const VISOR_COLOR := Color(0.35, 0.8, 0.95)
const TINT_PREFIX := "tint_"
## The exported visor is a perfect mirror that reflects the empty sky and turns black, so the
## tinted copy becomes a soft glass: mostly diffuse blue, a little reflection, a faint glow.
const VISOR_METALLIC := 0.2  # fraction of mirror left, the rest is the blue albedo
const VISOR_ROUGHNESS := 0.18  # soft highlight instead of a razor-sharp mirror
const VISOR_SPECULAR := 0.7  # strong glass-like highlight
const VISOR_GLOW := 0.4  # emission strength in the visor colour, keeps it blue in shade and at dusk


## Loads a model scene and returns its root with foliage materials fixed.
static func instance(path: String) -> Node3D:
	var scene := load(path) as PackedScene
	if scene == null:
		push_error("missing model " + path)
		return Node3D.new()
	var root := scene.instantiate() as Node3D
	fix_foliage(root)
	return root


## Leaf cards need alpha cut-out, both sides, and shadows that follow the leaf shape.
static func fix_foliage(n: Node) -> void:
	for mi in mesh_instances(n):
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if m != null and m.resource_name.begins_with("foliage"):
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				m.alpha_scissor_threshold = 0.5
				m.cull_mode = BaseMaterial3D.CULL_DISABLED
				m.vertex_color_use_as_albedo = true
				m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
				m.roughness = 0.75
				m.albedo_color = Color(1.0, 1.05, 0.95)
				m.backlight_enabled = true
				m.backlight = Color(0.25, 0.4, 0.15)


## Multiplies the grey base colour of each recolour slot by the preset's colours. Materials are
## duplicated first so two colonists never share a tint.
static func tint_colonist(n: Node, suit: Color, accent: Color) -> void:
	var slots := {"tint_suit": suit, "tint_visor": VISOR_COLOR, "tint_accent": accent}
	for mi in mesh_instances(n):
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if m == null or not m.resource_name.begins_with(TINT_PREFIX):
				continue
			for k: String in slots:
				if m.resource_name.begins_with(k):
					var copy := m.duplicate() as StandardMaterial3D
					copy.albedo_color = m.albedo_color * (slots[k] as Color)
					if k == "tint_visor":
						copy.metallic = VISOR_METALLIC
						copy.roughness = VISOR_ROUGHNESS
						copy.metallic_specular = VISOR_SPECULAR
						copy.emission_enabled = true
						copy.emission = VISOR_COLOR
						copy.emission_energy_multiplier = VISOR_GLOW
					mi.set_surface_override_material(i, copy)


static func mesh_instances(n: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		out.append(n as MeshInstance3D)
	for c in n.get_children():
		out.append_array(mesh_instances(c))
	return out


static func find_animation_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n as AnimationPlayer
	for c in n.get_children():
		var r := find_animation_player(c)
		if r != null:
			return r
	return null


static func find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n as Skeleton3D
	for c in n.get_children():
		var r := find_skeleton(c)
		if r != null:
			return r
	return null
