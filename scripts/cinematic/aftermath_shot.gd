@tool
class_name AftermathShot
extends CinematicShot
## The last shot. It looks at the live game through a copy of its `CameraRig`, so the cut to play shows nothing.
## The pod is already down, so `Flight` is only there because every shot has one.

@export var view_share := 1.0  ## Height of the picture, against that of the game camera. 1 is the exact match.


func frame(_clock: float) -> void:
	var game := (stage as AftermathSet).game_camera()
	if game == null:
		return
	camera.global_transform = game.global_transform
	camera.projection = game.projection
	camera.keep_aspect = game.keep_aspect
	camera.near = game.near
	camera.far = game.far
	camera.size = game.size * view_share
	camera.environment = (stage as AftermathSet).game_air()
