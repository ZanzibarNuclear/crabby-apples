extends Node2D

const ROTTEN := preload("res://2d-physics/rotten_apple_physics_2d.tscn")
const GOLDEN := preload("res://2d-physics/golden_apple_physics_2d.tscn")
const GREEN := preload("res://2d-physics/green_apple_physics_2d.tscn")
const SHOVELER := preload("res://2d-physics/shoveler_physics.tscn")
const HOLE_CUP := preload("res://2d-physics/hole_cup.tscn")
const SHOVELER_FEET_FROM_ORIGIN := 12.0
const LIFT_SPEED := 20.0
const FILL_STEPS := 3
const STAND_FEET_SLACK := 1.3
const STUCK_TIME := 10.0

@export var level_number: int = 1
@export var levels: GameLevels

@onready var board: Node2D = $CrabbyPhysicsBoard
var shoveler: ShovelerPhysics2D
var _cups: Dictionary = {}
var _hole_apples: Dictionary = {}
var _lifts: Dictionary = {}
var _stuck_left: Dictionary = {}
var _falling: Dictionary = {}

func _ready() -> void:
	_start_round()

func _start_round() -> void:
	var level := _level_this_round()
	if level == null:
		return
	spawn_shoveler(board.cell_on_floor(level.shoveler_floor, level.shoveler_column))
	for apple_spawn in level.apples:
		if apple_spawn == null:
			continue
		spawn_apple(
			board.cell_on_floor(apple_spawn.floor_number, apple_spawn.column),
			_scene_for(apple_spawn.kind),
			apple_spawn.facing_dir()
		)

func _level_this_round() -> LevelDefinition:
	if levels == null:
		return null
	var index := level_number - 1
	if index < 0 or index >= levels.rounds.size():
		return null
	return levels.rounds[index]

func _scene_for(kind: AppleSpawn.Kind) -> PackedScene:
	match kind:
		AppleSpawn.Kind.GOLDEN:
			return GOLDEN
		AppleSpawn.Kind.GREEN:
			return GREEN
		_:
			return ROTTEN

func _physics_process(delta: float) -> void:
	for cell in _stuck_left.keys():
		_stuck_left[cell] -= delta
		if _stuck_left[cell] <= 0.0:
			_stuck_left.erase(cell)
			lift_apple(cell)
	for cell in _lifts.keys():
		_step_lift(cell, delta)
	for apple in _falling.keys():
		_step_fall(apple)

func spawn_shoveler(cell: Vector2i) -> ShovelerPhysics2D:
	shoveler = SHOVELER.instantiate() as ShovelerPhysics2D
	shoveler.board = board
	add_child(shoveler)
	shoveler.global_position = Vector2(board.cell_center(cell).x, board.climb_feet_y(cell) - SHOVELER_FEET_FROM_ORIGIN)
	return shoveler

func spawn_apple(cell: Vector2i, packed: PackedScene = ROTTEN, facing: Vector2i = Vector2i.ZERO) -> CrabbyApplePhysics2D:
	var apple := packed.instantiate() as CrabbyApplePhysics2D
	apple.board = board
	if facing != Vector2i.ZERO:
		apple.direction = facing
	elif randi() % 2 == 0:
		apple.direction = Vector2i.LEFT
	else:
		apple.direction = Vector2i.RIGHT
	add_child(apple)
	place_apple(apple, cell)
	apple.begin()
	apple.get_node("Sprite").play("default")
	return apple

func place_apple(apple: RigidBody2D, cell: Vector2i) -> void:
	var stand: Vector2 = board.stand_position(cell)
	apple.global_position = stand - Vector2(0, _collision_bottom(apple))
	apple.linear_velocity = Vector2.ZERO
	apple.angular_velocity = 0.0

func _collision_bottom(apple: RigidBody2D) -> float:
	var legs := apple.get_node("CollisionLegs") as CollisionShape2D	
	var bottom := legs.shape.get_rect().end.y
	return bottom

func hole_has_cup(cell: Vector2i) -> bool:
	return _cups.has(cell)

func release_apple(apple: RigidBody2D) -> void:
	var cell := _cell_for_apple(apple)
	if cell.x < 0:
		return
	_stuck_left.erase(cell)
	if _lifts.has(cell):
		board.release_hole(cell)
		_lifts.erase(cell)
	var cup: AnimatableBody2D = _cups.get(cell)
	if cup != null:
		_cups.erase(cell)
		cup.queue_free()
	_hole_apples.erase(cell)
	apple.caught = false
	apple.falling = true
	apple.speed = 0.0
	apple.linear_velocity.x = 0.0
	apple.angular_velocity = 0.0
	_falling[apple] = cell

func splat_apple(apple: RigidBody2D) -> void:
	_falling.erase(apple)
	apple.play_splat()

func _cell_for_apple(apple: RigidBody2D) -> Vector2i:
	for cell in _hole_apples.keys():
		if _hole_apples[cell] == apple:
			return cell
	return Vector2i(-1, -1)

func _step_fall(apple: RigidBody2D) -> void:
	if not is_instance_valid(apple):
		_falling.erase(apple)
		return
	var from_cell: Vector2i = _falling[apple]
	_restore_cleared_holes(apple, from_cell)
	if apple.linear_velocity.y > 8.0:
		return
	var feet: Vector2 = apple.feet_position()
	var land_cell: Vector2i = board.cell_at(feet)
	if board.is_hole(land_cell) and board.hole_gap(feet, land_cell):
		return
	var stand: Vector2 = board.stand_position(land_cell)
	if feet.y < stand.y - 2.0:
		return
	splat_apple(apple)

func _restore_cleared_holes(apple: RigidBody2D, from_cell: Vector2i) -> void:
	var feet_cell: Vector2i = board.cell_at(apple.feet_position())
	var last_row := maxi(from_cell.y, feet_cell.y)
	for row in range(from_cell.y, last_row + 1):
		var hole := Vector2i(from_cell.x, row)
		if not board.is_hole(hole):
			continue
		if apple.body_top() <= _floor_bottom(hole):
			continue
		board.restore(hole)

func _floor_bottom(cell: Vector2i) -> float:
	return board.cell_center(cell).y + 16.0

func catch_apple(apple: RigidBody2D, cell: Vector2i) -> AnimatableBody2D:
	if _cups.has(cell):
		apple.caught = true
		apple.speed = 0.0
		apple.linear_velocity.x = 0.0
		apple.angular_velocity = 0.0
		return _cups[cell]
	var cup := HOLE_CUP.instantiate() as AnimatableBody2D
	cup.position = board.cup_position(cell)
	add_child(cup)
	_cups[cell] = cup
	_hole_apples[cell] = apple
	apple.caught = true
	apple.speed = 0.0
	apple.linear_velocity.x = 0.0
	apple.angular_velocity = 0.0
	_start_stuck_timer(cell)
	return cup

func _start_stuck_timer(cell: Vector2i) -> void:
	if _lifts.has(cell) or _stuck_left.has(cell):
		return
	_stuck_left[cell] = STUCK_TIME

func lift_apple(cell: Vector2i) -> void:
	_stuck_left.erase(cell)
	if not _cups.has(cell) or _lifts.has(cell):
		return
	var cup: AnimatableBody2D = _cups[cell]
	var apple: RigidBody2D = _hole_apples.get(cell)
	if apple == null:
		return
	var feet_offset: float = apple.feet_position().y - apple.global_position.y
	var stand: Vector2 = board.stand_position(cell)
	var target_y: float = stand.y + STAND_FEET_SLACK - feet_offset
	var rise: float = apple.global_position.y - target_y
	if rise <= 0.0:
		_finish_lift(cell)
		return
	board.hold_hole(cell)
	_lifts[cell] = {
		"cup": cup,
		"apple": apple,
		"start_y": cup.position.y,
		"end_y": cup.position.y - rise,
		"y": cup.position.y,
		"fills": 0,
	}

func _step_lift(cell: Vector2i, delta: float) -> void:
	var lift: Dictionary = _lifts[cell]
	var cup: AnimatableBody2D = lift.cup
	lift.y = maxf(lift.end_y, lift.y - LIFT_SPEED * delta)
	cup.position.y = lift.y
	var span: float = maxf(lift.start_y - lift.end_y, 1.0)
	var risen: float = lift.start_y - lift.y
	var fills_due := FILL_STEPS
	if risen < span:
		fills_due = int(floor(risen / span * float(FILL_STEPS)))
	while lift.fills < fills_due:
		board.fill(cell)
		lift.fills += 1
	if lift.y > lift.end_y:
		return
	_finish_lift(cell)

func _finish_lift(cell: Vector2i) -> void:
	while board.fill(cell):
		pass
	board.release_hole(cell)
	var cup: AnimatableBody2D = _cups.get(cell)
	if cup != null:
		_cups.erase(cell)
		cup.queue_free()
	var apple: CrabbyApplePhysics2D = _hole_apples.get(cell)
	if apple != null:
		apple.board = board
		apple.resume_after_escape()
		_hole_apples.erase(cell)
	_lifts.erase(cell)
