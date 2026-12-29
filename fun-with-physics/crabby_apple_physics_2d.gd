class_name CrabbyAppleFunPhysics2D
extends RigidBody2D

enum Pick { STRAIGHT, REVERSE, UP, DOWN, LEFT, RIGHT }
enum Point { NONE, LADDER, FLOOR, WALL }

const SPEED := 20.0
const CENTER_PULL := 12.0
const FLOOR_SLACK := 1.0
const FILL_BEAT := 0.6
const FILL_CENTER_SLACK := 2.0
const STUN_TIME := 1.0
# Fun With Physics fall acceleration. Project default stays 980 for 2D Physics.
const GRAVITY := 600.0
# Temporary debug: an unstuck apple that stops moving is a bug.
const DEBUG_STALL_FRAMES := 12
const DEBUG_STALL_PIXELS := 0.5

var direction := Vector2i.RIGHT
var speed := SPEED
var move: AppleMoveFunPhysics2D = RandomMoveFunPhysics2D.new()
var board: Node2D
var caught := false
var falling := false
var dying := false
var stunned := false
var splatted := false
var halted := false
var waiting := true
var smash_floor := 0
var _stun_left := 0.0
var _climb_column := -1
var _floor_row := -1
var _hole := Vector2i(-1, -1)
var _held_floor := Vector2i(-1, -1)
var _seen_x := 0.0
var _seen_ready := false
var _filling := false
var _fill_wait := 0.0
var _fill_cell := Vector2i(-1, -1)
var _fill_approach := false
var _fill_dir := Vector2i.ZERO
var _bounce_left := 0.0
var _debug_stall_frames := 0
var _debug_stall_pos := Vector2.ZERO
var _debug_stall_reported := false
var _log_drop_hole := Vector2i(-1, -1)
var _log_miss_hole := Vector2i(-1, -1)
var _log_floor := -999

func _ready() -> void:
	add_to_group("apple")
	_apply_fun_gravity()
	if direction == Vector2i.ZERO:
		direction = Vector2i.LEFT if randi() % 2 == 0 else Vector2i.RIGHT

func begin() -> void:
	waiting = false

# Test hook. Gameplay never calls this. The apple walks and climbs toward
# cell, using SeekMoveFunPhysics2D. A hole is a legal target.
func steer_to(cell: Vector2i) -> void:
	var seek := move as SeekMoveFunPhysics2D
	if seek == null:
		seek = SeekMoveFunPhysics2D.new()
		move = seek
	seek.go_to(cell)
	seek.tick(self)

func resume_after_escape() -> void:
	caught = false
	falling = false
	dying = false
	stunned = false
	halted = false
	waiting = false
	speed = SPEED
	move.resume(self)
	_hole = Vector2i(-1, -1)
	_floor_row = -1
	_seen_x = feet_position().x
	_seen_ready = true
	_filling = false
	_fill_approach = false
	_fill_cell = Vector2i(-1, -1)
	linear_velocity = Vector2.ZERO
	angular_velocity = 0.0

func splat_points() -> int:
	return 10

func floors_to_splat() -> int:
	return 1

func is_harmless() -> bool:
	if caught or falling or dying or stunned or splatted or halted:
		return true
	# Contact is checked from the previous physics step, before this apple
	# records the drop. Feet in the hole gap mean the apple is falling in.
	if _over_hole_gap() or _dropping_into_hole():
		return true
	var game := get_parent()
	if game != null and game.has_method("apple_is_escaping"):
		return game.apple_is_escaping(self)
	return false

func touching_shoveler() -> bool:
	for body in get_colliding_bodies():
		if body is CollisionObject2D and body.is_in_group("shoveler"):
			return _overlaps_body(body as CollisionObject2D)
	return false

func _overlaps_body(body: CollisionObject2D) -> bool:
	var space := get_world_2d().direct_space_state
	if space == null:
		return true
	for owner_id in get_shape_owners():
		if is_shape_owner_disabled(owner_id):
			continue
		var owner_transform := global_transform * shape_owner_get_transform(owner_id)
		for shape_index in shape_owner_get_shape_count(owner_id):
			var query := PhysicsShapeQueryParameters2D.new()
			query.shape = shape_owner_get_shape(owner_id, shape_index)
			query.transform = owner_transform
			query.collision_mask = collision_mask
			query.collide_with_bodies = true
			query.exclude = [get_rid()]
			for hit in space.intersect_shape(query, 8):
				if hit.get("collider") == body:
					return true
	return false

func halt() -> void:
	halted = true
	speed = 0.0
	linear_velocity = Vector2.ZERO
	angular_velocity = 0.0
	PlayLog.apple_event("halt", self)

func eat_shoveler() -> void:
	halt()
	_sprite().rotation = -PI / 2.0
	PlayLog.apple_event("death_pose", self)

func begin_stun() -> void:
	stunned = true
	dying = false
	falling = false
	caught = false
	_stun_left = STUN_TIME
	_hole = Vector2i(-1, -1)
	_floor_row = -1
	speed = 0.0
	linear_velocity = Vector2.ZERO
	angular_velocity = 0.0
	if direction.y != 0:
		stop_climb()
		direction = Vector2i.LEFT if randi() % 2 == 0 else Vector2i.RIGHT
	_sprite().rotation = 0.0
	_sprite().play("default")
	PlayLog.apple_event("stun", self)

func shoveler() -> ShovelerFunPhysics2D:
	var game := get_parent()
	if game == null:
		return null
	return game.get("shoveler") as ShovelerFunPhysics2D

func face(way: Vector2i) -> void:
	if way.x < 0:
		direction = Vector2i.LEFT
	else:
		direction = Vector2i.RIGHT

func _apply_fun_gravity() -> void:
	var world := float(ProjectSettings.get_setting("physics/2d/default_gravity", 980.0))
	gravity_scale = 0.0 if world == 0.0 else GRAVITY / world

func climbing() -> bool:
	return direction.y != 0

func climb_column() -> int:
	if _climb_column >= 0:
		return _climb_column
	if board == null:
		return feet_cell().x
	return board.feet_cell(feet_position()).x

func climb_shaft() -> Array[float]:
	if board == null:
		var none: Array[float] = []
		return none
	return board.shaft_feet_lines(board.ladder_cell_near(feet_position(), climb_column()))

func feet_cell() -> Vector2i:
	if board == null:
		return Vector2i(-1, -1)
	return board.feet_cell(feet_position())

func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:
	if splatted or stunned or halted or waiting:
		state.linear_velocity = Vector2.ZERO
		state.angular_velocity = 0.0
		return
	if caught or falling or dying:
		var held := state.linear_velocity
		held.x = 0.0
		state.linear_velocity = held
		return
	if climbing():
		_climb_forces(state)
		if _bounce_apples(state):
			_climb_forces(state)
		return
	if _filling:
		var stopped := state.linear_velocity
		stopped.x = 0.0
		state.linear_velocity = stopped
		return
	if _bounce_apples(state):
		var bounced := state.linear_velocity
		bounced.x = float(direction.x) * speed
		state.linear_velocity = bounced
		return
	for index in state.get_contact_count():
		var collider := state.get_contact_collider_object(index)
		if collider != null and collider.is_in_group("shoveler"):
			continue
		if collider != null and collider.is_in_group("apple"):
			continue
		var normal := state.get_contact_local_normal(index)
		if normal.x * float(direction.x) < -0.7:
			direction.x = -direction.x
			_seen_x = global_position.x
			break
	var velocity := state.linear_velocity
	velocity.x = float(direction.x) * speed
	state.linear_velocity = velocity

func _physics_process(delta: float) -> void:
	_debug_check_stall()
	if _bounce_left > 0.0:
		_bounce_left -= delta
	if caught or falling or dying or splatted or halted or waiting:
		return
	if board == null:
		var game := get_parent()
		if game != null:
			board = game.board
	if board == null:
		return
	if stunned:
		_tick_stun(delta)
		return
	if _filling:
		_tick_fill(delta)
		return
	move.tick(self)
	if climbing():
		_climb_choice()
		_note_floor()
		return
	if _try_partial():
		return
	_walk_choice()
	if climbing():
		_note_floor()
		return
	if _turn_from_taken_hole():
		return
	_try_hole()
	_note_hole_drop()
	_note_floor()

func start_climb(column: int, dir: int) -> void:
	_climb_column = column
	direction = Vector2i.UP if dir < 0 else Vector2i.DOWN
	PlayLog.apple_event("climb_start", self, {"column": column})
	_held_floor = Vector2i(-1, -1)
	speed = SPEED
	gravity_scale = 0.0
	_set_floor_pass(true)

func stop_climb() -> void:
	if _climb_column >= 0:
		PlayLog.apple_event("climb_end", self)
	_climb_column = -1
	_apply_fun_gravity()
	_set_floor_pass(false)
	_seen_x = feet_position().x
	_seen_ready = true
	_held_floor = Vector2i(-1, -1)

func feet_position() -> Vector2:
	var legs := get_node("CollisionLegs") as CollisionShape2D
	return global_position + Vector2(0, legs.position.y + legs.shape.get_rect().end.y)

func body_top() -> float:
	var body := get_node("CollisionBody") as CollisionPolygon2D
	var top := body.polygon[0].y
	for point in body.polygon:
		top = minf(top, point.y)
	return global_position.y + top

func play_splat() -> void:
	splatted = true
	falling = false
	dying = false
	stunned = false
	caught = false
	halted = false
	speed = 0.0
	linear_velocity = Vector2.ZERO
	angular_velocity = 0.0
	freeze = true
	var sprite := _sprite()
	if not sprite.animation_finished.is_connected(_on_splat_finished):
		sprite.animation_finished.connect(_on_splat_finished)
	sprite.play("splat")

func _on_splat_finished() -> void:
	queue_free()

func _sprite() -> AnimatedSprite2D:
	return get_node("Sprite") as AnimatedSprite2D

func _can_bounce() -> bool:
	return not (caught or falling or dying or stunned or splatted or halted or waiting or _filling)

func _bounce_apples(state: PhysicsDirectBodyState2D) -> bool:
	if _bounce_left > 0.0 or not _can_bounce():
		return false
	for index in state.get_contact_count():
		var other := state.get_contact_collider_object(index) as CrabbyAppleFunPhysics2D
		if other == null or other == self:
			continue
		if other.caught or (other.get_parent() != null and other.get_parent().has_method("apple_is_escaping") and other.get_parent().apple_is_escaping(other)):
			_reverse_from(other, state)
			_bounce_left = 0.2
			return true
		if not other._can_bounce():
			continue
		_reverse_from(other, state)
		_bounce_left = 0.2
		return true
	return false

func _reverse_from(other: CrabbyAppleFunPhysics2D, state: PhysicsDirectBodyState2D) -> void:
	if climbing():
		direction = Vector2i.DOWN if direction.y < 0 else Vector2i.UP
		_held_floor = Vector2i(-1, -1)
		var push_y := -2.0 if other.global_position.y >= global_position.y else 2.0
		state.transform.origin.y += push_y
		return
	direction.x = -direction.x if direction.x != 0 else -1
	_seen_x = global_position.x
	var push_x := -2.0 if other.global_position.x >= global_position.x else 2.0
	state.transform.origin.x += push_x

func _climb_forces(state: PhysicsDirectBodyState2D) -> void:
	var velocity := state.linear_velocity
	velocity.y = float(direction.y) * SPEED
	if board != null and _climb_column >= 0:
		var target_x: float = board.cell_center(Vector2i(_climb_column, 0)).x
		velocity.x = clampf((target_x - state.transform.origin.x) * CENTER_PULL, -SPEED, SPEED)
	else:
		velocity.x = 0.0
	state.linear_velocity = velocity

func _climb_choice() -> void:
	var feet := feet_position()
	var next: Vector2i = board.next_shaft_cell(feet, direction.y, _climb_column)
	if next.x < 0:
		_choose(Point.FLOOR, board.ladder_cell_near(feet, _climb_column))
		return
	var line: float = board.climb_feet_y(next)
	var reached := false
	if direction.y < 0 and feet.y <= line + FLOOR_SLACK:
		reached = true
	elif direction.y > 0 and feet.y >= line - FLOOR_SLACK:
		reached = true
	if not reached:
		return
	if _held_floor == next:
		return
	_held_floor = next
	_choose(Point.FLOOR, next)

func _walk_choice() -> void:
	var feet := feet_position()
	if not _seen_ready:
		_seen_x = feet.x
		_seen_ready = true
	else:
		var row: int = board.feet_cell(feet).y
		var center: float = board.ladder_center_between(row, _seen_x, feet.x)
		_seen_x = feet.x
		if center != INF:
			var column := int(floor(center / 32.0))
			var crossed: Vector2i = board.ladder_cell_near(Vector2(center, feet.y), column)
			if crossed.x >= 0:
				_choose(Point.LADDER, crossed)
				return
	_choose_if_facing_wall_ladder()

func _choose_if_facing_wall_ladder() -> void:
	if direction.x == 0:
		return
	var feet := feet_position()
	var cell: Vector2i = board.feet_cell(feet)
	if not board.is_ladder_cell(cell):
		return
	if board.can_walk(Vector2i(cell.x + direction.x, cell.y)):
		return
	var center: float = board.cell_center(cell).x
	if direction.x < 0 and feet.x > center:
		return
	if direction.x > 0 and feet.x < center:
		return
	_choose(Point.LADDER, cell)

func _choose(point: Point, cell: Vector2i) -> void:
	var pick := move.pick(self, point, _options(point, cell))
	if pick < 0:
		return
	_apply(cell, pick)

func _options(point: Point, cell: Vector2i) -> Array[int]:
	if point == Point.FLOOR:
		return _floor_options(cell)
	return _ladder_options(cell)

func _ladder_options(cell: Vector2i) -> Array[int]:
	var options: Array[int] = []
	if direction.x != 0 and not board.can_walk(Vector2i(cell.x + direction.x, cell.y)):
		options.append(Pick.REVERSE)
	else:
		options.append(Pick.STRAIGHT)
	var feet := feet_position()
	if board.next_shaft_cell(feet, -1, cell.x).x >= 0:
		options.append(Pick.UP)
	if board.next_shaft_cell(feet, 1, cell.x).x >= 0:
		options.append(Pick.DOWN)
	return options

func _floor_options(cell: Vector2i) -> Array[int]:
	var options: Array[int] = []
	var at := Vector2(feet_position().x, board.climb_feet_y(cell))
	if board.next_shaft_cell(at, direction.y, _climb_column).x >= 0:
		options.append(Pick.STRAIGHT)
	else:
		options.append(Pick.REVERSE)
	if board.can_walk(Vector2i(cell.x - 1, cell.y)):
		options.append(Pick.LEFT)
	if board.can_walk(Vector2i(cell.x + 1, cell.y)):
		options.append(Pick.RIGHT)
	return options

func _apply(cell: Vector2i, pick: int) -> void:
	if pick == Pick.STRAIGHT:
		return
	if pick == Pick.REVERSE:
		direction = -direction
		return
	if pick == Pick.UP or pick == Pick.DOWN:
		start_climb(cell.x, -1 if pick == Pick.UP else 1)
		return
	stop_climb()
	direction = Vector2i.LEFT if pick == Pick.LEFT else Vector2i.RIGHT
	speed = SPEED

func _set_floor_pass(pass_through: bool) -> void:
	if board == null:
		return
	for span in board.floor_bodies():
		if pass_through:
			add_collision_exception_with(span)
		else:
			remove_collision_exception_with(span)

func _try_partial() -> bool:
	if not _fill_approach:
		var found := _find_partial()
		if found.x < 0:
			return false
		_fill_cell = found
		_fill_approach = true
		_fill_dir = direction
	var target_x: float = board.cell_center(_fill_cell).x
	if absf(global_position.x - target_x) <= FILL_CENTER_SLACK:
		_begin_fill()
		return true
	direction = Vector2i.RIGHT if target_x > global_position.x else Vector2i.LEFT
	speed = SPEED
	_seen_x = feet_position().x
	return true

func _find_partial() -> Vector2i:
	var here: Vector2i = feet_cell()
	if board.is_partial_hole(here):
		return here
	var ahead := Vector2i(here.x + direction.x, here.y)
	if not board.is_partial_hole(ahead):
		return Vector2i(-1, -1)
	if board.ladder_center_between(here.y, global_position.x, board.cell_center(ahead).x) != INF:
		return Vector2i(-1, -1)
	return ahead

func _begin_fill() -> void:
	_filling = true
	_fill_approach = false
	_fill_wait = FILL_BEAT
	speed = 0.0
	linear_velocity.x = 0.0
	PlayLog.apple_event("fill_start", self, {"cell": _fill_cell})

func _tick_fill(delta: float) -> void:
	if board.is_hole(_fill_cell) or not board.is_partial_hole(_fill_cell):
		_finish_fill()
		return
	_fill_wait -= delta
	if _fill_wait > 0.0:
		return
	board.fill(_fill_cell)
	if board.is_partial_hole(_fill_cell):
		_fill_wait = FILL_BEAT
		return
	_finish_fill()

func _tick_stun(delta: float) -> void:
	_stun_left -= delta
	if _stun_left > 0.0:
		return
	stunned = false
	speed = SPEED
	PlayLog.apple_event("stun_end", self)
	var here: Vector2i = feet_cell()
	var game := get_parent()
	if board.is_hole(here):
		if game != null and game.has_method("hole_has_cup") and game.hole_has_cup(here):
			direction = -direction if direction.x != 0 else Vector2i.LEFT
			return
		if game != null and game.has_method("catch_apple"):
			caught = true
			game.catch_apple(self, here)
		return
	if board.is_partial_hole(here):
		_fill_cell = here
		_fill_dir = direction
		_begin_fill()

func _finish_fill() -> void:
	_filling = false
	_fill_approach = false
	speed = SPEED
	if _fill_dir != Vector2i.ZERO:
		direction = _fill_dir
	_fill_dir = Vector2i.ZERO
	_seen_x = feet_position().x
	_seen_ready = true

func _try_hole() -> void:
	var game := get_parent()
	if game == null or not game.has_method("catch_apple"):
		return
	_remember_floor()
	_remember_hole()
	if not _hole_is_live():
		return
	if not board.hole_gap(global_position, _hole):
		return
	if absf(global_position.x - board.cell_center(_hole).x) > 3.0:
		return
	if not _dropping_into_hole():
		return
	if game.has_method("hole_taken") and game.hole_taken(_hole, self):
		_reverse_walk()
		return
	if game.hole_has_cup(_hole):
		_reverse_walk()
		return
	# The cup sides sit below the floor. Catch only after the apple has
	# dropped far enough to fall inside, or it stops on the cup rim.
	# Feet on the floor below are past that cup, so they are not a catch.
	if feet_position().y < board.cup_position(_hole).y - 10.0:
		return
	if feet_position().y >= _hole_drop_limit(_hole):
		return
	caught = true
	game.catch_apple(self, _hole)

func _turn_from_taken_hole() -> bool:
	var game := get_parent()
	if game == null or not game.has_method("hole_taken"):
		return false
	# Feet drop into the cell below as soon as the apple enters a hole.
	# A taken hole on that lower floor is not a reason to turn away.
	if linear_velocity.y > 8.0 or _dropping_into_hole():
		return false
	var here: Vector2i = feet_cell()
	var hole := here
	if not board.is_hole(hole):
		hole = Vector2i(here.x + direction.x, here.y)
		if not board.is_hole(hole):
			return false
		if board.ladder_center_between(here.y, global_position.x, board.cell_center(hole).x) != INF:
			return false
	if not game.hole_taken(hole, self):
		return false
	_reverse_walk()
	return true

func _reverse_walk() -> void:
	direction = -direction if direction.x != 0 else Vector2i.LEFT
	_seen_x = feet_position().x
	_hole = Vector2i(-1, -1)

func _remember_floor() -> void:
	if absf(linear_velocity.y) > 8.0:
		return
	var cell: Vector2i = board.cell_at(global_position)
	if board.is_hole(cell):
		return
	_floor_row = cell.y

func _remember_hole() -> void:
	if _hole.x >= 0 and not _hole_is_live():
		_hole = Vector2i(-1, -1)
	if _floor_row < 0:
		return
	var cell := Vector2i(board.cell_at(global_position).x, _floor_row)
	if board.is_hole(cell) and board.hole_gap(global_position, cell):
		_hole = cell

func _hole_is_live() -> bool:
	if board == null or _hole.x < 0:
		return false
	if not board.is_hole(_hole):
		return false
	if _dropping_into_hole():
		return true
	if _floor_row >= 0 and _hole.y != _floor_row:
		return false
	return board.hole_gap(global_position, _hole) or _feet_in_hole_span(_hole)

func _over_hole_gap() -> bool:
	if board == null:
		var game := get_parent()
		if game != null:
			board = game.board
	if board == null:
		return false
	var feet := feet_position()
	var cell: Vector2i = board.feet_cell(feet)
	if board.is_hole(cell) and board.hole_gap(feet, cell):
		return true
	if _hole_is_live() and board.hole_gap(feet, _hole) and _feet_in_hole_span(_hole):
		return true
	return false

# Walking feet sit about 1 px below the stand line. A drop past that,
# or a downward speed, means the apple has fallen into the hole.
# Feet on the floor below are past the hole, not falling into it.
func _dropping_into_hole() -> bool:
	if board == null or _hole.x < 0:
		return false
	if not board.is_hole(_hole):
		return false
	if not board.hole_gap(global_position, _hole):
		return false
	if not _feet_in_hole_span(_hole):
		return false
	if feet_position().y > board.stand_position(_hole).y + 2.0:
		return true
	return linear_velocity.y > 8.0

func _feet_in_hole_span(hole: Vector2i) -> bool:
	var feet_y := feet_position().y
	if feet_y < board.stand_position(hole).y - 2.0:
		return false
	return feet_y < _hole_drop_limit(hole)

func _hole_drop_limit(hole: Vector2i) -> float:
	var below := Vector2i(hole.x, hole.y + 1)
	if board.can_walk(below) or board.is_hole(below) or board.is_ladder_cell(below):
		return board.stand_position(below).y - 4.0
	return board.cup_position(hole).y + 8.0

func _debug_should_be_moving() -> bool:
	if caught or waiting or halted or stunned or splatted or dying or _filling:
		return false
	return true

func _debug_check_stall() -> void:
	if not _debug_should_be_moving():
		_debug_stall_frames = 0
		_debug_stall_reported = false
		_debug_stall_pos = global_position
		return
	if global_position.distance_to(_debug_stall_pos) > DEBUG_STALL_PIXELS:
		_debug_stall_pos = global_position
		_debug_stall_frames = 0
		_debug_stall_reported = false
		return
	_debug_stall_frames += 1
	if _debug_stall_frames < DEBUG_STALL_FRAMES or _debug_stall_reported:
		return
	_debug_stall_reported = true
	var cell := Vector2i(-1, -1)
	if board != null:
		cell = feet_cell()
	PlayLog.apple_event("stall", self, {"cell": cell})
	push_error("Unstuck apple is not moving at %s cell=%s dir=%s speed=%s vel=%s falling=%s climbing=%s fill_approach=%s" % [
		global_position, cell, direction, speed, linear_velocity, falling, climbing(), _fill_approach
	])

func _note_hole_drop() -> void:
	if not PlayLog.enabled or board == null:
		_log_drop_hole = Vector2i(-1, -1)
		_log_miss_hole = Vector2i(-1, -1)
		return
	if not _hole_is_live() or not _dropping_into_hole():
		_log_drop_hole = Vector2i(-1, -1)
		return
	if _log_drop_hole != _hole:
		_log_drop_hole = _hole
		PlayLog.apple_event("hole_enter", self, {"cell": _hole})
	if caught:
		return
	if feet_position().y < board.cup_position(_hole).y - 10.0:
		return
	if feet_position().y >= _hole_drop_limit(_hole):
		return
	if _log_miss_hole == _hole:
		return
	_log_miss_hole = _hole
	PlayLog.apple_event("hole_miss", self, {"cell": _hole})

func _note_floor() -> void:
	if board == null:
		return
	var floor_now: int = board.floor_number(feet_cell())
	if _log_floor == -999:
		_log_floor = floor_now
		return
	if floor_now == _log_floor:
		return
	if not climbing():
		PlayLog.apple_event("floor_change", self, {"from": _log_floor, "to": floor_now})
	_log_floor = floor_now
