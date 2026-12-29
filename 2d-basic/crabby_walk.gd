class_name CrabbyWalkBasic2D
extends RefCounted

# Walk, climb, and the choice points that stop an apple.
# The apple still owns direction and floor. This helper finds the next stop
# and applies the strategy pick.

func step(apple: CrabbyBasic2D, delta: float) -> void:
	var point := _trigger(apple, CrabbyBasic2D.SPEED * delta)
	if point.kind == CrabbyBasic2D.Point.NONE:
		_glide(apple, CrabbyBasic2D.SPEED * delta)
	else:
		_stop(apple, point)
		_choose(apple, point)

func _trigger(apple: CrabbyBasic2D, distance: float) -> CrabbyBasic2D.Choice:
	if apple.direction.y != 0:
		return _floor_ahead(apple, distance)
	return _walk_ahead(apple, distance)

func _walk_ahead(apple: CrabbyBasic2D, distance: float) -> CrabbyBasic2D.Choice:
	var bounds: Rect2 = apple.board.floor_bounds(apple.motion.floor)
	if bounds.size.x <= 0.0:
		return CrabbyBasic2D.Choice.new()
	var left: float = bounds.position.x + CrabbyBasic2D.BODY_HALF
	var right: float = bounds.end.x - CrabbyBasic2D.BODY_HALF
	var x: float = apple.global_position.x
	if apple.motion.seen_ready and x != apple.motion.seen_x:
		var jumped := apple.board.ladder_between(apple.motion.floor, apple.motion.seen_x, x)
		if jumped.found:
			return _ladder_choice(apple, jumped.value)
	if _facing_wall_ladder(apple):
		return _ladder_choice(apple, apple.board.cell_x(apple.cell_here()))
	var dest: float = x + float(apple.direction.x) * distance
	var center := apple.board.ladder_between(apple.motion.floor, x, dest)
	var wall_x := x
	var hit_wall := false
	if apple.direction.x < 0 and dest <= left:
		wall_x = left
		hit_wall = true
	elif apple.direction.x > 0 and dest >= right:
		wall_x = right
		hit_wall = true
	if center.found and (not hit_wall or _sooner(x, center.value, wall_x)):
		return _ladder_choice(apple, center.value)
	if hit_wall:
		return _wall_choice(apple, wall_x)
	return CrabbyBasic2D.Choice.new()

func _sooner(x: float, a: float, b: float) -> bool:
	return absf(a - x) <= absf(b - x)

func _floor_ahead(apple: CrabbyBasic2D, distance: float) -> CrabbyBasic2D.Choice:
	var y: float = apple.get_feet_position().y
	var line := apple.board.next_floor_line(y, apple.direction.y, apple.motion.shaft)
	if not line.found:
		var here := CrabbyBasic2D.Choice.new()
		here.kind = CrabbyBasic2D.Point.FLOOR
		here.at = apple.get_feet_position()
		here.cell = apple.cell_here()
		return here
	var dest: float = y + float(apple.direction.y) * distance
	var reached := false
	if apple.direction.y < 0 and dest <= line.value:
		reached = true
	elif apple.direction.y > 0 and dest >= line.value:
		reached = true
	if not reached:
		return CrabbyBasic2D.Choice.new()
	var point := CrabbyBasic2D.Choice.new()
	point.kind = CrabbyBasic2D.Point.FLOOR
	point.at = Vector2(apple.ladder_x(), line.value)
	point.cell = apple.board.feet_cell(point.at)
	return point

func _ladder_choice(apple: CrabbyBasic2D, center: float) -> CrabbyBasic2D.Choice:
	var point := CrabbyBasic2D.Choice.new()
	point.kind = CrabbyBasic2D.Point.LADDER
	point.at = Vector2(center, apple.get_feet_position().y)
	point.cell = apple.board.feet_cell(point.at)
	return point

func _wall_choice(apple: CrabbyBasic2D, x: float) -> CrabbyBasic2D.Choice:
	var point := CrabbyBasic2D.Choice.new()
	point.kind = CrabbyBasic2D.Point.WALL
	point.at = Vector2(x, apple.get_feet_position().y)
	point.cell = apple.board.feet_cell(point.at)
	return point

func _glide(apple: CrabbyBasic2D, distance: float) -> void:
	if apple.direction.y != 0:
		var feet := apple.get_feet_position()
		feet.x = apple.ladder_x()
		feet.y += float(apple.direction.y) * distance
		apple.global_position = feet
		return
	var bounds: Rect2 = apple.board.floor_bounds(apple.motion.floor)
	var left: float = bounds.position.x + CrabbyBasic2D.BODY_HALF
	var right: float = bounds.end.x - CrabbyBasic2D.BODY_HALF
	var x: float = apple.global_position.x + float(apple.direction.x) * distance
	apple.global_position.x = clampf(x, left, right)

func _stop(apple: CrabbyBasic2D, point: CrabbyBasic2D.Choice) -> void:
	if point.kind == CrabbyBasic2D.Point.FLOOR:
		apple.global_position = Vector2(apple.ladder_x(), point.at.y)
	else:
		apple.global_position.x = point.at.x

func _choose(apple: CrabbyBasic2D, point: CrabbyBasic2D.Choice) -> void:
	if point.kind == CrabbyBasic2D.Point.FLOOR:
		apple.motion.floor = apple.board.floor_number(point.cell)
	var pick := _pick(apple, point, _options(apple, point))
	if pick < 0:
		return
	_apply(apple, point, pick)

func _apply(apple: CrabbyBasic2D, point: CrabbyBasic2D.Choice, pick: int) -> void:
	if pick == CrabbyBasic2D.Pick.STRAIGHT:
		return
	if pick == CrabbyBasic2D.Pick.REVERSE:
		apple.direction = -apple.direction
		return
	if pick == CrabbyBasic2D.Pick.UP or pick == CrabbyBasic2D.Pick.DOWN:
		apple.direction = Vector2i.UP if pick == CrabbyBasic2D.Pick.UP else Vector2i.DOWN
		apple.motion.start_climb(point.cell.x, apple.board.shaft_lines(point.cell))
		apple.global_position = Vector2(apple.ladder_x(), apple.get_feet_position().y)
		return
	apple.direction = Vector2i.LEFT if pick == CrabbyBasic2D.Pick.LEFT else Vector2i.RIGHT
	apple.motion.clear_climb()
	apple.motion.floor = apple.board.floor_number(point.cell)

func _options(apple: CrabbyBasic2D, point: CrabbyBasic2D.Choice) -> Array[int]:
	if point.kind == CrabbyBasic2D.Point.WALL:
		var only: Array[int] = [CrabbyBasic2D.Pick.REVERSE]
		return only
	if point.kind == CrabbyBasic2D.Point.FLOOR:
		return _floor_options(apple, point.cell)
	return _ladder_options(apple, point.cell)

func _facing_wall_ladder(apple: CrabbyBasic2D) -> bool:
	if apple.direction.x == 0:
		return false
	var cell: Vector2i = apple.cell_here()
	if not apple.board.is_ladder_cell(cell):
		return false
	if _side_open(apple, cell, apple.direction.x):
		return false
	var center: float = apple.board.cell_x(cell)
	if apple.direction.x < 0:
		return apple.global_position.x <= center
	return apple.global_position.x >= center

func _ladder_options(apple: CrabbyBasic2D, cell: Vector2i) -> Array[int]:
	var options: Array[int] = []
	if _side_open(apple, cell, apple.direction.x):
		options.append(CrabbyBasic2D.Pick.STRAIGHT)
	else:
		options.append(CrabbyBasic2D.Pick.REVERSE)
	var lines: Array[float] = apple.board.shaft_lines(cell)
	var y: float = apple.get_feet_position().y
	if apple.board.next_floor_line(y, -1, lines).found:
		options.append(CrabbyBasic2D.Pick.UP)
	if apple.board.next_floor_line(y, 1, lines).found:
		options.append(CrabbyBasic2D.Pick.DOWN)
	return options

func _floor_options(apple: CrabbyBasic2D, cell: Vector2i) -> Array[int]:
	var options: Array[int] = []
	if apple.board.next_floor_line(apple.get_feet_position().y, apple.direction.y, apple.motion.shaft).found:
		options.append(CrabbyBasic2D.Pick.STRAIGHT)
	else:
		options.append(CrabbyBasic2D.Pick.REVERSE)
	if _side_open(apple, cell, -1):
		options.append(CrabbyBasic2D.Pick.LEFT)
	if _side_open(apple, cell, 1):
		options.append(CrabbyBasic2D.Pick.RIGHT)
	return options

func _side_open(apple: CrabbyBasic2D, cell: Vector2i, side: int) -> bool:
	var neighbor := Vector2i(cell.x + side, cell.y)
	# A hole is not a standing spot, but it is a legal walk. The apple
	# still falls in once it reaches the middle.
	if apple.board.is_hole(neighbor):
		return true
	for spot in apple.board.spots_on_floor(apple.board.floor_number(cell)):
		if spot == neighbor:
			return true
	return false

func _pick(apple: CrabbyBasic2D, point: CrabbyBasic2D.Choice, options: Array[int]) -> int:
	if options.is_empty():
		return -1
	return apple.move.pick(apple, point.kind, options)