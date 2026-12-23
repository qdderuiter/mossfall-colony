class_name RoadView
extends Node
## Hands the road cells to the terrain shader (#196): one texel per map cell, R = road, G = Roads.mask_at.

var world: World
var terrain: TerrainView
var image: Image
var _texture: ImageTexture
var _dirty := false


func setup(p_world: World, p_terrain: TerrainView) -> void:
	name = "RoadView"
	world = p_world
	terrain = p_terrain
	image = Image.create(world.gen.grid, world.gen.grid, false, Image.FORMAT_RG8)
	_texture = ImageTexture.create_from_image(image)
	terrain.material.set_shader_parameter("road_tex", _texture)
	world.roads.changed.connect(_on_road_changed)
	for cell: Vector2i in world.roads.cells:
		_paint(cell)


func _process(_delta: float) -> void:
	if _dirty:  # one upload a frame, however many cells a load or a drag changed
		_dirty = false
		_texture.update(image)


## A cell's neighbours change their arms with it.
func _on_road_changed(cell: Vector2i) -> void:
	_paint(cell)
	for offset: Vector2i in Roads.ARMS + Roads.CORNERS:
		_paint(cell + offset)


func _paint(cell: Vector2i) -> void:
	if not world.gen.in_bounds(cell):
		return
	var color := Color(0, 0, 0)
	if world.roads.has(cell):
		color = Color(1.0, world.roads.mask_at(cell) / 255.0, 0.0)
	image.set_pixel(cell.x, cell.y, color)
	_dirty = true
