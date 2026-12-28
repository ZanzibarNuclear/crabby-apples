class_name CrabbyBasic2D
extends Area2D

# Walks the floors and climbs ladders at the Shoveler's pace.
# Each frame he either keeps moving, or a choice point stops him and he
# picks a new direction. The points are the middle of a ladder, each floor
# of a climb, and the edge of the board. The movement strategy makes that
# pick. A bump is the other trigger: Godot reports it, and the only option
# is to turn around.
# A hole is not a choice. He walks to its middle, drops, and stays.
# partial-1 or partial-2 stops him. One scoop deep takes one shovel beat, two
# scoops take two, and then he walks on the same way.
const SPEED := 20.0
const FALL_SPEED := SPEED * 2.0
const STUCK_BELOW := 17.0
const FILL_BEAT := preload("res://2d-basic/crabby_timing.gd").SCOOP_BEAT
const STUN_TIME := 1.0
const BODY_HALF := 9.0
const BODY_TOP := -24.0
const BODY_HEIGHT := 12.0

enum Pick { STRAIGHT, REVERSE, UP, DOWN, LEFT, RIGHT }
enum Point { NONE, LADDER, FLOOR, WALL }

signal splatted
signal chained

@export var board: CrabbyGameBoardBasic2D
@export var wriggle_time := 10.0
var move: AppleMoveBasic2D = RandomMoveBasic2D.new()

var direction := Vector2i.LEFT
var motion: MotionHooks
var _floor := 0
var _marching := false
var _shaft: Array[float] = []
var _column := -1
var _seen_x := 0.0
var _seen_ready := false
var _hole := Vector2i.ZERO
var _falling := false
var _stuck := false
var _stuck_y := 0.0
var _fall_x := 0.0
var _filling := false
var _fill_wait := 0.0
var _dying := false
var _smash_floor := 0
var _stunned := false
var _stun_left := 0.0
var _wriggle_left := 0.0
var _escaping := false
var _escape_fills := 0
var _log_floor := -999

var _walk := CrabbyWalkBasic2D.new()
var _holes := CrabbyHoleBasic2D.new()

func _ready() -> void:
	motion = MotionHooks.new(self)
	add_to_group("crabby")
	direction = Vector2i.LEFT if randi() % 2 == 0 else Vector2i.RIGHT
	area_entered.connect(_on_area_entered)
	var shape_node := $CollisionShape2D as CollisionShape2D
	shape_node.shape = shape_node.shape.duplicate()
	$AnimatedSprite2D.animation_finished.connect(_on_animation_finished)

func game() -> CrabbyApplesBasic2D:
	return get_parent() as CrabbyApplesBasic2D

func shoveler() -> ShovelerBasic2D:
	var root := game()
	if root == null:
		return null
	return root.shoveler

func face(way: Vector2i) -> void:
	if way == Vector2i.RIGHT:
		direction = Vector2i.RIGHT
	else:
		direction = Vector2i.LEFT

func stand_on(floor_line: Vector2) -> void:
	_falling = false
	_stuck = false
	_filling = false
	_dying = false
	_escaping = false
	_stunned = false
	_stun_left = 0.0
	_wriggle_left = 0.0
	set_stuck_hitbox(false)
	$AnimatedSprite2D.rotation = 0.0
	global_position = floor_line
	_seen_x = floor_line.x
	_seen_ready = true
	_shaft = []
	_column = -1
	if board == null:
		return
	_floor = board.floor_number(board.feet_cell(floor_line))

func begin() -> void:
	_marching = true

# Test hook. Gameplay never calls this. The apple walks and climbs toward
# cell, using SeekMoveBasic2D. A hole is a legal target.
func steer_to(cell: Vector2i) -> void:
	var seek := move as SeekMoveBasic2D
	if seek == null:
		seek = SeekMoveBasic2D.new()
		move = seek
	seek.go_to(cell)
	seek.tick(self)

func halt() -> void:
	_marching = false
	PlayLog.apple_event("halt", self)

func _process(delta: float) -> void:
	if not _marching or board == null:
		return
	if _holes.busy(self):
		_holes.tick(self, delta)
		return
	move.tick(self)
	_note_floor()
	if direction.y == 0 and _holes.find_hole(self):
		if board.is_hole(_hole) and _holes.hole_taken(self, _hole):
			direction = -direction
			_seen_x = global_position.x
			return
		_holes.approach(self, SPEED * delta)
		_seen_x = global_position.x
		return
	_walk.step(self, delta)
	_seen_x = global_position.x
	_note_floor()

func hurry_escape() -> void:
	_holes.hurry_escape(self)

func is_stuck() -> bool:
	return _stuck

func is_escaping() -> bool:
	return _escaping

func is_falling() -> bool:
	return _falling

func is_dying() -> bool:
	return _dying

func is_harmless() -> bool:
	return _stuck or _escaping or _falling or _dying or _stunned

func body_hitbox() -> Rect2:
	return Rect2(global_position + Vector2(-BODY_HALF, BODY_TOP), Vector2(BODY_HALF * 2.0, BODY_HEIGHT))

func hole_cell() -> Vector2i:
	return _hole

func hole_floor_y() -> float:
	return board.floor_line(_hole)

func smash_through() -> void:
	_holes.smash_through(self)

func eat_shoveler() -> void:
	_marching = false
	$AnimatedSprite2D.rotation = -PI / 2.0
	PlayLog.apple_event("death_pose", self)

func get_feet_position() -> Vector2:
	return global_position

func cell_here() -> Vector2i:
	return board.feet_cell(get_feet_position())

func climb_column() -> int:
	if _column != -1:
		return _column
	return board.feet_cell(get_feet_position()).x

func climb_shaft() -> Array[float]:
	return _shaft

func ladder_x() -> float:
	var cell := cell_here()
	if _column != -1:
		cell.x = _column
	return float(board.cell_x(cell))

func splat_points() -> int:
	return 10

func floors_to_splat() -> int:
	return 1

func live_apples() -> Array[CrabbyBasic2D]:
	var root := game()
	if root == null:
		var none: Array[CrabbyBasic2D] = []
		return none
	return root.live_apples()

func play_splat_animation() -> void:
	$AnimatedSprite2D.play("splat")

func _note_floor() -> void:
	if board == null:
		return
	var floor_now: int = board.floor_number(cell_here())
	if _log_floor == -999:
		_log_floor = floor_now
		return
	if floor_now == _log_floor:
		return
	if direction.y == 0:
		PlayLog.apple_event("floor_change", self, {"from": _log_floor, "to": floor_now})
	_log_floor = floor_now

func set_stuck_hitbox(stuck: bool) -> void:
	var shape_node := $CollisionShape2D as CollisionShape2D
	var rect := shape_node.shape as RectangleShape2D
	if stuck:
		rect.size = Vector2(18, 34)
		shape_node.position = Vector2(0, -24)
	else:
		rect.size = Vector2(18, 12)
		shape_node.position = Vector2(0, -18)

func _on_animation_finished() -> void:
	if $AnimatedSprite2D.animation == "splat":
		queue_free()

func _on_area_entered(area: Area2D) -> void:
	if not _marching or _falling or _stuck or _filling or _stunned or not area.is_in_group("crabby"):
		return
	var vertical := direction.y != 0
	direction = -direction
	if vertical:
		board.nudge_apart_y(self, area, 1.0, true)
		global_position.x = ladder_x()
	else:
		board.nudge_apart_x(self, area, 1.0, true)
	_seen_x = global_position.x

class Choice:
	var kind := Point.NONE
	var at := Vector2.ZERO
	var cell := Vector2i.ZERO

# Walk and hole helpers use this instead of private fields.
class MotionHooks:
	var _crab: CrabbyBasic2D

	func _init(crab: CrabbyBasic2D) -> void:
		_crab = crab

	var floor: int:
		get:
			return _crab._floor
		set(value):
			_crab._floor = value

	var shaft: Array[float]:
		get:
			return _crab._shaft
		set(value):
			_crab._shaft = value

	var column: int:
		get:
			return _crab._column
		set(value):
			_crab._column = value

	var seen_x: float:
		get:
			return _crab._seen_x
		set(value):
			_crab._seen_x = value

	var seen_ready: bool:
		get:
			return _crab._seen_ready

	var hole: Vector2i:
		get:
			return _crab._hole
		set(value):
			_crab._hole = value

	var falling: bool:
		get:
			return _crab._falling
		set(value):
			_crab._falling = value

	var stuck: bool:
		get:
			return _crab._stuck
		set(value):
			_crab._stuck = value

	var escaping: bool:
		get:
			return _crab._escaping
		set(value):
			_crab._escaping = value

	var dying: bool:
		get:
			return _crab._dying
		set(value):
			_crab._dying = value

	var stunned: bool:
		get:
			return _crab._stunned
		set(value):
			_crab._stunned = value

	var filling: bool:
		get:
			return _crab._filling
		set(value):
			_crab._filling = value

	var fall_x: float:
		get:
			return _crab._fall_x
		set(value):
			_crab._fall_x = value

	var stuck_y: float:
		get:
			return _crab._stuck_y
		set(value):
			_crab._stuck_y = value

	var fill_wait: float:
		get:
			return _crab._fill_wait
		set(value):
			_crab._fill_wait = value

	var smash_floor: int:
		get:
			return _crab._smash_floor
		set(value):
			_crab._smash_floor = value

	var stun_left: float:
		get:
			return _crab._stun_left
		set(value):
			_crab._stun_left = value

	var wriggle_left: float:
		get:
			return _crab._wriggle_left
		set(value):
			_crab._wriggle_left = value

	var escape_fills: int:
		get:
			return _crab._escape_fills
		set(value):
			_crab._escape_fills = value

	func clear_climb() -> void:
		if _crab._column >= 0:
			PlayLog.apple_event("climb_end", _crab)
		_crab._shaft = []
		_crab._column = -1

	func start_climb(column: int, lines: Array[float]) -> void:
		_crab._column = column
		_crab._shaft = lines
		PlayLog.apple_event("climb_start", _crab, {"column": column})
