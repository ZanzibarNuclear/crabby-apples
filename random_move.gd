class_name RandomMove
extends AppleMove

# Rotten's strategy, and the stand-in for green until pursuit is written.
# Every legal option is equally likely.
func pick(_apple: Node, _point_kind: String, options: Array[int]) -> int:
	if options.is_empty():
		return -1
	return options[randi() % options.size()]
