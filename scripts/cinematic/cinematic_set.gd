@tool
class_name CinematicSet
extends Node3D
## A set that one shot brings along instead of the space backdrop. It sits under the shot as `Set`, so it is only
## there while that shot runs, and it follows from the clock alone like everything else in the intro.


## Dresses the set for one moment of the Timeline. The pod already hangs where it belongs.
func show_at(_clock: float, _pod: IntroPod) -> void:
	pass
