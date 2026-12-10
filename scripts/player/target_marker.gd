extends Node2D
## Draws an outline around the cell the player would mine.
## top_level so it stays on the grid instead of moving with the player.

var player: Player


func _ready() -> void:
	top_level = true
	z_index = 5


func _process(_delta: float) -> void:
	if player == null or player.world == null:
		return
	global_position = player.world.center_of(player.target_cell)
	visible = player.build_mode or player.can_mine_target()
	queue_redraw()


func _draw() -> void:
	var h := World.TILE / 2.0 - 3
	if player.build_mode:
		var id := player.selected_building()
		var ok := player.world.placement_error(id, player.target_cell) == "" \
			and Buildings.can_afford(id, player.inventory)
		var tint := Color(0.4, 1.0, 0.5, 0.35) if ok else Color(1.0, 0.35, 0.3, 0.35)
		draw_rect(Rect2(-h, -h, h * 2, h * 2), tint)
		draw_rect(Rect2(-h, -h, h * 2, h * 2), tint * Color(1, 1, 1, 2.5), false, 3.0)
		var c: Color = Buildings.DEFS[id].color
		c.a = 0.6
		draw_rect(Rect2(-h + 6, -h - 20, h * 2 - 12, h * 2 - 4), c)
		if id == "drone_hub":
			var r := (8 + 0.5) * World.TILE
			draw_rect(Rect2(-r, -r, r * 2, r * 2), Color(0.4, 0.9, 1.0, 0.25), false, 2.0)
		return
	var col := player.accent_color
	col.a = 0.5 + 0.5 * (0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.006))
	draw_rect(Rect2(-h, -h, h * 2, h * 2), col, false, 3.0)
