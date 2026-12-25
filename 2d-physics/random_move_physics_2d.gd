class_name RandomMovePhysics2D
extends AppleMovePhysics2D

# Rotten's strategy. Every legal option is equally likely.
func pick(_apple: CrabbyApplePhysics2D, _point: CrabbyApplePhysics2D.Point, options: Array[int]) -> int:
	if options.is_empty():
		return -1
	return options[randi() % options.size()]
