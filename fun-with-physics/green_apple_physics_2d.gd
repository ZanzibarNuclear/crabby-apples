class_name GreenAppleFunPhysics2D
extends CrabbyAppleFunPhysics2D

# Green heads toward the Shoveler with the guided-missile strategy.
# A knock-through of one or two floors stuns him. Three or more splat him.
func _init() -> void:
	move = GuidedMissileMoveFunPhysics2D.new()

# The first walk is along the floor toward the Shoveler. Level facing is ignored.
# Directly above or below him, green keeps its own facing and walks to a ladder.
func begin() -> void:
	if not (move is SeekMoveFunPhysics2D):
		_face_shoveler_along_floor()
	super()

func splat_points() -> int:
	return 40

func floors_to_splat() -> int:
	return 3

func _face_shoveler_along_floor() -> void:
	if board == null:
		return
	var target := shoveler()
	if target == null:
		return
	var my_column: int = board.feet_cell(feet_position()).x
	var his_column: int = board.feet_cell(target.feet_position()).x
	if my_column == his_column:
		return
	if his_column > my_column:
		face(Vector2i.RIGHT)
	else:
		face(Vector2i.LEFT)
