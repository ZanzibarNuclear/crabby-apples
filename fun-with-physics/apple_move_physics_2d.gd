class_name AppleMoveFunPhysics2D
extends RefCounted

# A movement strategy picks one legal direction at a choice point.
# The apple finds the point, lists the options, and applies the pick.
# tick runs each moving frame, so a strategy can watch the Shoveler.

func tick(_apple: CrabbyAppleFunPhysics2D) -> void:
	pass

func resume(apple: CrabbyAppleFunPhysics2D) -> void:
	apple.direction = Vector2i.LEFT if randi() % 2 == 0 else Vector2i.RIGHT

func pick(_apple: CrabbyAppleFunPhysics2D, _point: CrabbyAppleFunPhysics2D.Point, options: Array[int]) -> int:
	if options.is_empty():
		return -1
	return options[0]

func shoveler_of(apple: CrabbyAppleFunPhysics2D) -> ShovelerFunPhysics2D:
	return apple.shoveler()

func pick_direction(apple: CrabbyAppleFunPhysics2D, pick: int) -> Vector2i:
	if pick == CrabbyAppleFunPhysics2D.Pick.STRAIGHT:
		return apple.direction
	if pick == CrabbyAppleFunPhysics2D.Pick.REVERSE:
		return -apple.direction
	if pick == CrabbyAppleFunPhysics2D.Pick.UP:
		return Vector2i.UP
	if pick == CrabbyAppleFunPhysics2D.Pick.DOWN:
		return Vector2i.DOWN
	if pick == CrabbyAppleFunPhysics2D.Pick.LEFT:
		return Vector2i.LEFT
	if pick == CrabbyAppleFunPhysics2D.Pick.RIGHT:
		return Vector2i.RIGHT
	return Vector2i.ZERO
