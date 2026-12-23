class_name AppleMove
extends RefCounted

# A movement strategy picks one legal direction at a choice point.
# The apple still finds the point, lists the options, and applies the pick.
# point_kind is "ladder", "floor", or "wall".
func pick(_apple: Node, _point_kind: String, options: Array[int]) -> int:
	if options.is_empty():
		return -1
	return options[0]
