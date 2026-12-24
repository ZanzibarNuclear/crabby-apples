class_name CrabbyHoleBasic2D
extends RefCounted

# Hole, fill, fall, stick, escape, knock-through, stun, and splat.
# The apple still owns the state. This helper moves him through those beats.

func busy(apple: CrabbyBasic2D) -> bool:
	return apple._stuck or apple._escaping or apple._falling or apple._dying or apple._stunned or apple._filling

func tick(apple: CrabbyBasic2D, delta: float) -> void:
	if apple._stuck:
		_tick_stuck(apple, delta)
	elif apple._escaping:
		_climb_out(apple, delta)
	elif apple._falling:
		if apple._dying:
			_death_drop(apple, delta)
		else:
			_drop(apple, delta)
	elif apple._stunned:
		_tick_stun(apple, delta)
	elif apple._filling:
		_fill(apple, delta)

# The hole, partial-1, or partial-2 under his feet, or the next cell when
# that cell is one. A ladder still ahead of him is left for the choice point.
func find_hole(apple: CrabbyBasic2D) -> bool:
	var here := apple.cell_here()
	if apple.board.is_hole(here) or apple.board.is_partial_hole(here):
		apple._hole = here
		return true
	var ahead := Vector2i(here.x + apple.direction.x, here.y)
	if not apple.board.is_hole(ahead) and not apple.board.is_partial_hole(ahead):
		return false
	if _ladder_between(apple, here, ahead):
		return false
	apple._hole = ahead
	return true

func approach(apple: CrabbyBasic2D, distance: float) -> void:
	var hole_x: float = apple.board.cell_x(apple._hole)
	var x: float = apple.global_position.x
	var remaining: float = hole_x - x
	if absf(remaining) <= distance:
		apple.global_position.x = hole_x
		if apple.board.is_hole(apple._hole):
			if hole_taken(apple, apple._hole):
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
	apple._filling = true
	apple._fill_wait = CrabbyBasic2D.FILL_BEAT
	apple.global_position.x = float(apple.board.cell_x(apple._hole))
	apple._floor = apple.board.floor_number(apple._hole)

func begin_fall(apple: CrabbyBasic2D) -> void:
	apple._falling = true
	apple._shaft = []
	apple._column = -1
	apple._fall_x = float(apple.board.cell_x(apple._hole))
	apple.global_position.x = apple._fall_x
	apple._stuck_y = apple.board.floor_line(apple._hole) + CrabbyBasic2D.STUCK_BELOW
	apple._floor = apple.board.floor_number(apple._hole)
	if apple.global_position.y >= apple._stuck_y:
		_stick(apple)

func hurry_escape(apple: CrabbyBasic2D) -> void:
	if not apple._stuck:
		return
	_begin_escape(apple)

func smash_through(apple: CrabbyBasic2D) -> void:
	if not apple._stuck and not apple._escaping:
		return
	apple._stuck = false
	apple._escaping = false
	apple._dying = true
	apple._falling = true
	apple._fall_x = apple.global_position.x
	apple._smash_floor = apple.board.floor_number(apple._hole)
	apple.set_stuck_hitbox(true)

func _ladder_between(apple: CrabbyBasic2D, cell: Vector2i, hole: Vector2i) -> bool:
	if apple.board.shaft_lines(cell).is_empty():
		return false
	var hole_x: float = apple.board.cell_x(hole)
	return apple.board.ladder_between(apple._floor, apple.global_position.x, hole_x).found

func _fill(apple: CrabbyBasic2D, delta: float) -> void:
	apple.global_position.x = float(apple.board.cell_x(apple._hole))
	if apple.board.is_hole(apple._hole):
		apple._filling = false
		begin_fall(apple)
		return
	if not apple.board.is_partial_hole(apple._hole):
		apple._filling = false
		return
	apple._fill_wait -= delta
	if apple._fill_wait > 0.0:
		return
	apple.board.fill_step(apple._hole)
	if apple.board.is_partial_hole(apple._hole):
		apple._fill_wait = CrabbyBasic2D.FILL_BEAT
		return
	apple._filling = false

func _drop(apple: CrabbyBasic2D, delta: float) -> void:
	apple.global_position.x = apple._fall_x
	var dest: float = apple.global_position.y + CrabbyBasic2D.FALL_SPEED * delta
	if dest >= apple._stuck_y:
		_stick(apple)
		return
	apple.global_position.y = dest

func _stick(apple: CrabbyBasic2D) -> void:
	apple.global_position.x = apple._fall_x
	apple.global_position.y = apple._stuck_y
	apple._falling = false
	apple._stuck = true
	apple._wriggle_left = apple.wriggle_time
	apple.set_stuck_hitbox(true)

func _tick_stuck(apple: CrabbyBasic2D, delta: float) -> void:
	apple._wriggle_left -= delta
	if apple._wriggle_left > 0.0:
		return
	_begin_escape(apple)

func _begin_escape(apple: CrabbyBasic2D) -> void:
	apple._stuck = false
	apple._escaping = true
	apple._escape_fills = 0

func _climb_out(apple: CrabbyBasic2D, delta: float) -> void:
	var floor_y: float = apple.board.floor_line(apple._hole)
	apple.global_position.x = float(apple.board.cell_x(apple._hole))
	apple.global_position.y = maxf(floor_y, apple.global_position.y - CrabbyBasic2D.SPEED * delta)
	var risen: float = apple._stuck_y - apple.global_position.y
	var span: float = maxf(apple._stuck_y - floor_y, 1.0)
	var fills_due := 3
	if risen < span:
		fills_due = int(floor(risen / span * 3.0))
	while apple._escape_fills < fills_due:
		apple.board.fill_step(apple._hole)
		apple._escape_fills += 1
	if apple.global_position.y > floor_y:
		return
	apple.board.close_hole(apple._hole)
	apple._escaping = false
	apple.set_stuck_hitbox(false)
	apple._floor = apple.board.floor_number(apple._hole)
	apple.direction = Vector2i.LEFT if randi() % 2 == 0 else Vector2i.RIGHT

func _death_drop(apple: CrabbyBasic2D, delta: float) -> void:
	apple.global_position.x = apple._fall_x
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
		apple.chained.emit()
	_land_knock_through(apple)

func _land_knock_through(apple: CrabbyBasic2D) -> void:
	var fallen := _knock_floors(apple)
	if fallen >= apple.floors_to_splat():
		_splat(apple)
		return
	var here: Vector2i = apple.board.feet_cell(apple.get_feet_position())
	if apple.board.is_hole(here):
		return
	_begin_stun(apple)

func _knock_floors(apple: CrabbyBasic2D) -> int:
	var land_floor: int = apple.board.floor_number(apple.board.feet_cell(apple.get_feet_position()))
	return apple._smash_floor - land_floor

func _begin_stun(apple: CrabbyBasic2D) -> void:
	apple._falling = false
	apple._dying = false
	apple._stunned = true
	apple._stun_left = CrabbyBasic2D.STUN_TIME
	apple.set_stuck_hitbox(false)
	apple._shaft = []
	apple._column = -1
	apple._floor = apple.board.floor_number(apple.board.feet_cell(apple.get_feet_position()))
	if apple.direction.y != 0:
		apple.direction = Vector2i.LEFT if randi() % 2 == 0 else Vector2i.RIGHT

func _tick_stun(apple: CrabbyBasic2D, delta: float) -> void:
	apple._stun_left -= delta
	if apple._stun_left > 0.0:
		return
	apple._stunned = false
	var here := apple.cell_here()
	if apple.board.is_hole(here):
		apple._hole = here
		begin_fall(apple)
		return
	if apple.board.is_partial_hole(here):
		apple._hole = here
		begin_fill(apple)

func _fill_passed_holes(apple: CrabbyBasic2D) -> void:
	var bounds: Rect2i = apple.board.used_cells()
	for y in range(apple._hole.y, bounds.position.y + bounds.size.y):
		var hole := Vector2i(apple._hole.x, y)
		if apple.board.is_hole(hole) and apple.global_position.y >= apple.board.floor_line(hole) + CrabbyBasic2D.STUCK_BELOW:
			apple.board.close_hole(hole)

func _stuck_apple_below(apple: CrabbyBasic2D) -> CrabbyBasic2D:
	var bounds: Rect2i = apple.board.used_cells()
	for y in range(apple._hole.y + 1, bounds.position.y + bounds.size.y):
		for other in apple.live_apples():
			if other != apple and other.is_stuck() and other.hole_cell() == Vector2i(apple._hole.x, y):
				return other
	return null

func _splat(apple: CrabbyBasic2D) -> void:
	apple._falling = false
	apple._dying = true
	apple.set_stuck_hitbox(false)
	apple.get_node("AnimatedSprite2D").play("splat")
	apple.splatted.emit()
