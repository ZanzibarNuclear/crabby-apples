class_name LineOfSightMoveBasic2D
extends AppleMoveBasic2D

# The apple wanders until it sees the Shoveler ahead on the same floor, or
# ahead on the same ladder. Then it holds that direction and ignores
# ladders and floor crossings. Sight ends when the Shoveler leaves that
# floor or that ladder, and the apple wanders again.
# At a ladder or a floor crossing, the apple can also look the other way:
# up and down a ladder, or left and right along a floor.
const FLOOR_SLACK := 4.0

var _random := RandomMoveBasic2D.new()
var _focused := false

func tick(apple: Node) -> void:
	var sees := _sees_shoveler(apple)
	if sees and not _focused:
		print("Crabby on ", apple._floor_name(), " sees the Shoveler and holds course.")
	elif _focused and not sees:
		print("Crabby on ", apple._floor_name(), " loses sight of the Shoveler.")
	_focused = sees

func pick(apple: Node, point_kind: String, options: Array[int]) -> int:
	if _focused and options.has(CrabbyBasic2D.Pick.STRAIGHT):
		return CrabbyBasic2D.Pick.STRAIGHT
	var turn := _perpendicular_pick(apple, point_kind, options)
	if turn >= 0:
		return turn
	return _random.pick(apple, point_kind, options)

# Walking past a ladder, look up and down. Climbing past a floor, look
# left and right. A spot turns the apple toward the Shoveler.
func _perpendicular_pick(apple: Node, point_kind: String, options: Array[int]) -> int:
	var shoveler := _shoveler(apple)
	if shoveler == null or apple.board == null:
		return -1
	if point_kind == "ladder":
		return _look_along_ladder(apple, shoveler, options)
	if point_kind == "floor":
		return _look_along_floor(apple, shoveler, options)
	return -1

func _look_along_ladder(apple: Node, shoveler: Node2D, options: Array[int]) -> int:
	var his: Vector2 = shoveler.get_feet_position()
	if _column_of(apple, his) != apple.board.feet_cell(apple.get_feet_position()).x:
		return -1
	if not _shoveler_on_shaft(apple, his):
		return -1
	var mine: Vector2 = apple.get_feet_position()
	if his.y < mine.y - FLOOR_SLACK and options.has(CrabbyBasic2D.Pick.UP):
		print("Crabby on ", apple._floor_name(), " looks up the ladder and climbs.")
		return CrabbyBasic2D.Pick.UP
	if his.y > mine.y + FLOOR_SLACK and options.has(CrabbyBasic2D.Pick.DOWN):
		print("Crabby on ", apple._floor_name(), " looks down the ladder and climbs.")
		return CrabbyBasic2D.Pick.DOWN
	return -1

func _look_along_floor(apple: Node, shoveler: Node2D, options: Array[int]) -> int:
	var mine: Vector2 = apple.get_feet_position()
	var his: Vector2 = shoveler.get_feet_position()
	if not _on_same_floor(apple, mine, his):
		return -1
	if his.x < mine.x and options.has(CrabbyBasic2D.Pick.LEFT):
		print("Crabby on ", apple._floor_name(), " looks along the floor and goes left.")
		return CrabbyBasic2D.Pick.LEFT
	if his.x > mine.x and options.has(CrabbyBasic2D.Pick.RIGHT):
		print("Crabby on ", apple._floor_name(), " looks along the floor and goes right.")
		return CrabbyBasic2D.Pick.RIGHT
	return -1

func _sees_shoveler(apple: Node) -> bool:
	var shoveler := _shoveler(apple)
	if shoveler == null or apple.board == null:
		return false
	if apple.direction.y != 0:
		return _sees_on_ladder(apple, shoveler)
	return _sees_on_floor(apple, shoveler)

# Same floor, and the Shoveler is ahead of the walk.
func _sees_on_floor(apple: Node, shoveler: Node2D) -> bool:
	var mine: Vector2 = apple.get_feet_position()
	var his: Vector2 = shoveler.get_feet_position()
	if not _on_same_floor(apple, mine, his):
		return false
	if apple.direction.x < 0:
		return his.x < mine.x
	if apple.direction.x > 0:
		return his.x > mine.x
	return false

# Same ladder, and the Shoveler is ahead of the climb.
func _sees_on_ladder(apple: Node, shoveler: Node2D) -> bool:
	var mine: Vector2 = apple.get_feet_position()
	var his: Vector2 = shoveler.get_feet_position()
	if _column_of(apple, his) != _ladder_column(apple):
		return false
	if not _on_same_shaft(apple, his):
		return false
	if apple.direction.y < 0:
		return his.y < mine.y
	if apple.direction.y > 0:
		return his.y > mine.y
	return false

func _on_same_floor(apple: Node, mine: Vector2, his: Vector2) -> bool:
	var board: Node = apple.board
	var my_cell: Vector2i = board.feet_cell(mine)
	var his_cell: Vector2i = board.feet_cell(his)
	if board.floor_number(my_cell) != board.floor_number(his_cell):
		return false
	return absf(his.y - board.floor_line(his_cell)) <= FLOOR_SLACK

func _on_same_shaft(apple: Node, his: Vector2) -> bool:
	return _feet_on_shaft(apple, his, apple._shaft)

func _shoveler_on_shaft(apple: Node, his: Vector2) -> bool:
	var cell: Vector2i = apple.board.feet_cell(apple.get_feet_position())
	return _feet_on_shaft(apple, his, apple.board.shaft_lines(cell))

func _feet_on_shaft(apple: Node, his: Vector2, lines: Array[float]) -> bool:
	var board: Node = apple.board
	if lines.is_empty():
		lines = board.shaft_lines(board.feet_cell(apple.get_feet_position()))
	if lines.is_empty():
		return false
	var top: float = lines[0]
	var bottom: float = lines[0]
	for line in lines:
		top = minf(top, line)
		bottom = maxf(bottom, line)
	return his.y >= top - FLOOR_SLACK and his.y <= bottom + FLOOR_SLACK

func _ladder_column(apple: Node) -> int:
	if apple._column != -1:
		return apple._column
	return apple.board.feet_cell(apple.get_feet_position()).x

func _column_of(apple: Node, feet: Vector2) -> int:
	return apple.board.feet_cell(feet).x

func _shoveler(apple: Node) -> Node2D:
	var game := apple.get_parent()
	if game == null:
		return null
	return game.get_node_or_null("Shoveler") as Node2D
