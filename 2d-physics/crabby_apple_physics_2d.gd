extends RigidBody2D

const SPEED := 20.0
const CENTER_PULL := 12.0
const FLOOR_SLACK := 1.0
var direction := 1.0
var speed := SPEED
var caught := false
var falling := false
var splatted := false
var climbing := false
var ladder_loop := false
var climb_dir := 0
var climb_column := -1
var _floor_row := -1
var _hole := Vector2i(-1, -1)
var _held_floor := Vector2i(-1, -1)
var _seen_x := 0.0
var _seen_ready := false

func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:
	if climbing:
		_climb_forces(state)
		return
	for index in state.get_contact_count():
		var normal := state.get_contact_local_normal(index)
		if normal.x * direction < -0.7:
			direction = -direction
			break
	var velocity := state.linear_velocity
	velocity.x = direction * speed
	state.linear_velocity = velocity

func _physics_process(_delta: float) -> void:
	if caught or falling or splatted:
		return
	var game := get_parent()
	if game == null or not game.has_method("catch_apple"):
		return
	var board: Node2D = game.board
	if board == null:
		return
	if climbing:
		_climb_choice(board)
		return
	if ladder_loop:
		_maybe_start_loop(board)
		if climbing:
			return
	else:
		_walk_choice(board)
		if climbing:
			return
	_remember_floor(board)
	_remember_hole(board)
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

func start_climb(board: Node2D, column: int, dir: int) -> void:
	climbing = true
	climb_column = column
	climb_dir = dir
	_held_floor = Vector2i(-1, -1)
	speed = SPEED
	gravity_scale = 0.0
	_set_floor_pass(board, true)

func stop_climb(board: Node2D) -> void:
	climbing = false
	climb_dir = 0
	climb_column = -1
	gravity_scale = 1.0
	_set_floor_pass(board, false)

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
	climbing = false
	speed = 0.0
	linear_velocity = Vector2.ZERO
	angular_velocity = 0.0
	freeze = true
	var rotten := get_node("Rotten") as AnimatedSprite2D
	if not rotten.animation_finished.is_connected(_on_splat_finished):
		rotten.animation_finished.connect(_on_splat_finished)
	rotten.play("splat")

func _on_splat_finished() -> void:
	queue_free()

func _climb_forces(state: PhysicsDirectBodyState2D) -> void:
	var board := _board()
	var velocity := state.linear_velocity
	velocity.y = float(climb_dir) * SPEED
	if board != null and climb_column >= 0:
		var target_x: float = board.cell_center(Vector2i(climb_column, 0)).x
		velocity.x = clampf((target_x - state.transform.origin.x) * CENTER_PULL, -SPEED, SPEED)
	else:
		velocity.x = 0.0
	state.linear_velocity = velocity

func _climb_choice(board: Node2D) -> void:
	var feet := feet_position()
	var next: Vector2i = board.next_shaft_cell(feet, climb_dir, climb_column)
	if next.x < 0:
		climb_dir = -climb_dir
		return
	var line: float = board.climb_feet_y(next)
	var reached := false
	if climb_dir < 0 and feet.y <= line + FLOOR_SLACK:
		reached = true
	elif climb_dir > 0 and feet.y >= line - FLOOR_SLACK:
		reached = true
	if not reached:
		return
	if _held_floor == next:
		return
	_held_floor = next
	_choose_floor(board, next)

func _choose_floor(board: Node2D, cell: Vector2i) -> void:
	var at := Vector2(feet_position().x, board.climb_feet_y(cell))
	var ahead: Vector2i = board.next_shaft_cell(at, climb_dir, climb_column)
	if ladder_loop:
		# Loop choice: keep going while the shaft continues, reverse at the end.
		if ahead.x < 0:
			climb_dir = -climb_dir
		return
	_dismount(board, cell)

func _dismount(board: Node2D, cell: Vector2i) -> void:
	var side := 1 if direction >= 0.0 else -1
	if not board.can_walk(Vector2i(cell.x + side, cell.y)):
		side = -side
	if not board.can_walk(Vector2i(cell.x + side, cell.y)):
		var ahead: Vector2i = board.next_shaft_cell(Vector2(feet_position().x, board.climb_feet_y(cell)), climb_dir, climb_column)
		if ahead.x < 0:
			climb_dir = -climb_dir
		return
	stop_climb(board)
	direction = float(side)
	speed = SPEED
	_seen_x = feet_position().x
	_seen_ready = true
	_held_floor = Vector2i(-1, -1)

func _maybe_start_loop(board: Node2D) -> void:
	if absf(linear_velocity.y) > 2.0:
		return
	var feet := feet_position()
	var cell: Vector2i = board.ladder_cell_near(feet, board.cell_at(feet).x)
	if cell.x < 0:
		return
	if absf(feet.x - board.cell_center(cell).x) > 3.0:
		return
	if absf(feet.y - board.climb_feet_y(cell)) > 2.0:
		return
	var up: Vector2i = board.next_shaft_cell(feet, -1, cell.x)
	var down: Vector2i = board.next_shaft_cell(feet, 1, cell.x)
	if up.x >= 0:
		start_climb(board, cell.x, -1)
	elif down.x >= 0:
		start_climb(board, cell.x, 1)

func _walk_choice(board: Node2D) -> void:
	var feet := feet_position()
	if not _seen_ready:
		_seen_x = feet.x
		_seen_ready = true
		return
	var row: int = board.cell_at(feet).y
	var center: float = board.ladder_center_between(row, _seen_x, feet.x)
	_seen_x = feet.x
	if center == INF:
		return
	var column := int(floor(center / 32.0))
	var cell: Vector2i = board.ladder_cell_near(Vector2(center, feet.y), column)
	if cell.x < 0:
		return
	var up: Vector2i = board.next_shaft_cell(feet, -1, cell.x)
	var down: Vector2i = board.next_shaft_cell(feet, 1, cell.x)
	if up.x >= 0:
		start_climb(board, cell.x, -1)
	elif down.x >= 0:
		start_climb(board, cell.x, 1)

func _set_floor_pass(board: Node2D, pass_through: bool) -> void:
	for span in board.floor_bodies():
		if pass_through:
			add_collision_exception_with(span)
		else:
			remove_collision_exception_with(span)

func _board() -> Node2D:
	var game := get_parent()
	if game == null:
		return null
	return game.board

func _remember_floor(board: Node2D) -> void:
	if absf(linear_velocity.y) > 8.0:
		return
	var cell: Vector2i = board.cell_at(global_position)
	if board.is_hole(cell):
		return
	_floor_row = cell.y

func _remember_hole(board: Node2D) -> void:
	if _floor_row < 0:
		return
	var cell := Vector2i(board.cell_at(global_position).x, _floor_row)
	if board.is_hole(cell) and board.hole_gap(global_position, cell):
		_hole = cell
