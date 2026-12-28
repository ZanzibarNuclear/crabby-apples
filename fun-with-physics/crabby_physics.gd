extends Node2D

const ROTTEN := preload("res://fun-with-physics/rotten_apple_physics_2d.tscn")
const GOLDEN := preload("res://fun-with-physics/golden_apple_physics_2d.tscn")
const GREEN := preload("res://fun-with-physics/green_apple_physics_2d.tscn")
const SHOVELER := preload("res://fun-with-physics/shoveler_physics.tscn")
const HOLE_CUP := preload("res://fun-with-physics/hole_cup.tscn")
const SHOVELER_FEET_FROM_ORIGIN := 12.0
const LIFT_SPEED := 20.0
const FILL_STEPS := 3
const STAND_FEET_SLACK := 1.3
const STUCK_TIME := 10.0

@export var level_number: int = 1
@export var levels: GameLevels

@onready var board: Node2D = $CrabbyPhysicsBoard
@onready var ui: CrabbyUI = $CrabbyUI
@onready var camera: CrabbyCamera = $CrabbyCamera
@onready var sounds: CrabbySounds = $CrabbySounds
var shoveler: ShovelerFunPhysics2D
var round := CrabbyRound.new()
var _cups: Dictionary = {}
var _hole_apples: Dictionary = {}
var _lifts: Dictionary = {}
var _stuck_left: Dictionary = {}
var _falling: Dictionary = {}
var _fall_spans: Dictionary = {}

func _ready() -> void:
	round.setup(self, ui)
	camera.play_area = ui.play_area()
	camera.fit_board()
	_place_shoveler()
	spawn_round()
	PlayLog.round_event("round_start", self)
	round.refresh_pause()

func spawn_round() -> void:
	var level := round.level_this_round()
	if level == null:
		return
	for apple_spawn in level.apples:
		if apple_spawn == null:
			continue
		spawn_apple(
			board.cell_on_floor(apple_spawn.floor_number, apple_spawn.column),
			_scene_for(apple_spawn.kind),
			apple_spawn.facing_dir()
		)
	PlayLog.round_event("round_spawn", self)

func roll_random() -> LevelDefinition:
	var template := levels.random_level
	var rolled := LevelDefinition.new()
	board.restore_opening()
	var open: Array[Vector2i] = []
	var height: int = board.used_cells().size.y
	for floor_number in height:
		for spot in board.spots_on_floor(floor_number):
			open.append(Vector2i(spot.x, floor_number))
	open.shuffle()
	if open.is_empty():
		return rolled
	var stand: Vector2i = open.pop_back()
	rolled.shoveler_floor = stand.y
	rolled.shoveler_column = stand.x
	var room: int = mini(template.max_apples, open.size())
	var least: int = mini(template.min_apples, room)
	var count := 0 if room <= 0 else randi_range(least, room)
	var apples: Array[AppleSpawn] = []
	for index in count:
		var spot: Vector2i = open[index]
		var spawn_apple_def := AppleSpawn.new()
		spawn_apple_def.floor_number = spot.y
		spawn_apple_def.column = spot.x
		spawn_apple_def.facing = AppleSpawn.Facing.RIGHT if randi() % 2 == 0 else AppleSpawn.Facing.LEFT
		apples.append(spawn_apple_def)
	rolled.apples = apples
	return rolled

func _scene_for(kind: AppleSpawn.Kind) -> PackedScene:
	match kind:
		AppleSpawn.Kind.GOLDEN:
			return GOLDEN
		AppleSpawn.Kind.GREEN:
			return GREEN
		_:
			return ROTTEN

func _physics_process(delta: float) -> void:
	if shoveler != null and not shoveler.is_dead():
		_check_shoveler_apples()
	if round.round_over:
		return
	for cell in _stuck_left.keys():
		_stuck_left[cell] -= delta
		if _stuck_left[cell] <= 0.0:
			_stuck_left.erase(cell)
			lift_apple(cell)
	for cell in _lifts.keys():
		_step_lift(cell, delta)
	for apple in _falling.keys():
		_step_fall(apple)

func spawn_shoveler(cell: Vector2i) -> ShovelerFunPhysics2D:
	if shoveler == null or not is_instance_valid(shoveler):
		shoveler = SHOVELER.instantiate() as ShovelerFunPhysics2D
		shoveler.board = board
		add_child(shoveler)
	var origin := Vector2(board.cell_center(cell).x, board.climb_feet_y(cell) - SHOVELER_FEET_FROM_ORIGIN)
	shoveler.mark_start(origin)
	return shoveler

func _place_shoveler() -> void:
	var level := round.level_this_round()
	if level == null:
		return
	spawn_shoveler(board.cell_on_floor(level.shoveler_floor, level.shoveler_column))

func spawn_apple(cell: Vector2i, packed: PackedScene = ROTTEN, facing: Vector2i = Vector2i.ZERO) -> CrabbyAppleFunPhysics2D:
	var apple := packed.instantiate() as CrabbyAppleFunPhysics2D
	apple.board = board
	if facing != Vector2i.ZERO:
		apple.direction = facing
	elif randi() % 2 == 0:
		apple.direction = Vector2i.LEFT
	else:
		apple.direction = Vector2i.RIGHT
	add_child(apple)
	place_apple(apple, cell)
	apple.get_node("Sprite").play("default")
	apple.tree_exited.connect(_on_apple_gone.bind(apple))
	PlayLog.apple_event("spawn", apple, {"cell": cell})
	return apple

func place_apple(apple: RigidBody2D, cell: Vector2i) -> void:
	var stand: Vector2 = board.stand_position(cell)
	apple.global_position = stand - Vector2(0, _collision_bottom(apple))
	apple.linear_velocity = Vector2.ZERO
	apple.angular_velocity = 0.0
	if apple.is_inside_tree():
		PhysicsServer2D.body_set_state(apple.get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, apple.global_transform)
		PhysicsServer2D.body_set_state(apple.get_rid(), PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, Vector2.ZERO)

func _collision_bottom(apple: RigidBody2D) -> float:
	var legs := apple.get_node("CollisionLegs") as CollisionShape2D	
	var bottom := legs.shape.get_rect().end.y
	return bottom

func hole_has_cup(cell: Vector2i) -> bool:
	return _cups.has(cell)

func hole_taken(cell: Vector2i, except: CrabbyAppleFunPhysics2D = null) -> bool:
	if hole_apple_in(cell) != null and hole_apple_in(cell) != except:
		return true
	for apple in live_apples():
		if apple == except:
			continue
		if apple.caught and apple.feet_cell() == cell:
			return true
		if apple._hole == cell and (apple.falling or board.hole_gap(apple.global_position, cell)):
			return true
	return false

func begin_apples() -> void:
	for apple in live_apples():
		apple.begin()

func live_apples() -> Array[CrabbyAppleFunPhysics2D]:
	var live: Array[CrabbyAppleFunPhysics2D] = []
	for child in get_children():
		if child is CrabbyAppleFunPhysics2D and is_instance_valid(child) and not child.is_queued_for_deletion():
			live.append(child)
	return live

func stuck_apple_in(cell: Vector2i) -> CrabbyAppleFunPhysics2D:
	if _lifts.has(cell):
		return null
	return _hole_apples.get(cell) as CrabbyAppleFunPhysics2D

func escaping_apple_in(cell: Vector2i) -> CrabbyAppleFunPhysics2D:
	if not _lifts.has(cell):
		return null
	return _hole_apples.get(cell) as CrabbyAppleFunPhysics2D

func hole_apple_in(cell: Vector2i) -> CrabbyAppleFunPhysics2D:
	return _hole_apples.get(cell) as CrabbyAppleFunPhysics2D

func apple_for_cup(cup: Node) -> CrabbyAppleFunPhysics2D:
	for cell in _cups.keys():
		if _cups[cell] == cup:
			return hole_apple_in(cell)
	return null

func apple_is_escaping(apple: RigidBody2D) -> bool:
	var cell := _cell_for_apple(apple)
	return cell.x >= 0 and _lifts.has(cell)

func hurry_apple(cell: Vector2i) -> bool:
	if stuck_apple_in(cell) == null:
		return false
	lift_apple(cell)
	return true

func knock_through(apple: CrabbyAppleFunPhysics2D) -> void:
	var cell := _cell_for_apple(apple)
	if cell.x < 0:
		return
	apple.dying = true
	apple.smash_floor = board.floor_number(cell)
	PlayLog.apple_event("knock_through", apple, {"cell": cell, "smash_floor": apple.smash_floor})
	release_apple(apple)

func on_shoveler_died() -> void:
	round.on_shoveler_caught()

func halt_apples() -> void:
	PlayLog.round_event("halt_apples", self)
	for apple in live_apples():
		apple.halt()

func shoveler_dead() -> bool:
	return shoveler != null and shoveler.is_dead()

func round_over() -> bool:
	return round.round_over

func clear_actors() -> void:
	for apple in live_apples():
		apple.queue_free()
	for cell in _cups.keys():
		var cup: AnimatableBody2D = _cups[cell]
		if cup != null:
			cup.queue_free()
	_cups.clear()
	_hole_apples.clear()
	_lifts.clear()
	_stuck_left.clear()
	_falling.clear()
	_fall_spans.clear()

func restore_opening() -> void:
	board.restore_opening()

func reset_shoveler() -> void:
	_place_shoveler()
	if shoveler != null:
		shoveler.reset_round()

func _check_level_clear() -> void:
	round.check_level_clear()

func _unhandled_input(event: InputEvent) -> void:
	round.handle_input(event)

func _on_apple_gone(_apple: CrabbyAppleFunPhysics2D) -> void:
	round.on_apple_gone()

func _check_shoveler_apples() -> void:
	if shoveler == null or shoveler.is_dead():
		return
	var harmless: CrabbyAppleFunPhysics2D = null
	for apple in live_apples():
		if not apple.touching_shoveler() and not shoveler.touching_apple(apple):
			continue
		if apple.is_harmless():
			harmless = apple
			continue
		var landed := shoveler.is_falling()
		PlayLog.shoveler_event("apple_contact", shoveler, {
			"apple": PlayLog.apple_fields(apple).get("apple", ""),
			"harmless": false,
			"falling": landed,
		})
		shoveler.die()
		if landed:
			apple.eat_shoveler()
		return
	if harmless != null:
		shoveler.stop_at_apple()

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
	if apple is CrabbyAppleFunPhysics2D and (apple as CrabbyAppleFunPhysics2D).climbing():
		(apple as CrabbyAppleFunPhysics2D).stop_climb()
	apple.caught = false
	apple.falling = true
	apple.speed = 0.0
	apple.linear_velocity.x = 0.0
	apple.angular_velocity = 0.0
	_falling[apple] = cell
	_open_fall_span(apple, cell)

func _open_fall_span(apple: RigidBody2D, cell: Vector2i) -> void:
	_clear_fall_span(apple)
	var span: StaticBody2D = board.floor_body(cell.y)
	if span == null:
		return
	apple.add_collision_exception_with(span)
	_fall_spans[apple] = span

func _clear_fall_span(apple: RigidBody2D) -> void:
	var span: StaticBody2D = _fall_spans.get(apple)
	if span == null:
		return
	if is_instance_valid(apple):
		apple.remove_collision_exception_with(span)
	_fall_spans.erase(apple)

func splat_apple(apple: RigidBody2D) -> void:
	_falling.erase(apple)
	_clear_fall_span(apple)
	PlayLog.apple_event("splat", apple)
	apple.play_splat()
	round.on_apple_splatted(apple.splat_points())

func _finish_knock_land(apple: CrabbyAppleFunPhysics2D, land_cell: Vector2i) -> void:
	_falling.erase(apple)
	_clear_fall_span(apple)
	apple.falling = false
	apple.dying = false
	var fallen: int = apple.smash_floor - board.floor_number(land_cell)
	PlayLog.apple_event("knock_land", apple, {"cell": land_cell, "fallen": fallen})
	if fallen >= apple.floors_to_splat():
		PlayLog.apple_event("splat", apple, {"cell": land_cell, "fallen": fallen})
		apple.play_splat()
		round.on_apple_splatted(apple.splat_points())
		return
	place_apple(apple, land_cell)
	apple.begin_stun()

func _cell_for_apple(apple: RigidBody2D) -> Vector2i:
	for cell in _hole_apples.keys():
		if _hole_apples[cell] == apple:
			return cell
	return Vector2i(-1, -1)

func _step_fall(apple: RigidBody2D) -> void:
	if not is_instance_valid(apple):
		_falling.erase(apple)
		return
	var walker := apple as CrabbyAppleFunPhysics2D
	var from_cell: Vector2i = _falling[apple]
	_restore_cleared_holes(apple, from_cell)
	if apple.body_top() > _floor_bottom(from_cell):
		_clear_fall_span(apple)
	var caught := _stuck_apple_below(walker, from_cell)
	if caught != null and _resting_on_apple(walker, caught):
		var hole := _cell_for_apple(caught)
		if hole.x >= 0:
			PlayLog.apple_event("chain", walker, {"onto": PlayLog.apple_fields(caught).get("apple", ""), "cell": hole})
			knock_through(caught)
			round.on_apple_chained()
			_finish_knock_land(walker, hole)
		return
	if apple.linear_velocity.y > 8.0:
		return
	var feet: Vector2 = apple.feet_position()
	var land_cell: Vector2i = board.cell_at(feet)
	if board.is_hole(land_cell) and board.hole_gap(feet, land_cell):
		return
	var stand: Vector2 = board.stand_position(land_cell)
	if feet.y < stand.y - 2.0:
		return
	_finish_knock_land(walker, land_cell)

func _stuck_apple_below(apple: CrabbyAppleFunPhysics2D, from_cell: Vector2i) -> CrabbyAppleFunPhysics2D:
	var bounds: Rect2i = board.used_cells()
	var last_row := bounds.position.y + bounds.size.y
	for row in range(from_cell.y + 1, last_row):
		var other := stuck_apple_in(Vector2i(from_cell.x, row))
		if other != null and other != apple:
			return other
	return null

func _resting_on_apple(apple: CrabbyAppleFunPhysics2D, other: CrabbyAppleFunPhysics2D) -> bool:
	if apple.linear_velocity.y > 8.0:
		return false
	var cell := _cell_for_apple(other)
	var cup: AnimatableBody2D = _cups.get(cell)
	for body in apple.get_colliding_bodies():
		if body == other or body == cup:
			return true
	if absf(apple.global_position.x - other.global_position.x) > 16.0:
		return false
	return apple.feet_position().y >= other.body_top() - 2.0

func _restore_cleared_holes(apple: RigidBody2D, from_cell: Vector2i) -> void:
	var feet_cell: Vector2i = board.cell_at(apple.feet_position())
	var last_row := maxi(from_cell.y, feet_cell.y)
	for row in range(from_cell.y, last_row + 1):
		var hole := Vector2i(from_cell.x, row)
		if not board.is_hole(hole) or _cups.has(hole):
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
		PlayLog.apple_event("catch", apple, {"cell": cell, "cup": "existing"})
		return _cups[cell]
	var cup := HOLE_CUP.instantiate() as AnimatableBody2D
	cup.position = board.cup_position(cell)
	cup.add_to_group("hole_cup")
	add_child(cup)
	_cups[cell] = cup
	_hole_apples[cell] = apple
	apple.caught = true
	apple.speed = 0.0
	apple.linear_velocity.x = 0.0
	apple.angular_velocity = 0.0
	_start_stuck_timer(cell)
	PlayLog.apple_event("catch", apple, {"cell": cell})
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
	var apple: CrabbyAppleFunPhysics2D = _hole_apples.get(cell)
	if apple != null:
		apple.board = board
		apple.resume_after_escape()
		_hole_apples.erase(cell)
		PlayLog.apple_event("climb_out", apple, {"cell": cell})
	_lifts.erase(cell)

func play_scoop_sound(opening: bool, cell: Vector2i) -> void:
	if opening or stuck_apple_in(cell) == null:
		play_sound("dig")
	else:
		play_sound("smash")

func play_sound(kind: String) -> void:
	sounds.play(kind)
