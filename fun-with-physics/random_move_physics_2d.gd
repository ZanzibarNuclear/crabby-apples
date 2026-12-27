class_name RandomMoveFunPhysics2D
extends AppleMoveFunPhysics2D

# Rotten's strategy. Every legal option is equally likely.
func pick(_apple: CrabbyAppleFunPhysics2D, _point: CrabbyAppleFunPhysics2D.Point, options: Array[int]) -> int:
	if options.is_empty():
		return -1
	return options[randi() % options.size()]
