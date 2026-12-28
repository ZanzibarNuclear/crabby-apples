class_name ShovelerClimbBasic2D
extends RefCounted

# Ladder grab, climb, and dismount for the Shoveler.

func try_vertical(shoveler: ShovelerBasic2D, dir: Vector2i) -> void:
	if shoveler.board.can_climb(shoveler.get_feet_position(), dir):
		start(shoveler, dir)
	elif shoveler.speed > 0:
		shoveler.rig.climb_intent = dir

func grab(shoveler: ShovelerBasic2D) -> void:
	var rig := shoveler.rig
	if rig.climb_intent == Vector2i.ZERO:
		return
	if shoveler.board.can_climb(shoveler.get_feet_position(), rig.climb_intent):
		start(shoveler, rig.climb_intent)
	elif shoveler.board.is_ladder_cell(shoveler.board.feet_cell(shoveler.get_feet_position())):
		rig.climb_intent = Vector2i.ZERO

func start(shoveler: ShovelerBasic2D, dir: Vector2i) -> void:
	var cell: Vector2i = shoveler.board.feet_cell(shoveler.get_feet_position())
	var rig := shoveler.rig
	rig.climbing = true
	rig.climb_dir = Vector2i.ZERO
	_set_dir(shoveler, dir)
	rig.dismount = Vector2i.ZERO
	rig.climb_intent = Vector2i.ZERO
	shoveler.speed = ShovelerBasic2D.NORMAL_SPEED
	var feet := shoveler.get_feet_position()
	feet.x = _climb_x(shoveler, cell)
	shoveler.global_position = feet
	shoveler.show_pose("climb")
	shoveler.note_first_step()

func tick(shoveler: ShovelerBasic2D, delta: float) -> void:
	if shoveler.just("ui_up") and shoveler.board.can_climb(shoveler.get_feet_position(), Vector2i.UP):
		_set_dir(shoveler, Vector2i.UP)
	elif shoveler.just("ui_down") and shoveler.board.can_climb(shoveler.get_feet_position(), Vector2i.DOWN):
		_set_dir(shoveler, Vector2i.DOWN)
	var rig := shoveler.rig
	if shoveler.just("ui_left"):
		rig.dismount = Vector2i.LEFT
	elif shoveler.just("ui_right"):
		rig.dismount = Vector2i.RIGHT

	var cell: Vector2i = shoveler.board.feet_cell(shoveler.get_feet_position())
	var lines: Array[float] = shoveler.board.shaft_lines(cell)
	if lines.is_empty():
		_finish_facing_front(shoveler, shoveler.get_feet_position().y)
		return

	var feet := shoveler.get_feet_position()
	feet.x = _climb_x(shoveler, cell)
	shoveler.show_pose("climb")

	if rig.dismount != Vector2i.ZERO:
		var behind := shoveler.board.floor_line_behind(feet.y, rig.climb_dir, lines, ShovelerBasic2D.DISMOUNT_PIXELS)
		if behind.found:
			_dismount_at(shoveler, feet.x, behind.value)
			return
		var ahead := shoveler.board.floor_line_ahead(feet.y, rig.climb_dir, lines)
		if not ahead.found:
			_dismount_at(shoveler, feet.x, feet.y)
			return
		_step_toward(shoveler, feet, ahead.value, delta, true)
		return

	var end_line := lines[0] if rig.climb_dir == Vector2i.UP else lines[lines.size() - 1]
	_step_toward(shoveler, feet, end_line, delta, false)

func _climb_x(shoveler: ShovelerBasic2D, cell: Vector2i) -> float:
	return shoveler.board.cell_x(cell) + ShovelerBasic2D.CLIMB_X_NUDGE

func _set_dir(shoveler: ShovelerBasic2D, dir: Vector2i) -> void:
	if shoveler.rig.climb_dir == dir:
		return
	shoveler.rig.climb_dir = dir

func _step_toward(shoveler: ShovelerBasic2D, feet: Vector2, target_y: float, delta: float, get_off: bool) -> void:
	var rig := shoveler.rig
	var next_y: float = feet.y + float(rig.climb_dir.y) * shoveler.speed * delta
	if rig.climb_dir == Vector2i.UP:
		next_y = maxf(next_y, target_y)
	else:
		next_y = minf(next_y, target_y)
	feet.y = next_y
	shoveler.global_position = feet
	if shoveler.is_dead():
		return
	if not is_equal_approx(next_y, target_y):
		return
	if get_off:
		_dismount_at(shoveler, feet.x, target_y)
	else:
		_finish_facing_front(shoveler, target_y)

func _dismount_at(shoveler: ShovelerBasic2D, x: float, floor_y: float) -> void:
	var side := shoveler.rig.dismount
	var rig := shoveler.rig
	rig.climbing = false
	rig.climb_dir = Vector2i.ZERO
	rig.dismount = Vector2i.ZERO
	shoveler.global_position = Vector2(x, floor_y)
	if side == Vector2i.RIGHT:
		shoveler.go_right()
	else:
		shoveler.go_left()
	shoveler.show_pose("carry")

func _finish_facing_front(shoveler: ShovelerBasic2D, floor_y: float) -> void:
	var x := shoveler.get_feet_position().x
	var rig := shoveler.rig
	rig.climbing = false
	rig.climb_dir = Vector2i.ZERO
	rig.dismount = Vector2i.ZERO
	shoveler.speed = 0
	shoveler.global_position = Vector2(x, floor_y)
	shoveler.face_front()