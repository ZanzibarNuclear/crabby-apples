class_name ShovelerBasic2D
extends Area2D

signal smash
signal dig
signal smash_began
signal dig_began
signal started
signal caught
signal landed

const NORMAL_SPEED := 20.0
const DIRT_WALK_SPEED := NORMAL_SPEED * 2.0 / 3.0
const FALL_SPEED := NORMAL_SPEED * 2.0
const DISMOUNT_PIXELS := 4.0
const CLIMB_X_NUDGE := 1.0
const LINEUP_FRACTION := 1.0 / 3.0
const LINEUP_INSET := 1.0
const SHOVEL_BEAT := preload("res://2d-basic/crabby_timing.gd").SCOOP_BEAT

@export var board: CrabbyGameBoardBasic2D

@onready var _animation: AnimatedSprite2D = $ShovelerSprite

var rig: RigHooks
var speed := 0.0
var direction := Vector2i.LEFT
var _scoops_left := 0
var _shovel_signal: Signal
var _climbing := false
var _climb_dir := Vector2i.ZERO
var _dismount := Vector2i.ZERO
var _climb_intent := Vector2i.ZERO
var _falling := false
var _landing := false
var _land_left := 0.0
var _lining_up := false
var _lineup_x := 0.0
var _lineup_opening := false
var _started := false
var _dead := false
var _start := Vector2.ZERO
var _just_pressed := {}

var _climb := ShovelerClimbBasic2D.new()
var _tool := ShovelerToolBasic2D.new()

func _ready() -> void:
	rig = RigHooks.new(self)
	_start = global_position
	face_front()
	$ShovelTimer.autostart = false
	$ShovelTimer.one_shot = false
	$ShovelTimer.wait_time = SHOVEL_BEAT
	_match_shovel_loop()

func _match_shovel_loop() -> void:
	var frames: SpriteFrames = _animation.sprite_frames
	var units := 0.0
	for i in frames.get_frame_count("shovel"):
		units += frames.get_frame_duration("shovel", i)
	frames.set_animation_speed("shovel", units / SHOVEL_BEAT)

func go_left() -> void:
	direction = Vector2i.LEFT
	speed = NORMAL_SPEED
	$ShovelerSprite.flip_h = false
	note_first_step()

func go_right() -> void:
	direction = Vector2i.RIGHT
	speed = NORMAL_SPEED
	$ShovelerSprite.flip_h = true
	note_first_step()

func note_first_step() -> void:
	if _started or _dead:
		return
	_started = true
	started.emit()

func die() -> void:
	if _dead:
		return
	_dead = true
	speed = 0
	_climbing = false
	_falling = false
	_landing = false
	_lining_up = false
	$ShovelTimer.stop()
	show_pose("dead")
	PlayLog.shoveler_event("death", self)
	caught.emit()

func is_dead() -> bool:
	return _dead

func game() -> CrabbyApplesBasic2D:
	return get_parent() as CrabbyApplesBasic2D

func shovel_timer() -> Timer:
	return $ShovelTimer

func shovel_sprite() -> AnimatedSprite2D:
	return _animation

func mark_start(feet: Vector2) -> void:
	_start = feet
	global_position = feet

func reset_round() -> void:
	_dead = false
	_started = false
	speed = 0.0
	direction = Vector2i.LEFT
	_climbing = false
	_climb_dir = Vector2i.ZERO
	_dismount = Vector2i.ZERO
	_climb_intent = Vector2i.ZERO
	_falling = false
	_landing = false
	_land_left = 0.0
	_lining_up = false
	_lineup_opening = false
	_scoops_left = 0
	$ShovelTimer.stop()
	global_position = _start
	face_front()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo() or not event.is_pressed():
		return
	for action in ["ui_left", "ui_right", "ui_up", "ui_down", "dig", "smash"]:
		if event.is_action_pressed(action):
			_just_pressed[action] = true

func just(action: String) -> bool:
	return _just_pressed.get(action, false)

func _process(delta: float) -> void:
	_tick(delta)
	_just_pressed.clear()

func _tick(delta: float) -> void:
	if _dead or board == null:
		return
	if _apple_body_touch():
		return
	if _tool.hold(self):
		return
	if _climbing:
		_climb.tick(self, delta)
		return
	if _falling:
		_fall(delta)
		return
	if _landing:
		_tick_landing(delta)
		return
	if _lining_up and not _tool.give_up_lineup(self):
		_tool.step_lineup(self, delta)
		return
	_walk(delta)

func _walk(delta: float) -> void:
	var on_floor: bool = board.is_walkable(get_feet_position())
	if on_floor:
		if just("dig"):
			var stuck := _stuck_apple_for_dig()
			if stuck != null:
				stuck.hurry_escape()
				return
			if _tool.begin_lineup(self, true):
				return
		elif just("smash"):
			if _tool.begin_lineup(self, false):
				return

	if just("ui_left"):
		go_left()
	elif just("ui_right"):
		go_right()
	elif on_floor and just("ui_up"):
		_climb.try_vertical(self, Vector2i.UP)
	elif on_floor and just("ui_down"):
		_climb.try_vertical(self, Vector2i.DOWN)

	if _climbing or speed == 0 or direction.y != 0:
		return
	if is_zero_approx(delta):
		return

	show_pose("carry")
	var feet := get_feet_position()
	var step: Vector2 = Vector2(direction) * _pace(feet) * delta
	var next := feet + step
	if board.hole_gap(feet) or board.hole_gap(next):
		var gap_feet := next if board.hole_gap(next) else feet
		var hole: Vector2i = board.feet_cell(gap_feet)
		if _stuck_apple_in(hole) != null:
			speed = 0
			return
		start_fall(board.cell_x(hole))
		return
	if not board.is_walkable(next):
		speed = 0
		_climb_intent = Vector2i.ZERO
		return

	var from_x := position.x
	position += step
	_keep_inside_board()
	if not is_zero_approx(step.x) and is_equal_approx(position.x, from_x):
		speed = 0
		_climb_intent = Vector2i.ZERO
		return
	_climb.grab(self)

func start_fall(x: float) -> void:
	_falling = true
	_climb_intent = Vector2i.ZERO
	speed = FALL_SPEED
	PlayLog.shoveler_event("fall", self)
	var feet := get_feet_position()
	feet.x = x
	global_position = feet
	$ShovelerSprite.flip_h = false
	_hold_fall_frame(0)

func _fall(delta: float) -> void:
	_hold_fall_frame(0)
	var feet := get_feet_position()
	var land_y: float = board.landing_line(feet)
	var apple := _hole_apple_under(feet)
	if apple != null and apple.is_escaping():
		land_y = apple.get_feet_position().y
	elif apple != null and apple.hole_floor_y() < land_y:
		land_y = apple.hole_floor_y()
	var next_y: float = feet.y + FALL_SPEED * delta
	if next_y < land_y:
		feet.y = next_y
		global_position = feet
		if _apple_body_touch():
			return
		return
	global_position = Vector2(feet.x, land_y)
	var eater := _dangerous_apple_here()
	if eater != null:
		PlayLog.shoveler_event("apple_contact", self, {
			"apple": PlayLog.apple_fields(eater).get("apple", ""),
			"harmless": false,
			"falling": true,
		})
		eater.eat_shoveler()
		die()
		return
	if apple != null and _landed_on(apple, land_y):
		PlayLog.shoveler_event("drop_smash", self, {"apple": PlayLog.apple_fields(apple).get("apple", "")})
		board.close_hole(apple.hole_cell())
		apple.smash_through()
	_start_landing()

func _hole_apple_under(feet: Vector2) -> CrabbyBasic2D:
	var cell: Vector2i = board.feet_cell(feet)
	var bounds: Rect2i = board.used_cells()
	for y in range(cell.y, bounds.position.y + bounds.size.y):
		var spot := Vector2i(cell.x, y)
		for other in _live_apples():
			if other.hole_cell() != spot:
				continue
			if other.is_stuck() and other.hole_floor_y() >= feet.y - 0.001:
				return other
			if other.is_escaping() and other.get_feet_position().y >= feet.y - 0.001:
				return other
		if board.catches_fall(spot, feet.y):
			return null
	return null

func _landed_on(apple: CrabbyBasic2D, land_y: float) -> bool:
	if apple.is_escaping():
		return is_equal_approx(land_y, apple.get_feet_position().y)
	return is_equal_approx(land_y, apple.hole_floor_y())

func _dangerous_apple_here() -> CrabbyBasic2D:
	var mine: Rect2 = board.hitbox_of(self)
	for apple in _live_apples():
		if apple.is_harmless():
			continue
		var hit: Rect2 = apple.body_hitbox().intersection(mine)
		if hit.size.x > 0.0 and hit.size.y > 0.0:
			return apple
	return null

func _start_landing() -> void:
	_falling = false
	_landing = true
	speed = 0
	var frames: SpriteFrames = _animation.sprite_frames
	_land_left = frames.get_frame_duration("fall", 1) / frames.get_animation_speed("fall")
	_hold_fall_frame(1)
	PlayLog.shoveler_event("land", self)
	landed.emit()

func _tick_landing(delta: float) -> void:
	_land_left -= delta
	if _land_left > 0.001:
		return
	_landing = false
	face_front()

func _hold_fall_frame(frame_index: int) -> void:
	if _animation.animation != "fall":
		_animation.play("fall")
	_animation.pause()
	_animation.frame = frame_index

func get_feet_position() -> Vector2:
	return global_position

func _pace(feet: Vector2) -> float:
	var cruise: float = speed
	var ahead := feet + Vector2(direction)
	var slow: bool = board.is_partial_hole(board.feet_cell(feet)) or board.is_partial_hole(board.feet_cell(ahead))
	if cruise > 0.0 and slow:
		return DIRT_WALK_SPEED
	return cruise

func show_pose(anim_name: String) -> void:
	if _dead and anim_name != "dead":
		return
	if _animation.animation != anim_name:
		_animation.play(anim_name)

func face_front() -> void:
	if _dead:
		return
	$ShovelerSprite.flip_h = false
	show_pose("face_front")

func _on_shovel_timer_timeout() -> void:
	_tool.on_timeout(self)

func _keep_inside_board() -> void:
	var rect: Rect2 = board.hitbox_of(self)
	var bounds: Rect2 = board.board_rect()
	var push := Vector2.ZERO
	if rect.position.x < bounds.position.x:
		push.x = bounds.position.x - rect.position.x
	elif rect.end.x > bounds.end.x:
		push.x = bounds.end.x - rect.end.x
	if rect.position.y < bounds.position.y:
		push.y = bounds.position.y - rect.position.y
	elif rect.end.y > bounds.end.y:
		push.y = bounds.end.y - rect.end.y
	position += push

func _on_area_entered(area: Area2D) -> void:
	if not area.is_in_group("crabby"):
		return
	if area.is_harmless():
		_bump_harmless(area)
		return
	_apple_body_touch()

func _apple_body_touch() -> bool:
	var mine: Rect2 = board.hitbox_of(self)
	for apple in _live_apples():
		if apple.is_harmless():
			continue
		var hit: Rect2 = apple.body_hitbox().intersection(mine)
		if hit.size.x > 0.0 and hit.size.y > 0.0:
			PlayLog.shoveler_event("apple_contact", self, {
				"apple": PlayLog.apple_fields(apple).get("apple", ""),
				"harmless": false,
				"falling": _falling,
			})
			if _falling:
				apple.eat_shoveler()
			die()
			return true
	return false

func _live_apples() -> Array[CrabbyBasic2D]:
	var root := game()
	if root == null:
		var none: Array[CrabbyBasic2D] = []
		return none
	return root.live_apples()

func _bump_harmless(apple: Area2D) -> void:
	if _falling or _landing:
		return
	if _apple_in_his_hole(apple):
		speed = 0
		_separate_from(apple)
		return
	if direction == Vector2i.RIGHT:
		go_left()
	else:
		go_right()
	_separate_from(apple)

func _separate_from(apple: Area2D) -> void:
	board.nudge_apart_x(self, apple, 1.0, false)

func _apple_in_his_hole(apple: Area2D) -> bool:
	if apple.is_stuck() and absf(get_feet_position().y - apple.hole_floor_y()) <= 2.0:
		return true
	if not apple.is_falling() and not apple.is_stuck():
		return false
	var here: Vector2i = board.feet_cell(get_feet_position())
	var hole: Vector2i = apple.hole_cell()
	if hole == here:
		return true
	return hole.y == here.y and absi(hole.x - here.x) == 1

func _stuck_apple_in(cell: Vector2i) -> CrabbyBasic2D:
	var root := game()
	if root == null:
		return null
	return root.stuck_apple_in(cell)

func _stuck_apple_for_dig() -> CrabbyBasic2D:
	if direction.y != 0:
		return null
	var here: Vector2i = board.feet_cell(get_feet_position())
	var apple := _stuck_apple_in(here)
	if apple != null:
		return apple
	return _stuck_apple_in(here + direction)

# Tool and climb helpers read/write rig instead of private fields.
class RigHooks:
	var _shoveler: ShovelerBasic2D

	func _init(shoveler: ShovelerBasic2D) -> void:
		_shoveler = shoveler

	var lining_up: bool:
		get:
			return _shoveler._lining_up
		set(value):
			_shoveler._lining_up = value

	var lineup_x: float:
		get:
			return _shoveler._lineup_x
		set(value):
			_shoveler._lineup_x = value

	var lineup_opening: bool:
		get:
			return _shoveler._lineup_opening
		set(value):
			_shoveler._lineup_opening = value

	var scoops_left: int:
		get:
			return _shoveler._scoops_left
		set(value):
			_shoveler._scoops_left = value

	var shovel_signal: Signal:
		get:
			return _shoveler._shovel_signal
		set(value):
			_shoveler._shovel_signal = value

	var climbing: bool:
		get:
			return _shoveler._climbing
		set(value):
			_shoveler._climbing = value

	var climb_dir: Vector2i:
		get:
			return _shoveler._climb_dir
		set(value):
			_shoveler._climb_dir = value

	var dismount: Vector2i:
		get:
			return _shoveler._dismount
		set(value):
			_shoveler._dismount = value

	var climb_intent: Vector2i:
		get:
			return _shoveler._climb_intent
		set(value):
			_shoveler._climb_intent = value
