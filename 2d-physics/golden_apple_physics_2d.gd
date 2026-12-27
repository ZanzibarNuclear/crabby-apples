class_name GoldenApplePhysics2D
extends CrabbyApplePhysics2D

# Golden wanders until it sees the Shoveler, then holds that line.
# A knock-through of one floor stuns him. Two or more floors splat him.
func _init() -> void:
	move = LineOfSightMovePhysics2D.new()

func splat_points() -> int:
	return 20

func floors_to_splat() -> int:
	return 2
