class_name CrabbyApplePhysics2D
extends RigidBody2D

enum Pick { STRAIGHT, REVERSE, UP, DOWN, LEFT, RIGHT }
enum Point { NONE, LADDER, FLOOR, WALL }

const SPEED := 20.0
const CENTER_PULL := 12.0
const FLOOR_SLACK := 1.0

var direction := Vector2i.RIGHT
var speed := SPEED
var move: AppleMovePhysics2D = RandomMovePhysics2D.new()
var board: Node2D
var caught := false
var falling := false
var splatted := false
var _climb_column := -1
var _floor_row := -1
var _hole := Vector2i(-1, -1)
var _held_floor := Vector2i(-1, -1)
var _seen_x := 0.0
var _seen_ready := false

func _ready() -> void:
	add_to_group("apple")
	if direction == Vector2i.ZERO:
		direction = Vector2i.LEFT if randi() % 2 == 0 else Vector2i.RIGHT

func begin() -> void:
	pass

func resume_after_escape() -> void:
	caught = false
	falling = false
	speed = SPEED
	move.resume(self)
	_hole = Vector2i(-1, -1)
	_floor_row = -1
	_seen_x = feet_position().x
	_seen_ready = true
	linear_velocity = Vector2.ZERO
	angular_velocity = 0.0

func splat_points() -> int:
	return 10

func floors_to_splat() -> int:
	return 1

func shoveler() -> ShovelerPhysics2D:
	var game := get_parent()
	if game == null:
		return null
	return game.get("shoveler") as ShovelerPhysics2D

func face(way: Vector2i) -> void:
	if way.x < 0:
		direction = Vector2i.LEFT
	else:
		direction = Vector2i.RIGHT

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
	if climbing():
		_climb_forces(state)
		return
	for index in state.get_contact_count():
		var collider := state.get_contact_collider_object(index)
		if collider != null and collider.is_in_group("shoveler"):
			continue
		var normal := state.get_contact_local_normal(index)
		if normal.x * float(direction.x) < -0.7:
			direction.x = -direction.x
			_seen_x = global_position.x
			break
	var velocity := state.linear_velocity
	velocity.x = float(direction.x) * speed
	state.linear_velocity = velocity

func _physics_process(_delta: float) -> void:
	if caught or falling or splatted:
		return
	if board == null:
		var game := get_parent()
		if game != null:
			board = game.board
	if board == null:
		return
	move.tick(self)
	if climbing():
		_climb_choice()
		return
	_walk_choice()
	if climbing():
		return
	_try_hole()

func start_climb(column: int, dir: int) -> void:
	_climb_column = column
	direction = Vector2i.UP if dir < 0 else Vector2i.DOWN
	_held_floor = Vector2i(-1, -1)
	speed = SPEED
	gravity_scale = 0.0
	_set_floor_pass(true)

func stop_climb() -> void:
	_climb_column = -1
	gravity_scale = 1.0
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
	caught = false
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
		return
	var row: int = board.feet_cell(feet).y
	var center: float = board.ladder_center_between(row, _seen_x, feet.x)
	_seen_x = feet.x
	if center == INF:
		return
	var column := int(floor(center / 32.0))
	var cell: Vector2i = board.ladder_cell_near(Vector2(center, feet.y), column)
	if cell.x < 0:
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
	var options: Array[int] = [Pick.STRAIGHT]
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

func _try_hole() -> void:
	var game := get_parent()
	if game == null or not game.has_method("catch_apple"):
		return
	_remember_floor()
	_remember_hole()
	if _hole.x < 0:
		return
	if not board.hole_gap(global_position, _hole):
		return
	if absf(global_position.x - board.cell_center(_hole).x) > 3.0:
		return
	# Walking feet already sit about 1 px below the stand line.
	if feet_position().y <= board.stand_position(_hole).y + 6.0:
		return
	if linear_velocity.y < 20.0:
		return
	if game.hole_has_cup(_hole):
		return
	caught = true
	game.catch_apple(self, _hole)

func _remember_floor() -> void:
	if absf(linear_velocity.y) > 8.0:
		return
	var cell: Vector2i = board.cell_at(global_position)
	if board.is_hole(cell):
		return
	_floor_row = cell.y

func _remember_hole() -> void:
	if _floor_row < 0:
		return
	var cell := Vector2i(board.cell_at(global_position).x, _floor_row)
	if board.is_hole(cell) and board.hole_gap(global_position, cell):
		_hole = cell
