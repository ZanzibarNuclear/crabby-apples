class_name AppleMoveBasic2D
extends RefCounted

# A movement strategy picks one legal direction at a choice point.
# The apple still finds the point, lists the options, and applies the pick.
# tick runs each moving frame, so a strategy can watch the Shoveler.
func tick(_apple: CrabbyBasic2D) -> void:
	pass

func pick(_apple: CrabbyBasic2D, _point: CrabbyBasic2D.Point, options: Array[int]) -> int:
	if options.is_empty():
		return -1
	return options[0]

func shoveler_of(apple: CrabbyBasic2D) -> ShovelerBasic2D:
	return apple.shoveler()
