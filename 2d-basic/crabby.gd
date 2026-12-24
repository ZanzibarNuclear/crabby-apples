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
const FILL_BEAT := 0.6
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

var _walk := CrabbyWalkBasic2D.new()
var _holes := CrabbyHoleBasic2D.new()

func _ready() -> void:
	add_to_group("crabby")
	direction = Vector2i.LEFT if randi() % 2 == 0 else Vector2i.RIGHT
	area_entered.connect(_on_area_entered)
	var shape_node := $CollisionShape2D as CollisionShape2D
	shape_node.shape = shape_node.shape.duplicate()
	$AnimatedSprite2D.animation_finished.connect(_on_animation_finished)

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

func halt() -> void:
	_marching = false

func _process(delta: float) -> void:
	if not _marching or board == null:
		return
	if _holes.busy(self):
		_holes.tick(self, delta)
		return
	move.tick(self)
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
	var game := get_parent() as CrabbyApplesBasic2D
	if game == null:
		var none: Array[CrabbyBasic2D] = []
		return none
	return game.live_apples()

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
		_separate_y(area)
		global_position.x = ladder_x()
	else:
		_separate_from(area)
	_seen_x = global_position.x

func _separate_from(other: Node2D) -> void:
	var overlap: float = _overlap_x(other)
	if overlap <= 0.0:
		return
	var push: float = overlap * 0.5 + 1.0
	if global_position.x <= other.global_position.x:
		global_position.x -= push
	else:
		global_position.x += push

func _separate_y(other: Node2D) -> void:
	var overlap: float = _overlap_y(other)
	if overlap <= 0.0:
		return
	var push: float = overlap * 0.5 + 1.0
	if global_position.y <= other.global_position.y:
		global_position.y -= push
	else:
		global_position.y += push

func _overlap_x(other: Node2D) -> float:
	var mine := board.hitbox_of(self)
	var theirs := board.hitbox_of(other)
	var left: float = maxf(mine.position.x, theirs.position.x)
	var right: float = minf(mine.end.x, theirs.end.x)
	return right - left

func _overlap_y(other: Node2D) -> float:
	var mine := board.hitbox_of(self)
	var theirs := board.hitbox_of(other)
	var top: float = maxf(mine.position.y, theirs.position.y)
	var bottom: float = minf(mine.end.y, theirs.end.y)
	return bottom - top

class Choice:
	var kind := Point.NONE
	var at := Vector2.ZERO
	var cell := Vector2i.ZERO
