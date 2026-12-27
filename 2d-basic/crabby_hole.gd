class_name CrabbyHoleBasic2D
extends RefCounted

# Hole, fill, fall, stick, escape, knock-through, stun, and splat.
# The apple still owns the state. This helper moves him through those beats.

func busy(apple: CrabbyBasic2D) -> bool:
	var m := apple.motion
	return m.stuck or m.escaping or m.falling or m.dying or m.stunned or m.filling

func tick(apple: CrabbyBasic2D, delta: float) -> void:
	var m := apple.motion
	if m.stuck:
		_tick_stuck(apple, delta)
	elif m.escaping:
		_climb_out(apple, delta)
	elif m.falling:
		if m.dying:
			_death_drop(apple, delta)
		else:
			_drop(apple, delta)
	elif m.stunned:
		_tick_stun(apple, delta)
	elif m.filling:
		_fill(apple, delta)

# The hole, partial-1, or partial-2 under his feet, or the next cell when
# that cell is one. A ladder still ahead of him is left for the choice point.
func find_hole(apple: CrabbyBasic2D) -> bool:
	var here := apple.cell_here()
	if apple.board.is_hole(here) or apple.board.is_partial_hole(here):
		apple.motion.hole = here
		return true
	var ahead := Vector2i(here.x + apple.direction.x, here.y)
	if not apple.board.is_hole(ahead) and not apple.board.is_partial_hole(ahead):
		return false
	if _ladder_between(apple, here, ahead):
		return false
	apple.motion.hole = ahead
	return true

func approach(apple: CrabbyBasic2D, distance: float) -> void:
	var hole_x: float = apple.board.cell_x(apple.motion.hole)
	var x: float = apple.global_position.x
	var remaining: float = hole_x - x
	if absf(remaining) <= distance:
		apple.global_position.x = hole_x
		if apple.board.is_hole(apple.motion.hole):
			if hole_taken(apple, apple.motion.hole):
				apple.direction = -apple.direction
				return
			begin_fall(apple)
		else:
			begin_fill(apple)
		return
	apple.global_position.x = x + signf(remaining) * distance

func hole_taken(apple: CrabbyBasic2D, cell: Vector2i) -> bool:
	for other in apple.live_apples():
		if other == apple:
			continue
		if other.hole_cell() != cell:
			continue
		if other.is_stuck() or other.is_escaping() or (other.is_falling() and not other.is_dying()):
			return true
	return false

func begin_fill(apple: CrabbyBasic2D) -> void:
	var m := apple.motion
	m.filling = true
	m.fill_wait = CrabbyBasic2D.FILL_BEAT
	apple.global_position.x = float(apple.board.cell_x(m.hole))
	m.floor = apple.board.floor_number(m.hole)
	PlayLog.apple_event("fill_start", apple, {"cell": m.hole})

func begin_fall(apple: CrabbyBasic2D) -> void:
	var m := apple.motion
	m.falling = true
	m.clear_climb()
	m.fall_x = float(apple.board.cell_x(m.hole))
	apple.global_position.x = m.fall_x
	m.stuck_y = apple.board.floor_line(m.hole) + CrabbyBasic2D.STUCK_BELOW
	m.floor = apple.board.floor_number(m.hole)
	PlayLog.apple_event("hole_enter", apple, {"cell": m.hole})
	if apple.global_position.y >= m.stuck_y:
		_stick(apple)

func hurry_escape(apple: CrabbyBasic2D) -> void:
	if not apple.motion.stuck:
		return
	_begin_escape(apple)

func smash_through(apple: CrabbyBasic2D) -> void:
	var m := apple.motion
	if not m.stuck and not m.escaping:
		return
	m.stuck = false
	m.escaping = false
	m.dying = true
	m.falling = true
	m.fall_x = apple.global_position.x
	m.smash_floor = apple.board.floor_number(m.hole)
	apple.set_stuck_hitbox(true)
	PlayLog.apple_event("knock_through", apple, {"cell": m.hole, "smash_floor": m.smash_floor})

func _ladder_between(apple: CrabbyBasic2D, cell: Vector2i, hole: Vector2i) -> bool:
	if apple.board.shaft_lines(cell).is_empty():
		return false
	var hole_x: float = apple.board.cell_x(hole)
	return apple.board.ladder_between(apple.motion.floor, apple.global_position.x, hole_x).found

func _fill(apple: CrabbyBasic2D, delta: float) -> void:
	var m := apple.motion
	apple.global_position.x = float(apple.board.cell_x(m.hole))
	if apple.board.is_hole(m.hole):
		m.filling = false
		begin_fall(apple)
		return
	if not apple.board.is_partial_hole(m.hole):
		m.filling = false
		return
	m.fill_wait -= delta
	if m.fill_wait > 0.0:
		return
	apple.board.fill_step(m.hole)
	if apple.board.is_partial_hole(m.hole):
		m.fill_wait = CrabbyBasic2D.FILL_BEAT
		return
	m.filling = false

func _drop(apple: CrabbyBasic2D, delta: float) -> void:
	var m := apple.motion
	apple.global_position.x = m.fall_x
	var dest: float = apple.global_position.y + CrabbyBasic2D.FALL_SPEED * delta
	if dest >= m.stuck_y:
		_stick(apple)
		return
	apple.global_position.y = dest

func _stick(apple: CrabbyBasic2D) -> void:
	var m := apple.motion
	apple.global_position.x = m.fall_x
	apple.global_position.y = m.stuck_y
	m.falling = false
	m.stuck = true
	m.wriggle_left = apple.wriggle_time
	apple.set_stuck_hitbox(true)
	PlayLog.apple_event("catch", apple, {"cell": m.hole})

func _tick_stuck(apple: CrabbyBasic2D, delta: float) -> void:
	apple.motion.wriggle_left -= delta
	if apple.motion.wriggle_left > 0.0:
		return
	_begin_escape(apple)

func _begin_escape(apple: CrabbyBasic2D) -> void:
	var m := apple.motion
	m.stuck = false
	m.escaping = true
	m.escape_fills = 0

func _climb_out(apple: CrabbyBasic2D, delta: float) -> void:
	var m := apple.motion
	var floor_y: float = apple.board.floor_line(m.hole)
	apple.global_position.x = float(apple.board.cell_x(m.hole))
	apple.global_position.y = maxf(floor_y, apple.global_position.y - CrabbyBasic2D.SPEED * delta)
	var risen: float = m.stuck_y - apple.global_position.y
	var span: float = maxf(m.stuck_y - floor_y, 1.0)
	var fills_due := 3
	if risen < span:
		fills_due = int(floor(risen / span * 3.0))
	while m.escape_fills < fills_due:
		apple.board.fill_step(m.hole)
		m.escape_fills += 1
	if apple.global_position.y > floor_y:
		return
	apple.board.close_hole(m.hole)
	m.escaping = false
	apple.set_stuck_hitbox(false)
	m.floor = apple.board.floor_number(m.hole)
	apple.direction = Vector2i.LEFT if randi() % 2 == 0 else Vector2i.RIGHT
	PlayLog.apple_event("climb_out", apple, {"cell": m.hole})

func _death_drop(apple: CrabbyBasic2D, delta: float) -> void:
	var m := apple.motion
	apple.global_position.x = m.fall_x
	var caught := _stuck_apple_below(apple)
	var land_y: float = apple.board.landing_line(apple.get_feet_position())
	if caught != null and caught.hole_floor_y() < land_y:
		land_y = caught.hole_floor_y()
	var dest: float = apple.global_position.y + CrabbyBasic2D.FALL_SPEED * delta
	if dest < land_y:
		apple.global_position.y = dest
		_fill_passed_holes(apple)
		return
	apple.global_position.y = land_y
	_fill_passed_holes(apple)
	if caught != null and is_equal_approx(land_y, caught.hole_floor_y()):
		caught.smash_through()
		apple.board.close_hole(caught.hole_cell())
		PlayLog.apple_event("chain", apple, {"onto": PlayLog.apple_fields(caught).get("apple", ""), "cell": caught.hole_cell()})
		apple.chained.emit()
	_land_knock_through(apple)

func _land_knock_through(apple: CrabbyBasic2D) -> void:
	var fallen := _knock_floors(apple)
	PlayLog.apple_event("knock_land", apple, {"fallen": fallen})
	if fallen >= apple.floors_to_splat():
		_splat(apple)
		return
	var here: Vector2i = apple.board.feet_cell(apple.get_feet_position())
	if apple.board.is_hole(here):
		return
	_begin_stun(apple)

func _knock_floors(apple: CrabbyBasic2D) -> int:
	var land_floor: int = apple.board.floor_number(apple.board.feet_cell(apple.get_feet_position()))
	return apple.motion.smash_floor - land_floor

func _begin_stun(apple: CrabbyBasic2D) -> void:
	var m := apple.motion
	m.falling = false
	m.dying = false
	m.stunned = true
	m.stun_left = CrabbyBasic2D.STUN_TIME
	apple.set_stuck_hitbox(false)
	m.clear_climb()
	m.floor = apple.board.floor_number(apple.board.feet_cell(apple.get_feet_position()))
	if apple.direction.y != 0:
		apple.direction = Vector2i.LEFT if randi() % 2 == 0 else Vector2i.RIGHT
	PlayLog.apple_event("stun", apple)

func _tick_stun(apple: CrabbyBasic2D, delta: float) -> void:
	var m := apple.motion
	m.stun_left -= delta
	if m.stun_left > 0.0:
		return
	m.stunned = false
	PlayLog.apple_event("stun_end", apple)
	var here := apple.cell_here()
	if apple.board.is_hole(here):
		m.hole = here
		begin_fall(apple)
		return
	if apple.board.is_partial_hole(here):
		m.hole = here
		begin_fill(apple)

func _fill_passed_holes(apple: CrabbyBasic2D) -> void:
	var m := apple.motion
	var bounds: Rect2i = apple.board.used_cells()
	for y in range(m.hole.y, bounds.position.y + bounds.size.y):
		var hole := Vector2i(m.hole.x, y)
		if apple.board.is_hole(hole) and apple.global_position.y >= apple.board.floor_line(hole) + CrabbyBasic2D.STUCK_BELOW:
			apple.board.close_hole(hole)
			PlayLog.board_event("hole_restore", apple.board, hole)

func _stuck_apple_below(apple: CrabbyBasic2D) -> CrabbyBasic2D:
	var m := apple.motion
	var bounds: Rect2i = apple.board.used_cells()
	for y in range(m.hole.y + 1, bounds.position.y + bounds.size.y):
		for other in apple.live_apples():
			if other != apple and other.is_stuck() and other.hole_cell() == Vector2i(m.hole.x, y):
				return other
	return null

func _splat(apple: CrabbyBasic2D) -> void:
	var m := apple.motion
	m.falling = false
	m.dying = true
	apple.set_stuck_hitbox(false)
	apple.play_splat_animation()
	apple.splatted.emit()