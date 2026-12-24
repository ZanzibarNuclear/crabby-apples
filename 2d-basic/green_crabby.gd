class_name GreenCrabbyBasic2D
extends CrabbyBasic2D

# Green heads toward the Shoveler with the guided-missile strategy.
# A knock-through of one or two floors stuns him. Three or more splat him.
func _init() -> void:
	move = GuidedMissileMoveBasic2D.new()

# The first walk is along the floor toward the Shoveler. Level facing is ignored.
# Directly above or below him, green keeps its own facing and walks to a ladder.
func begin() -> void:
	_face_shoveler_along_floor()
	super()

func _face_shoveler_along_floor() -> void:
	var game := get_parent()
	if game == null or board == null:
		return
	var shoveler := game.get_node_or_null("Shoveler") as ShovelerBasic2D
	if shoveler == null:
		return
	var my_column: int = board.feet_cell(get_feet_position()).x
	var his_column: int = board.feet_cell(shoveler.get_feet_position()).x
	if my_column == his_column:
		return
	if his_column > my_column:
		face(Vector2i.RIGHT)
	else:
		face(Vector2i.LEFT)

func splat_points() -> int:
	return 40

func floors_to_splat() -> int:
	return 3
