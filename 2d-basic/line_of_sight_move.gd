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

func tick(apple: CrabbyBasic2D) -> void:
	_focused = _sees_shoveler(apple)

func pick(apple: CrabbyBasic2D, point: CrabbyBasic2D.Point, options: Array[int]) -> int:
	if _focused and options.has(CrabbyBasic2D.Pick.STRAIGHT):
		return CrabbyBasic2D.Pick.STRAIGHT
	var turn := _perpendicular_pick(apple, point, options)
	if turn >= 0:
		return turn
	return _random.pick(apple, point, options)

# Walking past a ladder, look up and down. Climbing past a floor, look
# left and right. A spot turns the apple toward the Shoveler.
func _perpendicular_pick(apple: CrabbyBasic2D, point: CrabbyBasic2D.Point, options: Array[int]) -> int:
	var shoveler := shoveler_of(apple)
	if shoveler == null or apple.board == null:
		return -1
	if point == CrabbyBasic2D.Point.LADDER:
		return _look_along_ladder(apple, shoveler, options)
	if point == CrabbyBasic2D.Point.FLOOR:
		return _look_along_floor(apple, shoveler, options)
	return -1

func _look_along_ladder(apple: CrabbyBasic2D, shoveler: ShovelerBasic2D, options: Array[int]) -> int:
	var his: Vector2 = shoveler.get_feet_position()
	if _column_of(apple, his) != apple.board.feet_cell(apple.get_feet_position()).x:
		return -1
	if not _shoveler_on_shaft(apple, his):
		return -1
	var mine: Vector2 = apple.get_feet_position()
	if his.y < mine.y - FLOOR_SLACK and options.has(CrabbyBasic2D.Pick.UP):
		return CrabbyBasic2D.Pick.UP
	if his.y > mine.y + FLOOR_SLACK and options.has(CrabbyBasic2D.Pick.DOWN):
		return CrabbyBasic2D.Pick.DOWN
	return -1

func _look_along_floor(apple: CrabbyBasic2D, shoveler: ShovelerBasic2D, options: Array[int]) -> int:
	var mine: Vector2 = apple.get_feet_position()
	var his: Vector2 = shoveler.get_feet_position()
	if not _on_same_floor(apple, mine, his):
		return -1
	if his.x < mine.x and options.has(CrabbyBasic2D.Pick.LEFT):
		return CrabbyBasic2D.Pick.LEFT
	if his.x > mine.x and options.has(CrabbyBasic2D.Pick.RIGHT):
		return CrabbyBasic2D.Pick.RIGHT
	return -1

func _sees_shoveler(apple: CrabbyBasic2D) -> bool:
	var shoveler := shoveler_of(apple)
	if shoveler == null or apple.board == null:
		return false
	if apple.direction.y != 0:
		return _sees_on_ladder(apple, shoveler)
	return _sees_on_floor(apple, shoveler)

# Same floor, and the Shoveler is ahead of the walk.
func _sees_on_floor(apple: CrabbyBasic2D, shoveler: ShovelerBasic2D) -> bool:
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
func _sees_on_ladder(apple: CrabbyBasic2D, shoveler: ShovelerBasic2D) -> bool:
	var mine: Vector2 = apple.get_feet_position()
	var his: Vector2 = shoveler.get_feet_position()
	if _column_of(apple, his) != apple.climb_column():
		return false
	if not _on_same_shaft(apple, his):
		return false
	if apple.direction.y < 0:
		return his.y < mine.y
	if apple.direction.y > 0:
		return his.y > mine.y
	return false

func _on_same_floor(apple: CrabbyBasic2D, mine: Vector2, his: Vector2) -> bool:
	var board := apple.board
	var my_cell: Vector2i = board.feet_cell(mine)
	var his_cell: Vector2i = board.feet_cell(his)
	if board.floor_number(my_cell) != board.floor_number(his_cell):
		return false
	return absf(his.y - board.floor_line(his_cell)) <= FLOOR_SLACK

func _on_same_shaft(apple: CrabbyBasic2D, his: Vector2) -> bool:
	return _feet_on_shaft(apple, his, apple.climb_shaft())

func _shoveler_on_shaft(apple: CrabbyBasic2D, his: Vector2) -> bool:
	var cell: Vector2i = apple.board.feet_cell(apple.get_feet_position())
	return _feet_on_shaft(apple, his, apple.board.shaft_lines(cell))

func _feet_on_shaft(apple: CrabbyBasic2D, his: Vector2, lines: Array[float]) -> bool:
	var board := apple.board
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

func _column_of(apple: CrabbyBasic2D, feet: Vector2) -> int:
	return apple.board.feet_cell(feet).x
