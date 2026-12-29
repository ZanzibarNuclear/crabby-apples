class_name ShovelerFunPhysics2D
extends CharacterBody2D

# Standing pose. Both collision shapes share this bottom.
const FEET_FROM_ORIGIN := 12.0
const SPEED := 20.0
const DIRT_WALK_SPEED := SPEED * 2.0 / 3.0
const CENTER_PULL := 12.0
const FLOOR_SLACK := 1.0
const DISMOUNT_PIXELS := 4.0
const CLIMB_CENTER_SLACK := 4.0
const LAND_TIME := 0.2
const SIDEWAYS_SHIFT := 2.5
const SCOOP_BEAT := 0.6
const LINEUP_FRACTION := 1.0 / 3.0
const LINEUP_INSET := 1.0
const LINEUP_SLACK := 1.0
# Fun With Physics fall acceleration. Project default stays 980 for 2D Physics.
const GRAVITY := 600.0

var board: Node2D
var direction := Vector2i.LEFT
var speed := 0.0
var _climbing := false
var _climb_dir := Vector2i.ZERO
var _climb_column := -1
var _dismount := Vector2i.ZERO
var _climb_intent := Vector2i.ZERO
var _falling := false
var _landing := false
var _land_left := 0.0
var _dead := false
var _started := false
var _start := Vector2.ZERO
var _fall_hole := Vector2i(-1, -1)
var _fall_span: StaticBody2D
var _lining_up := false
var _lineup_x := 0.0
var _lineup_opening := false
var _scooping := false
var _scoops_left := 0
var _scoop_wait := 0.0
var _scoop_cell := Vector2i(-1, -1)

func _ready() -> void:
	add_to_group("shoveler")
	if board == null and get_parent() != null:
		board = get_parent().get("board")
	_start = global_position
	_match_shovel_loops()
	face_front()

func feet_position() -> Vector2:
	return global_position + Vector2(0, FEET_FROM_ORIGIN)

func get_feet_position() -> Vector2:
	return feet_position()

func go_left() -> void:
	direction = Vector2i.LEFT
	speed = SPEED
	_show_carry()
	_note_first_step()

func go_right() -> void:
	direction = Vector2i.RIGHT
	speed = SPEED
	_show_carry()
	_note_first_step()

func _note_first_step() -> void:
	if _started or _dead:
		return
	_started = true
	var game := get_parent()
	if game != null and game.has_method("begin_apples"):
		game.begin_apples()

func face_front() -> void:
	if _dead:
		return
	speed = 0.0
	_climbing = false
	_climb_dir = Vector2i.ZERO
	_climb_column = -1
	_dismount = Vector2i.ZERO
	_climb_intent = Vector2i.ZERO
	_falling = false
	_landing = false
	_stop_shovel()
	_restore_fall_span()
	_fall_hole = Vector2i(-1, -1)
	velocity = Vector2.ZERO
	$AnimatedSprite2D.flip_h = false
	_show_pose("face-front")
	_use_front_shape()

func is_dead() -> bool:
	return _dead

func is_falling() -> bool:
	return _falling or _landing

func mark_start(origin: Vector2) -> void:
	_start = origin
	global_position = origin
	velocity = Vector2.ZERO

func reset_round() -> void:
	_dead = false
	_started = false
	speed = 0.0
	direction = Vector2i.LEFT
	_scooping = false
	_scoops_left = 0
	_scoop_wait = 0.0
	_scoop_cell = Vector2i(-1, -1)
	_lining_up = false
	_lineup_opening = false
	_land_left = 0.0
	_stop_climb()
	face_front()
	global_position = _start
	velocity = Vector2.ZERO

func die() -> void:
	if _dead:
		return
	_dead = true
	speed = 0.0
	_climbing = false
	_falling = false
	_landing = false
	_stop_shovel()
	_restore_fall_span()
	_fall_hole = Vector2i(-1, -1)
	velocity = Vector2.ZERO
	$AnimatedSprite2D.flip_h = false
	_show_pose("dead")
	_use_front_shape()
	PlayLog.shoveler_event("death", self)
	var game := get_parent()
	if game != null and game.has_method("on_shoveler_died"):
		game.on_shoveler_died()

func stop_at_apple() -> void:
	if _dead or _falling or _landing:
		return
	speed = 0.0
	_climb_intent = Vector2i.ZERO
	velocity = Vector2.ZERO

func touching_apple(apple: Node2D) -> bool:
	for index in get_slide_collision_count():
		if get_slide_collision(index).get_collider() == apple:
			return true
	return false

func handle_apple_contact(apple: Node2D) -> void:
	if _dead or apple == null:
		return
	if apple is CrabbyAppleFunPhysics2D and (apple as CrabbyAppleFunPhysics2D).is_harmless():
		stop_at_apple()
		return
	if apple is CrabbyAppleFunPhysics2D and is_falling():
		(apple as CrabbyAppleFunPhysics2D).eat_shoveler()
	PlayLog.shoveler_event("apple_contact", self, {
		"apple": PlayLog.apple_fields(apple).get("apple", "") if apple is CrabbyAppleFunPhysics2D else str(apple),
		"harmless": false,
		"falling": is_falling(),
	})
	die()

func _physics_process(delta: float) -> void:
	if board == null or _dead:
		return
	if _landing:
		_tick_landing(delta)
		return
	if _climbing:
		_tick_climb(delta)
		return
	if _falling:
		_tick_fall(delta)
		return
	if _scooping:
		_tick_scoop(delta)
		return
	if _lining_up:
		_tick_lineup(delta)
		return
	_tick_walk(delta)

func _tick_walk(delta: float) -> void:
	_read_walk_input()
	if _lining_up or _scooping:
		return
	_try_grab_ladder()
	if _climbing:
		_tick_climb(delta)
		return
	if _in_hole_gap() and _hole_apple_here() != null:
		speed = 0.0
		velocity.x = 0.0
		move_and_slide()
		_check_apple_contacts()
		return
	if _should_fall():
		_start_fall()
		_tick_fall(delta)
		return
	if not is_on_floor():
		velocity.y += GRAVITY * delta
	else:
		velocity.y = 0.0
	_steer_toward_ladder()
	velocity.x = float(direction.x) * _pace()
	move_and_slide()
	_handle_walk_contacts()
	if speed <= 0.0:
		velocity.x = 0.0
	_try_grab_ladder()
	_check_apple_contacts()

func _tick_climb(delta: float) -> void:
	_check_apple_contacts()
	if _dead:
		return
	if _holding_harmless_apple():
		velocity = Vector2.ZERO
		move_and_slide()
		return
	_read_climb_input()
	if not _climbing:
		return
	_show_pose("climb")
	_use_front_shape()
	var feet := feet_position()
	var lines: Array[float] = board.shaft_feet_lines(board.ladder_cell_near(feet, _climb_column))
	if lines.is_empty():
		_finish_facing_front()
		return
	if _dismount != Vector2i.ZERO:
		var behind: float = board.floor_line_behind(feet.y, _climb_dir, lines, DISMOUNT_PIXELS)
		if behind != INF:
			_dismount_at()
			return
		var ahead: float = board.floor_line_ahead(feet.y, _climb_dir, lines)
		if ahead == INF:
			_dismount_at()
			return
		if _reached_line(feet.y, ahead):
			_dismount_at()
			return
	else:
		var end_line: float = lines[0] if _climb_dir == Vector2i.UP else lines[lines.size() - 1]
		if _reached_line(feet.y, end_line):
			_finish_facing_front()
			return
	var target_x: float = board.cell_center(Vector2i(_climb_column, 0)).x
	velocity.x = clampf((target_x - global_position.x) * CENTER_PULL, -SPEED, SPEED)
	velocity.y = float(_climb_dir.y) * SPEED
	move_and_slide()
	_handle_climb_contacts()
	_check_apple_contacts()
	if _dead:
		return
	if _dismount != Vector2i.ZERO and _reached_line(feet_position().y, board.floor_line_ahead(feet.y, _climb_dir, lines)):
		_dismount_at()
	elif _dismount == Vector2i.ZERO:
		var end_after: float = lines[0] if _climb_dir == Vector2i.UP else lines[lines.size() - 1]
		if _reached_line(feet_position().y, end_after):
			_finish_facing_front()

func _tick_fall(delta: float) -> void:
	_hold_fall_frame(0)
	_use_front_shape()
	_clear_passed_hole()
	_open_hole_underfoot()
	if _fall_hole.x >= 0:
		var target_x: float = board.cell_center(_fall_hole).x
		velocity.x = clampf((target_x - global_position.x) * CENTER_PULL, -SPEED, SPEED)
	else:
		velocity.x = 0.0
	velocity.y += GRAVITY * delta
	move_and_slide()
	_check_apple_contacts()
	if _dead:
		return
	if _land_on_hole_apple():
		return
	if is_on_floor() and velocity.y >= 0.0 and not _in_hole_gap():
		_start_landing()

func _tick_landing(delta: float) -> void:
	_hold_fall_frame(1)
	_use_front_shape()
	velocity = Vector2.ZERO
	move_and_slide()
	_land_left -= delta
	if _land_left > 0.001:
		return
	face_front()

func _read_walk_input() -> void:
	var on_floor := is_on_floor() and not _should_fall()
	if on_floor and Input.is_action_just_pressed("dig"):
		if _hurry_stuck_apple():
			return
		if _begin_lineup(true):
			return
	elif on_floor and Input.is_action_just_pressed("smash"):
		if _begin_lineup(false):
			return
	if Input.is_action_just_pressed("ui_left"):
		go_left()
	elif Input.is_action_just_pressed("ui_right"):
		go_right()
	elif on_floor and Input.is_action_just_pressed("ui_up"):
		_try_vertical(Vector2i.UP)
	elif on_floor and Input.is_action_just_pressed("ui_down"):
		_try_vertical(Vector2i.DOWN)

func _read_climb_input() -> void:
	if Input.is_action_just_pressed("ui_up") and board.can_climb(feet_position(), Vector2i.UP):
		_climb_dir = Vector2i.UP
	elif Input.is_action_just_pressed("ui_down") and board.can_climb(feet_position(), Vector2i.DOWN):
		_climb_dir = Vector2i.DOWN
	if Input.is_action_just_pressed("ui_left"):
		_dismount = Vector2i.LEFT
	elif Input.is_action_just_pressed("ui_right"):
		_dismount = Vector2i.RIGHT

func _try_vertical(dir: Vector2i) -> void:
	if _can_start_climb(dir):
		_start_climb(dir)
	elif speed > 0.0 or _on_climbable_ladder(dir):
		_climb_intent = dir

func _try_grab_ladder() -> void:
	if _climb_intent == Vector2i.ZERO:
		return
	if _can_start_climb(_climb_intent):
		_start_climb(_climb_intent)
	elif board.is_ladder_cell(board.feet_cell(feet_position())) and not _on_climbable_ladder(_climb_intent):
		_climb_intent = Vector2i.ZERO

func _can_start_climb(dir: Vector2i) -> bool:
	return _on_climbable_ladder(dir) and _near_ladder_center()

func _on_climbable_ladder(dir: Vector2i) -> bool:
	return board.can_climb(feet_position(), dir)

func _near_ladder_center() -> bool:
	var cell: Vector2i = board.feet_cell(feet_position())
	if not board.is_ladder_cell(cell):
		return false
	return absf(feet_position().x - board.cell_center(cell).x) <= CLIMB_CENTER_SLACK

func _steer_toward_ladder() -> void:
	if _climb_intent == Vector2i.ZERO or not _on_climbable_ladder(_climb_intent):
		return
	if _near_ladder_center():
		return
	var cell: Vector2i = board.feet_cell(feet_position())
	var center_x: float = board.cell_center(cell).x
	if feet_position().x < center_x:
		go_right()
	else:
		go_left()

func _start_climb(dir: Vector2i) -> void:
	_note_first_step()
	var cell: Vector2i = board.feet_cell(feet_position())
	_climbing = true
	_climb_dir = dir
	_climb_column = cell.x
	_dismount = Vector2i.ZERO
	_climb_intent = Vector2i.ZERO
	speed = SPEED
	motion_mode = MOTION_MODE_FLOATING
	_set_floor_pass(true)
	_show_pose("climb")
	_use_front_shape()

func _dismount_at() -> void:
	var side := _dismount
	_stop_climb()
	if side == Vector2i.RIGHT:
		go_right()
	else:
		go_left()

func _finish_facing_front() -> void:
	_stop_climb()
	face_front()

func _stop_climb() -> void:
	_climbing = false
	_climb_dir = Vector2i.ZERO
	_climb_column = -1
	_dismount = Vector2i.ZERO
	motion_mode = MOTION_MODE_GROUNDED
	_set_floor_pass(false)
	velocity = Vector2.ZERO

func _start_fall() -> void:
	_falling = true
	_climb_intent = Vector2i.ZERO
	speed = 0.0
	$AnimatedSprite2D.flip_h = false
	_hold_fall_frame(0)
	_use_front_shape()
	_open_hole_underfoot()
	PlayLog.shoveler_event("fall", self, {"hole": _fall_hole})

func _start_landing() -> void:
	_falling = false
	_landing = true
	_land_left = LAND_TIME
	speed = 0.0
	velocity = Vector2.ZERO
	_restore_fall_span()
	_hold_fall_frame(1)
	PlayLog.shoveler_event("land", self)
	var game := get_parent()
	if game != null and game.has_method("round_over") and game.round_over():
		return
	if game != null and game.has_method("play_sound"):
		game.play_sound("ooph")

func _should_fall() -> bool:
	if not _in_hole_gap():
		return false
	return _hole_apple_here() == null

func _in_hole_gap() -> bool:
	var feet := feet_position()
	var cell: Vector2i = board.feet_cell(feet)
	return board.is_hole(cell) and board.hole_gap(feet, cell)

func _open_hole_underfoot() -> void:
	if not _in_hole_gap():
		return
	var cell: Vector2i = board.feet_cell(feet_position())
	_fall_hole = cell
	var span: StaticBody2D = board.floor_body(cell.y)
	if span == null or span == _fall_span:
		return
	_restore_fall_span()
	_fall_span = span
	add_collision_exception_with(span)

func _clear_passed_hole() -> void:
	if _fall_span == null or _fall_hole.x < 0:
		return
	if feet_position().y <= board.climb_feet_y(_fall_hole) + 8.0:
		return
	_restore_fall_span()
	_fall_hole = Vector2i(-1, -1)

func _restore_fall_span() -> void:
	if _fall_span == null:
		return
	remove_collision_exception_with(_fall_span)
	_fall_span = null

func _handle_walk_contacts() -> void:
	for index in get_slide_collision_count():
		var collision := get_slide_collision(index)
		var collider := collision.get_collider()
		if collider == null:
			continue
		if collider.is_in_group("apple"):
			handle_apple_contact(collider)
			return
		if _is_wall(collider) and speed > 0.0:
			_stop_at_wall()
			return

func _handle_climb_contacts() -> void:
	for index in get_slide_collision_count():
		var collider := get_slide_collision(index).get_collider()
		if collider != null and collider.is_in_group("apple"):
			handle_apple_contact(collider)
			return

func _check_apple_contacts() -> void:
	if _dead:
		return
	var game := get_parent()
	if game == null or not game.has_method("live_apples"):
		return
	var harmless: Node2D = null
	for apple in game.live_apples():
		if not touching_apple(apple) and not apple.touching_shoveler():
			continue
		if apple.is_harmless():
			harmless = apple
			continue
		handle_apple_contact(apple)
		return
	if harmless != null:
		handle_apple_contact(harmless)

func _hole_apple_here() -> CrabbyAppleFunPhysics2D:
	var game := get_parent()
	if game == null or not game.has_method("hole_apple_in"):
		return null
	var cell: Vector2i = board.feet_cell(feet_position())
	var apple: CrabbyAppleFunPhysics2D = game.hole_apple_in(cell)
	if apple != null:
		return apple
	if _fall_hole.x >= 0:
		return game.hole_apple_in(_fall_hole)
	return null

func _land_on_hole_apple() -> bool:
	var apple := _hole_apple_underfoot()
	if apple == null:
		return false
	if not apple.caught and not apple.is_harmless():
		handle_apple_contact(apple)
		return _dead
	var game := get_parent()
	if game != null and game.has_method("knock_through"):
		PlayLog.shoveler_event("drop_smash", self, {"apple": PlayLog.apple_fields(apple).get("apple", "")})
		game.knock_through(apple)
	_start_landing()
	return true

func _hole_apple_underfoot() -> CrabbyAppleFunPhysics2D:
	var game := get_parent()
	if game == null or not game.has_method("hole_apple_in"):
		return null
	for index in get_slide_collision_count():
		var collider := get_slide_collision(index).get_collider()
		if collider == null:
			continue
		if collider is CrabbyAppleFunPhysics2D:
			var apple := collider as CrabbyAppleFunPhysics2D
			if apple.caught or game.apple_is_escaping(apple):
				return apple
		if collider.is_in_group("hole_cup") and game.has_method("apple_for_cup"):
			var held: CrabbyAppleFunPhysics2D = game.apple_for_cup(collider)
			if held != null:
				return held
	var feet := feet_position()
	var cell: Vector2i = board.feet_cell(feet)
	var bounds: Rect2i = board.used_cells()
	var last_row := bounds.position.y + bounds.size.y
	for row in range(maxi(cell.y - 1, bounds.position.y), last_row):
		var spot := Vector2i(cell.x, row)
		var apple: CrabbyAppleFunPhysics2D = game.hole_apple_in(spot)
		if apple == null:
			continue
		if not apple.caught and not game.apple_is_escaping(apple):
			continue
		var cup_y: float = board.cup_position(spot).y
		if absf(feet.x - board.cell_center(spot).x) <= 12.0 and feet.y >= cup_y - 10.0:
			return apple
	return null

func _holding_harmless_apple() -> bool:
	var game := get_parent()
	if game == null or not game.has_method("live_apples"):
		return false
	for apple in game.live_apples():
		if apple.is_harmless() and (touching_apple(apple) or apple.touching_shoveler()):
			return true
	return false

func _hurry_stuck_apple() -> bool:
	if direction.y != 0:
		return false
	var game := get_parent()
	if game == null or not game.has_method("hurry_apple"):
		return false
	var here: Vector2i = board.feet_cell(feet_position())
	if game.hurry_apple(here):
		return true
	return game.hurry_apple(here + direction)

func _stop_at_wall() -> void:
	speed = 0.0
	_climb_intent = Vector2i.ZERO
	velocity.x = 0.0

func _is_wall(collider: Object) -> bool:
	if collider is FloorSpanFunPhysics2D:
		return false
	return collider is StaticBody2D

func _reached_line(feet_y: float, line: float) -> bool:
	if line == INF:
		return false
	if _climb_dir.y < 0:
		return feet_y <= line + FLOOR_SLACK
	return feet_y >= line - FLOOR_SLACK

func _set_floor_pass(pass_through: bool) -> void:
	if board == null:
		return
	for span in board.floor_bodies():
		if pass_through:
			add_collision_exception_with(span)
		else:
			remove_collision_exception_with(span)

func _show_carry() -> void:
	$AnimatedSprite2D.flip_h = direction.x > 0
	_show_pose("carry")
	_use_sideways_shape()

func _show_pose(anim_name: String) -> void:
	if _dead and anim_name != "dead":
		return
	var sprite := $AnimatedSprite2D as AnimatedSprite2D
	if sprite.animation != anim_name or not sprite.is_playing():
		sprite.play(anim_name)

func _hold_fall_frame(frame_index: int) -> void:
	var sprite := $AnimatedSprite2D as AnimatedSprite2D
	if sprite.animation != "fall":
		sprite.play("fall")
	sprite.pause()
	sprite.frame = frame_index

func _use_front_shape() -> void:
	$FacingFront.disabled = false
	$Sideways.disabled = true

func _use_sideways_shape() -> void:
	$Sideways.position.x = SIDEWAYS_SHIFT if direction.x > 0 else -SIDEWAYS_SHIFT
	$FacingFront.disabled = true
	$Sideways.disabled = false

func _match_shovel_loops() -> void:
	var frames: SpriteFrames = $AnimatedSprite2D.sprite_frames
	for anim_name in ["dig", "smash"]:
		var units := 0.0
		for i in frames.get_frame_count(anim_name):
			units += frames.get_frame_duration(anim_name, i)
		frames.set_animation_speed(anim_name, units / SCOOP_BEAT)

func _begin_lineup(opening: bool) -> bool:
	if direction.y != 0:
		return false
	var feet := feet_position()
	var here: Vector2i = board.feet_cell(feet)
	var target: Vector2i = here
	var found: bool = _into_tile(feet.x, here) < board.tile_width() * LINEUP_FRACTION and _can_work(here, opening)
	if not found:
		target = here + direction
		var bounds: Rect2i = board.used_cells()
		while bounds.has_point(target):
			if _can_work(target, opening):
				found = true
				break
			target += direction
	if not found:
		return false
	_lining_up = true
	_lineup_x = _stand_x(target)
	_lineup_opening = opening
	_scoop_cell = target
	speed = 0.0
	_climb_intent = Vector2i.ZERO
	$AnimatedSprite2D.flip_h = direction == Vector2i.RIGHT
	_show_pose("carry")
	_use_sideways_shape()
	if absf(feet.x - _lineup_x) <= LINEUP_SLACK:
		_finish_lineup()
	return true

func _tick_lineup(delta: float) -> void:
	if Input.is_action_just_pressed("ui_left") or Input.is_action_just_pressed("ui_right"):
		_stop_shovel()
		_show_carry()
		return
	_check_apple_contacts()
	if _dead:
		return
	if _should_fall():
		_stop_shovel()
		_start_fall()
		_tick_fall(delta)
		return
	_show_pose("carry")
	_use_sideways_shape()
	var dx: float = _lineup_x - feet_position().x
	if absf(dx) <= LINEUP_SLACK:
		velocity = Vector2.ZERO
		move_and_slide()
		_finish_lineup()
		return
	# Step onto the stand point without turning away from the brick.
	speed = SPEED
	if not is_on_floor():
		velocity.y += GRAVITY * delta
	else:
		velocity.y = 0.0
	velocity.x = signf(dx) * SPEED
	move_and_slide()
	if _blocked_from_lineup():
		_finish_lineup()

func _pace() -> float:
	if speed <= 0.0:
		return 0.0
	var feet := feet_position()
	var ahead := feet + Vector2(direction)
	if board.is_partial_hole(board.feet_cell(feet)) or board.is_partial_hole(board.feet_cell(ahead)):
		return DIRT_WALK_SPEED
	return speed

func _finish_lineup() -> void:
	_lining_up = false
	var scoops: int = _scoop_count()
	if scoops <= 0:
		speed = 0.0
		_show_carry()
		return
	_scooping = true
	_scoops_left = scoops
	_scoop_wait = SCOOP_BEAT
	speed = 0.0
	velocity = Vector2.ZERO
	_begin_swing()

func _tick_scoop(delta: float) -> void:
	if Input.is_action_just_pressed("ui_left") or Input.is_action_just_pressed("ui_right"):
		_stop_shovel()
		if Input.is_action_just_pressed("ui_left"):
			go_left()
		else:
			go_right()
		return
	speed = 0.0
	velocity = Vector2.ZERO
	move_and_slide()
	_check_apple_contacts()
	if _dead:
		return
	_scoop_wait -= delta
	if _scoop_wait > 0.0:
		return
	_apply_scoop()
	_scoops_left -= 1
	if _scoops_left > 0:
		_scoop_wait = SCOOP_BEAT
		_begin_swing()
		return
	_stop_shovel()
	_show_carry()

func _begin_swing() -> void:
	$AnimatedSprite2D.flip_h = direction == Vector2i.RIGHT
	_show_pose("dig" if _lineup_opening else "smash")
	_use_sideways_shape()
	var game := get_parent()
	if game != null and game.has_method("play_scoop_sound"):
		if game.has_method("escaping_apple_in") and game.escaping_apple_in(_scoop_cell) != null:
			return
		game.play_scoop_sound(_lineup_opening, _scoop_cell)

func _apply_scoop() -> void:
	if _lineup_opening:
		board.dig(_scoop_cell)
		return
	var game := get_parent()
	if game != null and game.has_method("escaping_apple_in") and game.escaping_apple_in(_scoop_cell) != null:
		return
	var stuck := _stuck_apple_in(_scoop_cell)
	if stuck != null:
		# Smash drives a stuck apple through. The hole stays open until it passes.
		if _scoops_left <= 1 and game != null and game.has_method("knock_through"):
			game.knock_through(stuck)
		return
	board.fill(_scoop_cell)

func _blocked_from_lineup() -> bool:
	if absf(_lineup_x - feet_position().x) <= LINEUP_SLACK:
		return true
	for index in get_slide_collision_count():
		var collider := get_slide_collision(index).get_collider()
		if collider != null and collider.is_in_group("apple"):
			return absf(_lineup_x - feet_position().x) <= 8.0
	return false

func _stop_shovel() -> void:
	_lining_up = false
	_scooping = false
	_scoops_left = 0
	_scoop_wait = 0.0

func _scoop_count() -> int:
	if not _lineup_opening and _stuck_apple_in(_scoop_cell) != null:
		return 3
	return board.scoops_left(_scoop_cell, _lineup_opening)

func _stuck_apple_in(cell: Vector2i) -> CrabbyAppleFunPhysics2D:
	var game := get_parent()
	if game == null or not game.has_method("stuck_apple_in"):
		return null
	return game.stuck_apple_in(cell)

func _can_work(cell: Vector2i, opening: bool) -> bool:
	if not opening and _stuck_apple_in(cell) != null:
		return board.is_walkable(Vector2(_stand_x(cell), feet_position().y))
	if board.scoops_left(cell, opening) <= 0:
		return false
	return board.is_walkable(Vector2(_stand_x(cell), feet_position().y))

func _stand_x(cell: Vector2i) -> float:
	var left: float = board.cell_x(cell) - board.tile_width() * 0.5
	if direction == Vector2i.RIGHT:
		return left - LINEUP_INSET
	return left + board.tile_width() + LINEUP_INSET

func _into_tile(feet_x: float, cell: Vector2i) -> float:
	var left: float = board.cell_x(cell) - board.tile_width() * 0.5
	if direction == Vector2i.RIGHT:
		return feet_x - left
	return left + board.tile_width() - feet_x
