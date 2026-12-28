class_name SeekMoveFunPhysics2D
extends AppleMoveFunPhysics2D

# Test strategy. Gameplay never assigns this. Call go_to() with a board
# cell and the apple walks and climbs toward that cell. A hole is a legal
# target, so a test can send the apple into a trap on purpose.
var target := Vector2i(-1, -1)

func go_to(cell: Vector2i) -> void:
	target = cell

func resume(apple: CrabbyAppleFunPhysics2D) -> void:
	_face_target(apple)
	if apple.direction == Vector2i.ZERO:
		super.resume(apple)

func tick(apple: CrabbyAppleFunPhysics2D) -> void:
	_face_target(apple)

func pick(apple: CrabbyAppleFunPhysics2D, _point: CrabbyAppleFunPhysics2D.Point, options: Array[int]) -> int:
	if options.is_empty():
		return -1
	var step := _next_step(apple)
	if step.x >= 0:
		var want := _direction_to(apple, step)
		var chosen := _option_for(apple, want, options)
		if chosen >= 0:
			return chosen
	if options.has(CrabbyAppleFunPhysics2D.Pick.STRAIGHT):
		return CrabbyAppleFunPhysics2D.Pick.STRAIGHT
	return options[0]

func _face_target(apple: CrabbyAppleFunPhysics2D) -> void:
	if apple.climbing() or apple.board == null or target.x < 0:
		return
	var step := _next_step(apple)
	if step.x < 0 or step.y != apple.feet_cell().y:
		return
	if step.x > apple.feet_cell().x:
		apple.face(Vector2i.RIGHT)
	elif step.x < apple.feet_cell().x:
		apple.face(Vector2i.LEFT)

func _next_step(apple: CrabbyAppleFunPhysics2D) -> Vector2i:
	if apple.board == null or target.x < 0:
		return Vector2i(-1, -1)
	var start: Vector2i = apple.feet_cell()
	if apple.climbing():
		start.x = apple.climb_column()
	if start == target:
		return start
	return _first_step(apple.board, start, target)

func _direction_to(apple: CrabbyAppleFunPhysics2D, step: Vector2i) -> Vector2i:
	var here: Vector2i = apple.feet_cell()
	if apple.climbing():
		here.x = apple.climb_column()
	if step.x < here.x:
		return Vector2i.LEFT
	if step.x > here.x:
		return Vector2i.RIGHT
	if step.y < here.y:
		return Vector2i.UP
	if step.y > here.y:
		return Vector2i.DOWN
	return apple.direction

func _option_for(apple: CrabbyAppleFunPhysics2D, want: Vector2i, options: Array[int]) -> int:
	for option in options:
		if pick_direction(apple, option) == want:
			return option
	if want.x < 0 and options.has(CrabbyAppleFunPhysics2D.Pick.LEFT):
		return CrabbyAppleFunPhysics2D.Pick.LEFT
	if want.x > 0 and options.has(CrabbyAppleFunPhysics2D.Pick.RIGHT):
		return CrabbyAppleFunPhysics2D.Pick.RIGHT
	if want.y < 0 and options.has(CrabbyAppleFunPhysics2D.Pick.UP):
		return CrabbyAppleFunPhysics2D.Pick.UP
	if want.y > 0 and options.has(CrabbyAppleFunPhysics2D.Pick.DOWN):
		return CrabbyAppleFunPhysics2D.Pick.DOWN
	return -1

func _first_step(board: Node2D, start: Vector2i, goal: Vector2i) -> Vector2i:
	if not _open(board, goal):
		return Vector2i(-1, -1)
	var prev: Dictionary = {start: start}
	var queue: Array[Vector2i] = [start]
	var head := 0
	while head < queue.size():
		var cell: Vector2i = queue[head]
		head += 1
		if cell == goal:
			break
		for next in _neighbors(board, cell):
			if prev.has(next):
				continue
			prev[next] = cell
			queue.append(next)
	if not prev.has(goal):
		return Vector2i(-1, -1)
	var walk := goal
	while prev[walk] != start:
		walk = prev[walk]
	return walk

func _neighbors(board: Node2D, cell: Vector2i) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	for dx in [-1, 1]:
		var side := Vector2i(cell.x + dx, cell.y)
		if _open(board, side):
			found.append(side)
	if board.is_ladder_cell(cell):
		for dy in [-1, 1]:
			var climb := Vector2i(cell.x, cell.y + dy)
			if _open(board, climb):
				found.append(climb)
	return found

func _open(board: Node2D, cell: Vector2i) -> bool:
	return board.can_walk(cell) or board.is_ladder_cell(cell) or board.is_hole(cell)
