class_name RandomMoveBasic2D
extends AppleMoveBasic2D

# Rotten's strategy. Every legal option is equally likely.
func pick(_apple: CrabbyBasic2D, _point: CrabbyBasic2D.Point, options: Array[int]) -> int:
	if options.is_empty():
		return -1
	return options[randi() % options.size()]
