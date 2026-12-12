class_name SoilPatch
extends RefCounted
## A worn patch of bare dirt under a building, drawn as a short Decal on the terrain. The texture
## is generated once in code (warm dirt, irregular feathered edge) and shared by every patch.

const NODE_NAME := "SoilPatch"
const TEX_SIZE := 128  # texture side in pixels
const MARGIN_TILES := 0.25  # how far the patch reaches past the footprint, in tiles
const DEPTH_M := 0.6  # projection depth (m), centred on the ground so it never paints up the model
const FADE_M := 0.2  # upper and lower fade (m) of the projection
const DIRT_CENTRE := Color(0.42, 0.27, 0.15)  # packed dirt under the base
const DIRT_EDGE := Color(0.50, 0.38, 0.24)  # lighter, drier dirt towards the rim
const MAX_ALPHA := 0.95  # how much of the ground the dirt covers at its densest
const EDGE_RADIUS := 0.84  # mean patch radius as a fraction of the half texture
const EDGE_FEATHER := 0.24  # width of the soft rim as a fraction of the half texture
const LOBES := [[2.0, 0.05], [3.0, 0.04], [5.0, 0.02]]  # edge wobble: [angular frequency, amplitude]
const LOBE_PHASES := [0.7, 2.1, 4.0]  # fixed phase of each lobe, so every patch looks the same
const NOISE_CELLS := 8.0  # value-noise cells across the texture
const NOISE_EDGE := 0.05  # how much the noise moves the rim
const NOISE_TONE := 0.06  # how much the noise varies the dirt colour
const NOISE_SEED := 7919  # deterministic hash seed
const LAYER_MODEL := 2  # render layer of a model that carries a patch; the decal skips it

static var _texture: ImageTexture


## A decal for a footprint of `cells` (before rotation), in the model's local space.
static func make(cells: Vector2i) -> Decal:
	var d := Decal.new()
	d.name = NODE_NAME
	var margin := MARGIN_TILES * Space.CELL_M
	d.size = Vector3(cells.x * Space.CELL_M + 2.0 * margin, DEPTH_M, cells.y * Space.CELL_M + 2.0 * margin)
	d.texture_albedo = texture()
	d.upper_fade = FADE_M
	d.lower_fade = FADE_M
	d.cull_mask = 1  # the terrain only; the model sits on LAYER_MODEL
	return d


## The shared dirt texture, built on first use.
static func texture() -> ImageTexture:
	if _texture == null:
		_texture = ImageTexture.create_from_image(_build_image())
	return _texture


static func _build_image() -> Image:
	var img := Image.create(TEX_SIZE, TEX_SIZE, true, Image.FORMAT_RGBA8)
	var half := TEX_SIZE * 0.5
	for y in TEX_SIZE:
		for x in TEX_SIZE:
			var p := Vector2((x + 0.5 - half) / half, (y + 0.5 - half) / half)
			var r := p.length()
			var a := p.angle()
			var edge := EDGE_RADIUS
			for i in LOBES.size():
				edge += LOBES[i][1] * sin(LOBES[i][0] * a + LOBE_PHASES[i])
			var n := _noise(Vector2(x, y) * NOISE_CELLS / TEX_SIZE)
			edge += (n - 0.5) * 2.0 * NOISE_EDGE
			var alpha := 1.0 - smoothstep(edge - EDGE_FEATHER, edge, r)
			var tone := DIRT_CENTRE.lerp(DIRT_EDGE, smoothstep(0.0, edge, r))
			var shade := 1.0 + (_noise(Vector2(x, y) * NOISE_CELLS * 3.0 / TEX_SIZE + Vector2(5.0, 9.0)) - 0.5) * 2.0 * NOISE_TONE
			img.set_pixel(x, y, Color(tone.r * shade, tone.g * shade, tone.b * shade, alpha * MAX_ALPHA))
	img.generate_mipmaps()
	return img


## Smooth value noise in 0..1, deterministic.
static func _noise(p: Vector2) -> float:
	var i := Vector2i(floori(p.x), floori(p.y))
	var f := p - Vector2(i)
	var u := f * f * (Vector2.ONE * 3.0 - f * 2.0)
	var top := lerpf(_hash(i), _hash(i + Vector2i(1, 0)), u.x)
	var bottom := lerpf(_hash(i + Vector2i(0, 1)), _hash(i + Vector2i(1, 1)), u.x)
	return lerpf(top, bottom, u.y)


static func _hash(c: Vector2i) -> float:
	var h := (c.x * 374761393 + c.y * 668265263 + NOISE_SEED) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return float(h & 0xffff) / 65535.0
