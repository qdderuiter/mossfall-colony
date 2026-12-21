class_name ModelLoader
## Instances the glTF models from assets/models and applies the per-material fixes the exporter
## cannot express in glTF: leaf-card alpha cut-out and the colonist colour slots.

## Colonist recolour slots: material name prefix -> colour (visor is the same for everyone).
const VISOR_COLOR := Color(0.35, 0.8, 0.95)
const TINT_PREFIX := "tint_"
const PAINT_PREFIX := "paint_"
## The exported visor is a perfect mirror that reflects the empty sky and turns black, so the
## tinted copy becomes a soft glass: mostly diffuse blue, a little reflection, a faint glow.
const VISOR_METALLIC := 0.2  # fraction of mirror left, the rest is the blue albedo
const VISOR_ROUGHNESS := 0.18  # soft highlight instead of a razor-sharp mirror
const VISOR_SPECULAR := 0.7  # strong glass-like highlight
const VISOR_GLOW := 0.4  # emission strength in the visor colour, keeps it blue in shade and at dusk

## 12-colour building paint palette chosen for strong contrast on the meadow (#244).
const PAINT_PALETTE: Array[Dictionary] = [
	{"id": "coral", "name": "Coral", "hex": "e85d4a", "color": Color(0.91, 0.36, 0.29)},
	{"id": "amber", "name": "Amber", "hex": "f2a73b", "color": Color(0.95, 0.65, 0.23)},
	{"id": "sun", "name": "Sun", "hex": "f5d649", "color": Color(0.96, 0.84, 0.29)},
	{"id": "lime", "name": "Lime", "hex": "73c94d", "color": Color(0.45, 0.79, 0.30)},
	{"id": "teal", "name": "Teal", "hex": "2bb6a3", "color": Color(0.17, 0.71, 0.64)},
	{"id": "cyan", "name": "Cyan", "hex": "39c0eb", "color": Color(0.22, 0.75, 0.92)},
	{"id": "cobalt", "name": "Cobalt", "hex": "3d7fe6", "color": Color(0.24, 0.50, 0.90)},
	{"id": "indigo", "name": "Indigo", "hex": "6f63d9", "color": Color(0.44, 0.39, 0.85)},
	{"id": "magenta", "name": "Magenta", "hex": "d959a2", "color": Color(0.85, 0.35, 0.64)},
	{"id": "ivory", "name": "Ivory", "hex": "f0ece1", "color": Color(0.94, 0.93, 0.88)},
	{"id": "slate", "name": "Slate", "hex": "5c6f82", "color": Color(0.36, 0.44, 0.51)},
	{"id": "charcoal", "name": "Charcoal", "hex": "2d353e", "color": Color(0.18, 0.21, 0.24)},
]


## Normalizes a saved or picked paint hex string to lowercase 6-digit hex without '#', or "" for default.
static func normalize_paint_hex(raw: Variant) -> String:
	if not raw is String:
		return ""
	var s := str(raw).strip_edges().trim_prefix("#").to_lower()
	if s.length() != 6:
		return ""
	if not Color.html_is_valid(s):
		return ""
	return s


## Returns the human-readable swatch name for a normalized hex string, or "Default" when unset.
static func paint_name(hex: String) -> String:
	var norm := normalize_paint_hex(hex)
	if norm == "":
		return "Default"
	for swatch: Dictionary in PAINT_PALETTE:
		if String(swatch["hex"]) == norm:
			return String(swatch["name"])
	return "#" + norm.to_upper()


## True when `mat` is a StandardMaterial3D marked as a paintable accent (`paint_` prefix).
static func is_paint_material(mat: Material) -> bool:
	return mat is StandardMaterial3D and (mat as StandardMaterial3D).resource_name.begins_with(PAINT_PREFIX)


## Recolours only `paint_` materials inside a flat list; leaves every other material untouched.
## Returns the number of materials changed.
static func recolor_material_list(materials: Array, color: Color) -> int:
	var changed := 0
	for item: Variant in materials:
		var mat := item as StandardMaterial3D
		if mat == null or not is_paint_material(mat):
			continue
		mat.albedo_color = color
		changed += 1
	return changed


## Applies `color` to every `paint_` surface in `n` via per-instance overrides so buildings stay independent.
## Returns the number of surfaces recoloured.
static func paint_materials(n: Node, color: Color) -> int:
	var changed := 0
	for mi in mesh_instances(n):
		for i in mi.mesh.get_surface_count():
			var base := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if not is_paint_material(base):
				continue
			var copy := base.duplicate() as StandardMaterial3D
			copy.albedo_color = color
			mi.set_surface_override_material(i, copy)
			changed += 1
	return changed


## Clears paint overrides from every `paint_` surface in `n`, restoring the model's default material.
## Returns the number of surfaces restored.
static func clear_paint_materials(n: Node) -> int:
	var cleared := 0
	for mi in mesh_instances(n):
		for i in mi.mesh.get_surface_count():
			var base := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if not is_paint_material(base):
				continue
			mi.set_surface_override_material(i, null)
			cleared += 1
	return cleared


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
