extends RigidBody2D

const SPEED := 20.0
var direction := 1.0
var speed := SPEED
var caught := false
var falling := false
var splatted := false
var _floor_row := -1
var _hole := Vector2i(-1, -1)

func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:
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
	var rotten := get_node("Rotten") as AnimatedSprite2D
	if not rotten.animation_finished.is_connected(_on_splat_finished):
		rotten.animation_finished.connect(_on_splat_finished)
	rotten.play("splat")

func _on_splat_finished() -> void:
	queue_free()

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
