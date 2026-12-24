extends Area2D

signal smash
signal dig
# The swing is about to start. Sound plays on this, before the animation.
signal smash_began
signal dig_began
# First move in any direction. The apples wait for this.
signal started
# A Crabby hitbox met his. The round is over.
signal caught
# Feet hit the floor after a fall. The knee-bend pose starts here.
signal landed

const NORMAL_SPEED = 20.0
# A scooped floor still holds him, but he picks his way across it.
const DIRT_WALK_SPEED := NORMAL_SPEED * 2.0 / 3.0
# Constant drop, twice the climb speed. Faster but not real gravity.
const FALL_SPEED := NORMAL_SPEED * 2.0
# Still on this floor if he has not climbed past this many pixels.
const DISMOUNT_PIXELS := 4.0
# One pixel right of the ladder center, so the climb pose sits on the rung.
const CLIMB_X_NUDGE := 1.0
# Under this far into a tile, that tile is the hole and he scoots back.
const LINEUP_FRACTION := 1.0 / 3.0
# Stop this far short of the hole so his feet stay on the tile beside it.
const LINEUP_INSET := 1.0
# One shovel loop, and one scoop. The animation speed is set so the loop lasts this long.
const SHOVEL_BEAT := 0.6

@export var board: Node2D

@onready var _animation = $ShovelerSprite

var speed = 0.0
var direction = Vector2i.LEFT
var _scoops_left := 0
# dig or smash. Each emit is still one board step, handled by CrabbyApples.
var _shovel_signal: Signal
var _climbing := false
var _climb_dir := Vector2i.ZERO
var _dismount := Vector2i.ZERO
# Up or down pressed while walking, applied on entering a ladder tile.
var _climb_intent := Vector2i.ZERO
var _falling := false
# Knee-bend hold after a fall, before face front.
var _landing := false
var _land_left := 0.0
# Walking to the edge of the tile he is about to dig or fill.
var _lining_up := false
var _lineup_x := 0.0
var _lineup_opening := false
var _started := false
var _dead := false
var _start := Vector2.ZERO

func _ready():
	_start = global_position
	face_front()
	$ShovelTimer.autostart = false
	$ShovelTimer.one_shot = false
	$ShovelTimer.wait_time = SHOVEL_BEAT
	_match_shovel_loop()

# Dig and smash share these frames. Speed the loop so one pass lasts SHOVEL_BEAT.
func _match_shovel_loop() -> void:
	var frames: SpriteFrames = _animation.sprite_frames
	var units := 0.0
	for i in frames.get_frame_count("shovel"):
		units += frames.get_frame_duration("shovel", i)
	frames.set_animation_speed("shovel", units / SHOVEL_BEAT)

func go_left():
	print("Left over.")
	direction = Vector2i.LEFT
	speed = NORMAL_SPEED
	$ShovelerSprite.flip_h = false
	_note_first_step()

func go_right():
	print("All the right moves.")
	direction = Vector2i.RIGHT
	speed = NORMAL_SPEED
	$ShovelerSprite.flip_h = true
	_note_first_step()

func _note_first_step() -> void:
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
	_show_pose("dead")
	caught.emit()

func is_dead() -> bool:
	return _dead

# Feet for the start of this round. reset_round brings him back here.
func mark_start(feet: Vector2) -> void:
	_start = feet
	global_position = feet

# Next level. He stands where the round began and waits for a first step.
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

func _process(delta):
	if _dead or board == null:
		return
	if _apple_body_touch():
		return
	if _hold_shovel():
		return
	if _climbing:
		_climb(delta)
		return
	if _falling:
		_fall(delta)
		return
	if _landing:
		_tick_landing(delta)
		return
	if _lining_up and not _give_up_lineup():
		_step_lineup(delta)
		return
	_walk(delta)

# Left or right abandons the scoop in progress. Finished scoops stay put.
# True while the shovel is still swinging.
func _hold_shovel() -> bool:
	if $ShovelTimer.is_stopped():
		return false
	if Input.is_action_just_pressed("ui_left") or Input.is_action_just_pressed("ui_right"):
		_stop_shovel()
		print("That hole can wait.")
		return false
	return true

# Left or right gives up the walk to the hole and he just walks.
func _give_up_lineup() -> bool:
	if Input.is_action_just_pressed("ui_left") or Input.is_action_just_pressed("ui_right"):
		_lining_up = false
		return true
	return false

func _walk(delta: float) -> void:
	# Dig, smash, and ladders need him standing. A hole lip still counts as standing.
	var on_floor: bool = board.is_walkable(get_feet_position())
	if on_floor:
		if Input.is_action_just_pressed("dig"):
			var stuck := _stuck_apple_for_dig()
			if stuck != null:
				stuck.hurry_escape()
				return
			if _begin_lineup(true):
				return
		elif Input.is_action_just_pressed("smash"):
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

	if _climbing or speed == 0 or direction.y != 0:
		return
	# A hitch can hand him a frame with no time in it. Standing still then
	# is not a wall, so keep the walk going.
	if is_zero_approx(delta):
		return

	_show_pose("carry")
	var feet := get_feet_position()
	var step: Vector2 = Vector2(direction) * _pace(feet) * delta
	var next := feet + step
	if board.hole_gap(feet) or board.hole_gap(next):
		var gap_feet := next if board.hole_gap(next) else feet
		var hole: Vector2i = board.feet_cell(gap_feet)
		if _stuck_apple_in(hole) != null:
			speed = 0
			return
		_start_fall(board.cell_x(hole))
		return
	if not board.is_walkable(next):
		speed = 0
		_climb_intent = Vector2i.ZERO
		return

	var from_x := position.x
	position += step
	_keep_inside_board()
	# Only a real step that went nowhere means the board edge stopped him.
	if not is_zero_approx(step.x) and is_equal_approx(position.x, from_x):
		speed = 0
		_climb_intent = Vector2i.ZERO
		return
	_grab_ladder()

func _start_fall(x: float) -> void:
	_falling = true
	_climb_intent = Vector2i.ZERO
	speed = FALL_SPEED
	var feet := get_feet_position()
	feet.x = x
	global_position = feet
	$ShovelerSprite.flip_h = false
	_hold_fall_frame(0)
	print("Down he goes!")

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
		eater.eat_shoveler()
		die()
		return
	if apple != null and _landed_on(apple, land_y):
		board.close_hole(apple.hole_cell())
		apple.smash_through()
		print("Landed on that apple and pushed it through.")
	_start_landing()

# A stuck or rising apple in a hole below him catches the fall.
# The search stops at the first solid floor, so an apple under that floor stays put.
func _hole_apple_under(feet: Vector2) -> Area2D:
	var cell: Vector2i = board.feet_cell(feet)
	var bounds: Rect2i = board.used_cells()
	for y in range(cell.y, bounds.position.y + bounds.size.y):
		var spot := Vector2i(cell.x, y)
		for other in get_tree().get_nodes_in_group("crabby"):
			if other.hole_cell() != spot:
				continue
			if other.is_stuck() and other.hole_floor_y() >= feet.y - 0.001:
				return other
			if other.is_escaping() and other.get_feet_position().y >= feet.y - 0.001:
				return other
		if board.catches_fall(spot, feet.y):
			return null
	return null

func _landed_on(apple: Area2D, land_y: float) -> bool:
	if apple.is_escaping():
		return is_equal_approx(land_y, apple.get_feet_position().y)
	return is_equal_approx(land_y, apple.hole_floor_y())

func _dangerous_apple_here() -> Area2D:
	var mine: Rect2 = board.hitbox_of(self)
	for apple in get_tree().get_nodes_in_group("crabby"):
		if apple.is_harmless():
			continue
		var hit: Rect2 = apple.body_hitbox().intersection(mine)
		if hit.size.x > 0.0 and hit.size.y > 0.0:
			return apple
		if absf(apple.global_position.x - global_position.x) <= 12.0 and absf(apple.global_position.y - global_position.y) <= 2.0:
			return apple
	return null

func _start_landing() -> void:
	_falling = false
	_landing = true
	speed = 0
	# Frame 1's duration at the animation speed. The drop itself is not timed
	# by frame 0, because he may fall through more than one floor.
	var frames: SpriteFrames = _animation.sprite_frames
	_land_left = frames.get_frame_duration("fall", 1) / frames.get_animation_speed("fall")
	_hold_fall_frame(1)
	landed.emit()
	print("Ooof.")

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

func _try_vertical(dir: Vector2i) -> void:
	if board.can_climb(get_feet_position(), dir):
		_start_climb(dir)
	elif speed > 0:
		_climb_intent = dir

func _grab_ladder() -> void:
	if _climb_intent == Vector2i.ZERO:
		return
	if board.can_climb(get_feet_position(), _climb_intent):
		_start_climb(_climb_intent)
	elif board.is_ladder_cell(board.feet_cell(get_feet_position())):
		_climb_intent = Vector2i.ZERO

func _start_climb(dir: Vector2i) -> void:
	var cell: Vector2i = board.feet_cell(get_feet_position())
	_climbing = true
	_climb_dir = Vector2i.ZERO
	_set_climb_dir(dir)
	_dismount = Vector2i.ZERO
	_climb_intent = Vector2i.ZERO
	speed = NORMAL_SPEED
	var feet := get_feet_position()
	feet.x = _climb_x(cell)
	global_position = feet
	_show_pose("climb")
	_note_first_step()

func _climb_x(cell: Vector2i) -> float:
	return board.cell_x(cell) + CLIMB_X_NUDGE

func _set_climb_dir(dir: Vector2i) -> void:
	if _climb_dir == dir:
		return
	_climb_dir = dir
	if dir == Vector2i.UP:
		print("Up, up, and away.")
	else:
		print("Going down, down, down.")

func _climb(delta: float) -> void:
	if Input.is_action_just_pressed("ui_up") and board.can_climb(get_feet_position(), Vector2i.UP):
		_set_climb_dir(Vector2i.UP)
	elif Input.is_action_just_pressed("ui_down") and board.can_climb(get_feet_position(), Vector2i.DOWN):
		_set_climb_dir(Vector2i.DOWN)
	if Input.is_action_just_pressed("ui_left"):
		_dismount = Vector2i.LEFT
	elif Input.is_action_just_pressed("ui_right"):
		_dismount = Vector2i.RIGHT

	var cell: Vector2i = board.feet_cell(get_feet_position())
	var lines: Array[float] = board.shaft_lines(cell)
	if lines.is_empty():
		_finish_climb_facing_front(get_feet_position().y)
		return

	var feet := get_feet_position()
	feet.x = _climb_x(cell)
	_show_pose("climb")

	if _dismount != Vector2i.ZERO:
		var behind = _floor_behind(feet.y, lines)
		if behind != null:
			_dismount_at(feet.x, float(behind))
			return
		var ahead = _floor_ahead(feet.y, lines)
		if ahead == null:
			_dismount_at(feet.x, feet.y)
			return
		_step_toward(feet, float(ahead), delta, true)
		return

	var end_line := lines[0] if _climb_dir == Vector2i.UP else lines[lines.size() - 1]
	_step_toward(feet, end_line, delta, false)

func _step_toward(feet: Vector2, target_y: float, delta: float, get_off: bool) -> void:
	var next_y: float = feet.y + float(_climb_dir.y) * speed * delta
	if _climb_dir == Vector2i.UP:
		next_y = maxf(next_y, target_y)
	else:
		next_y = minf(next_y, target_y)
	feet.y = next_y
	global_position = feet
	if not is_equal_approx(next_y, target_y):
		return
	if get_off:
		_dismount_at(feet.x, target_y)
	else:
		_finish_climb_facing_front(target_y)

func _floor_behind(feet_y: float, lines: Array[float]) -> Variant:
	var found := false
	var best := 0.0
	var best_dist := DISMOUNT_PIXELS + 1.0
	for line in lines:
		var dist := (line - feet_y) if _climb_dir == Vector2i.UP else (feet_y - line)
		if dist < -0.01 or dist > DISMOUNT_PIXELS:
			continue
		if dist < best_dist:
			best_dist = dist
			best = line
			found = true
	if found:
		return best
	return null

func _floor_ahead(feet_y: float, lines: Array[float]) -> Variant:
	var found := false
	var best := 0.0
	for line in lines:
		if _climb_dir == Vector2i.UP and line < feet_y - 0.01:
			if not found or line > best:
				best = line
				found = true
		elif _climb_dir == Vector2i.DOWN and line > feet_y + 0.01:
			if not found or line < best:
				best = line
				found = true
	if found:
		return best
	return null

func _dismount_at(x: float, floor_y: float) -> void:
	var side := _dismount
	_climbing = false
	_climb_dir = Vector2i.ZERO
	_dismount = Vector2i.ZERO
	global_position = Vector2(x, floor_y)
	if side == Vector2i.RIGHT:
		go_right()
	else:
		go_left()
	_show_pose("carry")

func _finish_climb_facing_front(floor_y: float) -> void:
	var x := get_feet_position().x
	_climbing = false
	_climb_dir = Vector2i.ZERO
	_dismount = Vector2i.ZERO
	speed = 0
	global_position = Vector2(x, floor_y)
	face_front()

# The node origin is the center of the feet. Poses move the sprite and the
# collision shape around that point, so this stays put when the pose changes.
func get_feet_position() -> Vector2:
	return global_position

# Walk to the side of the tile that has work, then start the shovel.
# A ladder or the ground-floor is not that work, so he keeps going until
# a floor, partial-1, partial-2, or hole that still has scoops.
func _begin_lineup(opening: bool) -> bool:
	if direction.y != 0:
		return false
	var feet := get_feet_position()
	var here: Vector2i = board.feet_cell(feet)
	var width: float = _tile_width()
	var target: Vector2i = here
	var found: bool = _into_tile(feet.x, here) < width * LINEUP_FRACTION and _can_work(here, opening)
	if not found:
		target = here + direction
		var bounds: Rect2i = board.used_cells()
		while bounds.has_point(target):
			if _can_work(target, opening):
				found = true
				break
			target += direction
	if not found:
		print("No work left there.")
		return false
	_lining_up = true
	_lineup_x = _stand_x(target)
	_lineup_opening = opening
	speed = 0
	_climb_intent = Vector2i.ZERO
	$ShovelerSprite.flip_h = direction == Vector2i.RIGHT
	_show_pose("carry")
	if abs(feet.x - _lineup_x) <= 0.5:
		_finish_lineup()
	return true

func _can_work(cell: Vector2i, opening: bool) -> bool:
	if board.scoops_left(cell, opening) <= 0:
		return false
	return board.is_walkable(Vector2(_stand_x(cell), get_feet_position().y))

func _step_lineup(delta: float) -> void:
	_show_pose("carry")
	var feet := get_feet_position()
	var dx: float = _lineup_x - feet.x
	var move: Vector2i = Vector2i.RIGHT if dx > 0.0 else Vector2i.LEFT
	var ahead := feet + Vector2(move)
	var slow: bool = board.is_partial_hole(board.feet_cell(feet)) or board.is_partial_hole(board.feet_cell(ahead))
	var rate: float = DIRT_WALK_SPEED if slow else NORMAL_SPEED
	var step: float = rate * delta
	if abs(dx) <= step:
		feet.x = _lineup_x
		global_position = feet
		_finish_lineup()
		return
	feet.x += sign(dx) * step
	if board.hole_gap(feet):
		_lining_up = false
		_start_fall(board.cell_x(board.feet_cell(feet)))
		return
	global_position = feet

func _finish_lineup() -> void:
	_lining_up = false
	var cell: Vector2i = board.target_cell(get_feet_position(), direction)
	var scoops: int = board.scoops_left(cell, _lineup_opening)
	if scoops <= 0:
		print("No work left there.")
		return
	if _lineup_opening:
		print("I can dig it.")
		_start_shovel(dig, scoops)
	else:
		print("Die, rotten apple! Die!")
		_start_shovel(smash, scoops)

func _tile_width() -> float:
	return board.tile_width()

func _cell_left(cell: Vector2i) -> float:
	return board.cell_x(cell) - _tile_width() * 0.5

# How far his feet are into this cell, measured along the way he faces.
func _into_tile(feet_x: float, cell: Vector2i) -> float:
	var left: float = _cell_left(cell)
	if direction == Vector2i.RIGHT:
		return feet_x - left
	return left + _tile_width() - feet_x

# One pixel before the work tile. That spot may be the grass lip of a hole.
func _stand_x(cell: Vector2i) -> float:
	var left: float = _cell_left(cell)
	if direction == Vector2i.RIGHT:
		return left - LINEUP_INSET
	return left + _tile_width() + LINEUP_INSET

func _pace(feet: Vector2) -> float:
	var cruise: float = speed
	var ahead := feet + Vector2(direction)
	var slow: bool = board.is_partial_hole(board.feet_cell(feet)) or board.is_partial_hole(board.feet_cell(ahead))
	if cruise > 0.0 and slow:
		return DIRT_WALK_SPEED
	return cruise

func _start_shovel(shovel_signal: Signal, steps: int) -> void:
	_shovel_signal = shovel_signal
	_scoops_left = steps
	speed = 0
	_begin_swing()
	_animation.play("shovel")
	$ShovelTimer.start()

# Sound first, then the shovel picture. Each scoop gets its own swing.
func _begin_swing() -> void:
	if _lineup_opening:
		dig_began.emit()
	else:
		smash_began.emit()

func _show_pose(anim_name: String) -> void:
	if _animation.animation != anim_name:
		_animation.play(anim_name)

# The other two times are the end of a climb, if left or right was not
# pressed, and the end of the fall animation.
func face_front() -> void:
	$ShovelerSprite.flip_h = false
	_show_pose("face_front")

func _stop_shovel() -> void:
	$ShovelTimer.stop()
	_scoops_left = 0
	$ShovelerSprite.flip_h = direction == Vector2i.RIGHT
	_show_pose("carry")

func _on_shovel_timer_timeout():
	_shovel_signal.emit()
	_scoops_left -= 1
	if _scoops_left > 0:
		_begin_swing()
		return
	_stop_shovel()
	print("Rest your weary shovel, Shovel Man.")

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
	print(area.name)
	if area.is_in_group("crabby"):
		if area.is_harmless():
			_bump_harmless(area)
			return
		_apple_body_touch()
		return
	var overlap: Rect2 = board.hitbox_of(self).intersection(board.hitbox_of(area))
	position -= Vector2(direction) * (overlap.size + Vector2.ONE)
	speed = 0
	print("Who is touching me? What madness is this?")

# Only the red body kills him. A stem or a leg can touch and he lives.
func _apple_body_touch() -> bool:
	var mine: Rect2 = board.hitbox_of(self)
	for apple in get_tree().get_nodes_in_group("crabby"):
		if apple.is_harmless():
			continue
		var hit: Rect2 = apple.body_hitbox().intersection(mine)
		if hit.size.x > 0.0 and hit.size.y > 0.0:
			if _falling:
				apple.eat_shoveler()
			else:
				print("OUCH!! ", apple.name, " got me. Feeling...weakened...")
			die()
			return true
	return false

# Stuck on this floor, the apple stops him. So does one falling into the
# hole beside him: that is the moment to smash, not to walk off.
# From below, the bump just turns him around.
func _bump_harmless(apple: Area2D) -> void:
	if _falling or _landing:
		return
	if _apple_in_his_hole(apple):
		speed = 0
		_separate_from(apple)
		print("That apple is stuck. I'll smash it.")
		return
	if direction == Vector2i.RIGHT:
		go_left()
	else:
		go_right()
	_separate_from(apple)
	print("Bumped a helpless apple and turned around.")

func _separate_from(apple: Area2D) -> void:
	var mine: Rect2 = board.hitbox_of(self)
	var theirs: Rect2 = board.hitbox_of(apple)
	var overlap := mine.intersection(theirs)
	if overlap.size.x <= 0.0:
		return
	var push: float = overlap.size.x + 1.0
	if global_position.x <= apple.global_position.x:
		global_position.x -= push
	else:
		global_position.x += push

# Neutralized in the hole he is waiting beside, stuck or still falling in.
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

func _stuck_apple_in(cell: Vector2i) -> Area2D:
	for apple in get_tree().get_nodes_in_group("crabby"):
		if apple.is_stuck() and apple.hole_cell() == cell:
			return apple
	return null

# The hole he is standing beside, or the hole under his feet on a lip.
func _stuck_apple_for_dig() -> Area2D:
	if direction.y != 0:
		return null
	var here: Vector2i = board.feet_cell(get_feet_position())
	var apple := _stuck_apple_in(here)
	if apple != null:
		return apple
	return _stuck_apple_in(here + direction)
