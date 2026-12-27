class_name LineOfSightMoveFunPhysics2D
extends AppleMoveFunPhysics2D

# The apple wanders until it sees the Shoveler ahead on the same floor, or
# ahead on the same ladder. Then it holds that direction and ignores
# ladders and floor crossings. Sight ends when the Shoveler leaves that
# floor or that ladder, and the apple wanders again.
# At a ladder or a floor crossing, the apple can also look the other way:
# up and down a ladder, or left and right along a floor.
const FLOOR_SLACK := 4.0

var _random := RandomMoveFunPhysics2D.new()
var _focused := false

func tick(apple: CrabbyAppleFunPhysics2D) -> void:
	_focused = _sees_shoveler(apple)

func resume(apple: CrabbyAppleFunPhysics2D) -> void:
	var shoveler := shoveler_of(apple)
	if shoveler != null and apple.board != null:
		var mine: Vector2 = apple.feet_position()
		var his: Vector2 = shoveler.feet_position()
		if _on_same_floor(apple, mine, his) and absf(his.x - mine.x) > FLOOR_SLACK:
			apple.face(Vector2i.RIGHT if his.x > mine.x else Vector2i.LEFT)
			tick(apple)
			return
	super.resume(apple)
	tick(apple)

func pick(apple: CrabbyAppleFunPhysics2D, point: CrabbyAppleFunPhysics2D.Point, options: Array[int]) -> int:
	if _focused and options.has(CrabbyAppleFunPhysics2D.Pick.STRAIGHT):
		return CrabbyAppleFunPhysics2D.Pick.STRAIGHT
	var turn := _perpendicular_pick(apple, point, options)
	if turn >= 0:
		return turn
	return _random.pick(apple, point, options)

func _perpendicular_pick(apple: CrabbyAppleFunPhysics2D, point: CrabbyAppleFunPhysics2D.Point, options: Array[int]) -> int:
	var shoveler := shoveler_of(apple)
	if shoveler == null or apple.board == null:
		return -1
	if point == CrabbyAppleFunPhysics2D.Point.LADDER:
		return _look_along_ladder(apple, shoveler, options)
	if point == CrabbyAppleFunPhysics2D.Point.FLOOR:
		return _look_along_floor(apple, shoveler, options)
	return -1

func _look_along_ladder(apple: CrabbyAppleFunPhysics2D, shoveler: ShovelerFunPhysics2D, options: Array[int]) -> int:
	var his: Vector2 = shoveler.feet_position()
	if apple.board.feet_cell(his).x != apple.board.feet_cell(apple.feet_position()).x:
		return -1
	if not _shoveler_on_shaft(apple, his):
		return -1
	var mine: Vector2 = apple.feet_position()
	if his.y < mine.y - FLOOR_SLACK and options.has(CrabbyAppleFunPhysics2D.Pick.UP):
		return CrabbyAppleFunPhysics2D.Pick.UP
	if his.y > mine.y + FLOOR_SLACK and options.has(CrabbyAppleFunPhysics2D.Pick.DOWN):
		return CrabbyAppleFunPhysics2D.Pick.DOWN
	return -1

func _look_along_floor(apple: CrabbyAppleFunPhysics2D, shoveler: ShovelerFunPhysics2D, options: Array[int]) -> int:
	var mine: Vector2 = apple.feet_position()
	var his: Vector2 = shoveler.feet_position()
	if not _on_same_floor(apple, mine, his):
		return -1
	if his.x < mine.x and options.has(CrabbyAppleFunPhysics2D.Pick.LEFT):
		return CrabbyAppleFunPhysics2D.Pick.LEFT
	if his.x > mine.x and options.has(CrabbyAppleFunPhysics2D.Pick.RIGHT):
		return CrabbyAppleFunPhysics2D.Pick.RIGHT
	return -1

func _sees_shoveler(apple: CrabbyAppleFunPhysics2D) -> bool:
	var shoveler := shoveler_of(apple)
	if shoveler == null or apple.board == null:
		return false
	if apple.direction.y != 0:
		return _sees_on_ladder(apple, shoveler)
	return _sees_on_floor(apple, shoveler)

func _sees_on_floor(apple: CrabbyAppleFunPhysics2D, shoveler: ShovelerFunPhysics2D) -> bool:
	var mine: Vector2 = apple.feet_position()
	var his: Vector2 = shoveler.feet_position()
	if not _on_same_floor(apple, mine, his):
		return false
	if apple.direction.x < 0:
		return his.x < mine.x
	if apple.direction.x > 0:
		return his.x > mine.x
	return false

func _sees_on_ladder(apple: CrabbyAppleFunPhysics2D, shoveler: ShovelerFunPhysics2D) -> bool:
	var mine: Vector2 = apple.feet_position()
	var his: Vector2 = shoveler.feet_position()
	if apple.board.feet_cell(his).x != apple.climb_column():
		return false
	if not _on_same_shaft(apple, his):
		return false
	if apple.direction.y < 0:
		return his.y < mine.y
	if apple.direction.y > 0:
		return his.y > mine.y
	return false

func _on_same_floor(apple: CrabbyAppleFunPhysics2D, mine: Vector2, his: Vector2) -> bool:
	var board := apple.board
	var my_cell: Vector2i = board.feet_cell(mine)
	var his_cell: Vector2i = board.feet_cell(his)
	if board.floor_number(my_cell) != board.floor_number(his_cell):
		return false
	return absf(his.y - board.climb_feet_y(his_cell)) <= FLOOR_SLACK

func _on_same_shaft(apple: CrabbyAppleFunPhysics2D, his: Vector2) -> bool:
	return _feet_on_shaft(apple, his, apple.climb_shaft())

func _shoveler_on_shaft(apple: CrabbyAppleFunPhysics2D, his: Vector2) -> bool:
	var cell: Vector2i = apple.board.feet_cell(apple.feet_position())
	return _feet_on_shaft(apple, his, apple.board.shaft_feet_lines(cell))

func _feet_on_shaft(apple: CrabbyAppleFunPhysics2D, his: Vector2, lines: Array[float]) -> bool:
	var board := apple.board
	if lines.is_empty():
		lines = board.shaft_feet_lines(board.feet_cell(apple.feet_position()))
	if lines.is_empty():
		return false
	var top: float = lines[0]
	var bottom: float = lines[0]
	for line in lines:
		top = minf(top, line)
		bottom = maxf(bottom, line)
	return his.y >= top - FLOOR_SLACK and his.y <= bottom + FLOOR_SLACK
