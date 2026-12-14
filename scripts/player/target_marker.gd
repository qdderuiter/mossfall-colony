extends Node2D
## Draws an outline around the cell the player would mine.
## top_level so it stays on the grid instead of moving with the player.

const PULSE_RATE := 6.0  # radians per second of the outline's fade

var player: Player


func _ready() -> void:
	top_level = true
	z_index = 5


func _process(_delta: float) -> void:
	if player == null or player.world == null:
		return
	global_position = player.world.center_of(player.target_cell)
	visible = player.build_state == Player.BuildState.NONE and player.can_mine_target()
	queue_redraw()


func _draw() -> void:
	var h := World.TILE / 2.0 - 3
	var col := player.accent_color
	col.a = 0.5 + 0.5 * (0.5 + 0.5 * sin(GameClock.anim_time * PULSE_RATE))
	draw_rect(Rect2(-h, -h, h * 2, h * 2), col, false, 3.0)
