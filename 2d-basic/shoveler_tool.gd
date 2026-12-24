class_name ShovelerToolBasic2D
extends RefCounted

# Line up on a brick, then dig or smash it one scoop at a time.

func hold(shoveler: ShovelerBasic2D) -> bool:
	if shoveler.get_node("ShovelTimer").is_stopped():
		return false
	if shoveler.just("ui_left") or shoveler.just("ui_right"):
		stop(shoveler)
		return false
	return true

func give_up_lineup(shoveler: ShovelerBasic2D) -> bool:
	if shoveler.just("ui_left") or shoveler.just("ui_right"):
		shoveler._lining_up = false
		return true
	return false

func begin_lineup(shoveler: ShovelerBasic2D, opening: bool) -> bool:
	if shoveler.direction.y != 0:
		return false
	var feet := shoveler.get_feet_position()
	var here: Vector2i = shoveler.board.feet_cell(feet)
	var width: float = shoveler.board.tile_width()
	var target: Vector2i = here
	var found: bool = _into_tile(shoveler, feet.x, here) < width * ShovelerBasic2D.LINEUP_FRACTION and _can_work(shoveler, here, opening)
	if not found:
		target = here + shoveler.direction
		var bounds: Rect2i = shoveler.board.used_cells()
		while bounds.has_point(target):
			if _can_work(shoveler, target, opening):
				found = true
				break
			target += shoveler.direction
	if not found:
		return false
	shoveler._lining_up = true
	shoveler._lineup_x = stand_x(shoveler, target)
	shoveler._lineup_opening = opening
	shoveler.speed = 0
	shoveler._climb_intent = Vector2i.ZERO
	shoveler.get_node("ShovelerSprite").flip_h = shoveler.direction == Vector2i.RIGHT
	shoveler.show_pose("carry")
	if abs(feet.x - shoveler._lineup_x) <= 0.5:
		finish_lineup(shoveler)
	return true

func step_lineup(shoveler: ShovelerBasic2D, delta: float) -> void:
	shoveler.show_pose("carry")
	var feet := shoveler.get_feet_position()
	var dx: float = shoveler._lineup_x - feet.x
	var move: Vector2i = Vector2i.RIGHT if dx > 0.0 else Vector2i.LEFT
	var ahead := feet + Vector2(move)
	var slow: bool = shoveler.board.is_partial_hole(shoveler.board.feet_cell(feet)) or shoveler.board.is_partial_hole(shoveler.board.feet_cell(ahead))
	var rate: float = ShovelerBasic2D.DIRT_WALK_SPEED if slow else ShovelerBasic2D.NORMAL_SPEED
	var step: float = rate * delta
	if abs(dx) <= step:
		feet.x = shoveler._lineup_x
		shoveler.global_position = feet
		finish_lineup(shoveler)
		return
	feet.x += sign(dx) * step
	if shoveler.board.hole_gap(feet):
		shoveler._lining_up = false
		shoveler.start_fall(shoveler.board.cell_x(shoveler.board.feet_cell(feet)))
		return
	shoveler.global_position = feet

func finish_lineup(shoveler: ShovelerBasic2D) -> void:
	shoveler._lining_up = false
	var cell: Vector2i = shoveler.board.target_cell(shoveler.get_feet_position(), shoveler.direction)
	var scoops: int = shoveler.board.scoops_left(cell, shoveler._lineup_opening)
	if scoops <= 0:
		return
	if shoveler._lineup_opening:
		start_shovel(shoveler, shoveler.dig, scoops)
	else:
		start_shovel(shoveler, shoveler.smash, scoops)

func start_shovel(shoveler: ShovelerBasic2D, shovel_signal: Signal, steps: int) -> void:
	shoveler._shovel_signal = shovel_signal
	shoveler._scoops_left = steps
	shoveler.speed = 0
	_begin_swing(shoveler)
	shoveler.get_node("ShovelerSprite").play("shovel")
	shoveler.get_node("ShovelTimer").start()

func stop(shoveler: ShovelerBasic2D) -> void:
	shoveler.get_node("ShovelTimer").stop()
	shoveler._scoops_left = 0
	shoveler.get_node("ShovelerSprite").flip_h = shoveler.direction == Vector2i.RIGHT
	shoveler.show_pose("carry")

func on_timeout(shoveler: ShovelerBasic2D) -> void:
	shoveler._shovel_signal.emit()
	shoveler._scoops_left -= 1
	if shoveler._scoops_left > 0:
		_begin_swing(shoveler)
		return
	stop(shoveler)

func stand_x(shoveler: ShovelerBasic2D, cell: Vector2i) -> float:
	var left: float = _cell_left(shoveler, cell)
	if shoveler.direction == Vector2i.RIGHT:
		return left - ShovelerBasic2D.LINEUP_INSET
	return left + shoveler.board.tile_width() + ShovelerBasic2D.LINEUP_INSET

func _can_work(shoveler: ShovelerBasic2D, cell: Vector2i, opening: bool) -> bool:
	if shoveler.board.scoops_left(cell, opening) <= 0:
		return false
	return shoveler.board.is_walkable(Vector2(stand_x(shoveler, cell), shoveler.get_feet_position().y))

func _cell_left(shoveler: ShovelerBasic2D, cell: Vector2i) -> float:
	return shoveler.board.cell_x(cell) - shoveler.board.tile_width() * 0.5

func _into_tile(shoveler: ShovelerBasic2D, feet_x: float, cell: Vector2i) -> float:
	var left: float = _cell_left(shoveler, cell)
	if shoveler.direction == Vector2i.RIGHT:
		return feet_x - left
	return left + shoveler.board.tile_width() - feet_x

func _begin_swing(shoveler: ShovelerBasic2D) -> void:
	if shoveler._lineup_opening:
		shoveler.dig_began.emit()
	else:
		shoveler.smash_began.emit()
