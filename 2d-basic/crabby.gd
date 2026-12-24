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
# Same drop the Shoveler uses. Steady, not a fall that speeds up.
const FALL_SPEED := SPEED * 2.0
# The node origin is the center of the feet, the same rule the Shoveler
# uses. The sprite and the hitbox hang above that point.
# Sprite rows 11-14 are the wide 18px band on both wriggle frames.
# The dirt left on either side of a hole is tile rows 28-31,
# and the gap between those sides is the same 18px. The bands line up
# when the feet sit 17px below that hole's floor line.
const STUCK_BELOW := 17.0
# Same beat as the Shoveler's shovel. One dig changes the brick when that beat ends.
const FILL_BEAT := 0.6
# A short knock-through leaves golden or green helpless for about this long.
const STUN_TIME := 1.0
# The picture sticks out this far past the node on each side.
const BODY_HALF := 9.0
# The red body only. Sprite rows 7-18, not the stem above or the legs below.
const BODY_TOP := -24.0
const BODY_HEIGHT := 12.0

enum Pick { STRAIGHT, REVERSE, UP, DOWN, LEFT, RIGHT }

# The splat has started. Points are awarded at this moment.
signal splatted
# This falling apple knocked the stuck apple below it through.
signal chained

@export var board: Node2D
# How long a stuck apple wriggles before it climbs out and fills the hole.
@export var wriggle_time := 10.0
# The strategy that chooses at a ladder, a floor, or a wall.
# Kind scripts can adopt a different strategy. Rotten keeps this random one.
var move: AppleMoveBasic2D = RandomMoveBasic2D.new()

# The way he is going. Left and right stay on the floor.
# Up and down stay on a ladder. A coin flip picks left or right.
var direction := Vector2i.LEFT
var _floor := 0
var _marching := false

# The shaft he is climbing, top to bottom. Empty while he is walking.
var _shaft: Array[float] = []
var _column := -1
var _seen_x := 0.0
var _seen_ready := false

# The hole he is entering. He drops into this cell and no farther.
var _hole := Vector2i.ZERO
var _falling := false
var _stuck := false
# Feet y where the wide band meets the dirt. Captured when the drop starts,
# because his feet leave this row on the way down.
var _stuck_y := 0.0
var _fall_x := 0.0
# Standing on partial-1 or partial-2, waiting out the next scoop.
var _filling := false
var _fill_wait := 0.0
# Smashed through the floor. The fall ends in a splat, or a short-fall stun.
var _dying := false
# Floor he was smashed from. The drop from here decides splat or survival.
var _smash_floor := 0
# Survived a short knock-through. Harmless until the stun ends.
var _stunned := false
var _stun_left := 0.0
# Time left before a stuck apple starts climbing out.
var _wriggle_left := 0.0
# Climbing out of the hole. Harmless until he is back on the floor.
var _escaping := false
var _escape_fills := 0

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
	_set_stuck_hitbox(false)
	$AnimatedSprite2D.rotation = 0.0
	global_position = floor_line
	_seen_x = floor_line.x
	_seen_ready = true
	_shaft = []
	_column = -1
	if board == null:
		return
	_floor = board.floor_number(board.feet_cell(floor_line))

# The round starts when the Shoveler takes his first move.
func begin() -> void:
	_marching = true

# Stop traveling. The wriggle keeps playing.
func halt() -> void:
	_marching = false

func _process(delta: float) -> void:
	if not _marching or board == null:
		return
	if _stuck:
		_tick_stuck(delta)
		return
	if _escaping:
		_climb_out(delta)
		return
	if _falling:
		if _dying:
			_death_drop(delta)
		else:
			_drop(delta)
		return
	if _dying:
		return
	if _stunned:
		_tick_stun(delta)
		return
	if _filling:
		_fill(delta)
		return
	move.tick(self)
	# A hole is not a choice point. A hole drops him. partial-1 or partial-2
	# stops him long enough to fill it, then he keeps this direction.
	if direction.y == 0 and _find_hole():
		if board.is_hole(_hole) and _hole_taken(_hole):
			direction = -direction
			print("Crabby on ", _floor_name(), " turns around.")
			_seen_x = global_position.x
			return
		_approach_hole(SPEED * delta)
		_seen_x = global_position.x
		return
	# A choice point stops him. Otherwise he keeps the direction he has.
	var point := _trigger(SPEED * delta)
	if point.kind == "":
		_glide(SPEED * delta)
	else:
		_stop(point)
		_choose(point)
	_seen_x = global_position.x

# The hole, partial-1, or partial-2 under his feet, or the next cell when
# that cell is one. A ladder still ahead of him is left for the choice point.
func _find_hole() -> bool:
	var here := _cell_here()
	if board.is_hole(here) or board.is_partial_hole(here):
		_hole = here
		return true
	var ahead := Vector2i(here.x + direction.x, here.y)
	if not board.is_hole(ahead) and not board.is_partial_hole(ahead):
		return false
	if _ladder_between(here, ahead):
		return false
	_hole = ahead
	return true

# True when the ladder middle on this cell is still between him and the hole.
func _ladder_between(cell: Vector2i, hole: Vector2i) -> bool:
	if board.shaft_lines(cell).is_empty():
		return false
	var hole_x: float = board.cell_x(hole)
	return board.ladder_between(_floor, global_position.x, hole_x) != null

func _approach_hole(distance: float) -> void:
	var hole_x: float = board.cell_x(_hole)
	var x: float = global_position.x
	var remaining: float = hole_x - x
	if absf(remaining) <= distance:
		global_position.x = hole_x
		if board.is_hole(_hole):
			if _hole_taken(_hole):
				direction = -direction
				print("Crabby on ", _floor_name(), " turns around.")
				return
			_begin_fall()
		else:
			_begin_fill()
		return
	global_position.x = x + signf(remaining) * distance

# One beat per scoop already taken. The brick changes at the end of the
# beat, the way one dig does. Direction stays whatever he was walking.
func _begin_fill() -> void:
	_filling = true
	_fill_wait = FILL_BEAT
	global_position.x = float(board.cell_x(_hole))
	_floor = board.floor_number(_hole)
	print("Crabby on ", _floor_name(), " stops to fill.")

func _fill(delta: float) -> void:
	global_position.x = float(board.cell_x(_hole))
	# It opened up under him while he was packing dirt.
	if board.is_hole(_hole):
		_filling = false
		_begin_fall()
		return
	if not board.is_partial_hole(_hole):
		_filling = false
		return
	_fill_wait -= delta
	if _fill_wait > 0.0:
		return
	board.fill_step(_hole)
	if board.is_partial_hole(_hole):
		_fill_wait = FILL_BEAT
		return
	_filling = false
	print("Crabby on ", _floor_name(), " fills it in and keeps going.")

func _begin_fall() -> void:
	_falling = true
	_shaft = []
	_column = -1
	_fall_x = float(board.cell_x(_hole))
	global_position.x = _fall_x
	_stuck_y = board.floor_line(_hole) + STUCK_BELOW
	_floor = board.floor_number(_hole)
	print("Crabby on ", _floor_name(), " falls in.")
	if global_position.y >= _stuck_y:
		_stick()

func _drop(delta: float) -> void:
	global_position.x = _fall_x
	var dest: float = global_position.y + FALL_SPEED * delta
	if dest >= _stuck_y:
		_stick()
		return
	global_position.y = dest

func _stick() -> void:
	global_position.x = _fall_x
	global_position.y = _stuck_y
	_falling = false
	_stuck = true
	_wriggle_left = wriggle_time
	_set_stuck_hitbox(true)
	print("Crabby on ", _floor_name(), " is stuck.")

func _tick_stuck(delta: float) -> void:
	_wriggle_left -= delta
	if _wriggle_left > 0.0:
		return
	_begin_escape()

func _begin_escape() -> void:
	_stuck = false
	_escaping = true
	_escape_fills = 0
	print("Crabby on ", _floor_name(), " wriggles free.")

# A dig beside a stuck apple lets him climb out at once. Smash cannot stop that.
func hurry_escape() -> void:
	if not _stuck:
		return
	print("Crabby on ", _floor_name(), " is helped out of the hole.")
	_begin_escape()

func _climb_out(delta: float) -> void:
	var floor_y: float = board.floor_line(_hole)
	global_position.x = float(board.cell_x(_hole))
	global_position.y = maxf(floor_y, global_position.y - SPEED * delta)
	var risen: float = _stuck_y - global_position.y
	var span: float = maxf(_stuck_y - floor_y, 1.0)
	var fills_due := 3
	if risen < span:
		fills_due = int(floor(risen / span * 3.0))
	while _escape_fills < fills_due:
		board.fill_step(_hole)
		_escape_fills += 1
	if global_position.y > floor_y:
		return
	board.close_hole(_hole)
	_escaping = false
	_set_stuck_hitbox(false)
	_floor = board.floor_number(_hole)
	direction = Vector2i.LEFT if randi() % 2 == 0 else Vector2i.RIGHT
	print("Crabby on ", _floor_name(), " is out and dangerous again.")

func is_stuck() -> bool:
	return _stuck

func is_escaping() -> bool:
	return _escaping

func is_falling() -> bool:
	return _falling

func is_stunned() -> bool:
	return _stunned

func is_harmless() -> bool:
	return _stuck or _escaping or _falling or _dying or _stunned

# Lethal contact uses the red body. The stem and legs can brush past.
func body_hitbox() -> Rect2:
	return Rect2(global_position + Vector2(-BODY_HALF, BODY_TOP), Vector2(BODY_HALF * 2.0, BODY_HEIGHT))

func hole_cell() -> Vector2i:
	return _hole

func hole_floor_y() -> float:
	return board.floor_line(_hole)

# Knocked through. He falls to the next stuck apple or solid floor.
# A falling Shoveler can still do this while the apple is climbing out.
func smash_through() -> void:
	if not _stuck and not _escaping:
		return
	_stuck = false
	_escaping = false
	_dying = true
	_falling = true
	_fall_x = global_position.x
	_smash_floor = board.floor_number(_hole)
	_set_stuck_hitbox(true)
	print("Crabby on ", _floor_name(), " is smashed through.")

# The apple looks up and eats a Shoveler who fell on him.
func eat_shoveler() -> void:
	_marching = false
	$AnimatedSprite2D.rotation = -PI / 2.0
	print("Crabby on ", _floor_name(), " turns his mouth up and eats the Shoveler.")

func _death_drop(delta: float) -> void:
	global_position.x = _fall_x
	var caught := _stuck_apple_below()
	var land_y: float = board.landing_line(get_feet_position())
	if caught != null and caught.hole_floor_y() < land_y:
		land_y = caught.hole_floor_y()
	var dest: float = global_position.y + FALL_SPEED * delta
	if dest < land_y:
		global_position.y = dest
		_fill_passed_holes()
		return
	global_position.y = land_y
	_fill_passed_holes()
	if caught != null and is_equal_approx(land_y, caught.hole_floor_y()):
		caught.smash_through()
		board.close_hole(caught.hole_cell())
		chained.emit()
		print("Crabby lands on the apple below and knocks it through.")
	_land_knock_through()

# Floors covered since the smash. Hitting a stuck apple or a solid floor
# ends this apple's drop, and that distance decides splat or survival.
func _knock_floors() -> int:
	var land_floor: int = board.floor_number(board.feet_cell(get_feet_position()))
	return _smash_floor - land_floor

func _land_knock_through() -> void:
	var fallen := _knock_floors()
	if fallen >= floors_to_splat():
		_splat()
		return
	# A survivor never stays in a hole. An open hole lets him keep falling.
	var here: Vector2i = board.feet_cell(get_feet_position())
	if board.is_hole(here):
		print("Crabby on ", _floor_name(), " survives and falls through the hole.")
		return
	_begin_stun(fallen)

func _begin_stun(fallen: int) -> void:
	_falling = false
	_dying = false
	_stunned = true
	_stun_left = STUN_TIME
	_set_stuck_hitbox(false)
	_shaft = []
	_column = -1
	_floor = board.floor_number(board.feet_cell(get_feet_position()))
	if direction.y != 0:
		direction = Vector2i.LEFT if randi() % 2 == 0 else Vector2i.RIGHT
	print("Crabby on ", _floor_name(), " falls ", fallen, " and is stunned.")

func _tick_stun(delta: float) -> void:
	_stun_left -= delta
	if _stun_left > 0.0:
		return
	_stunned = false
	print("Crabby on ", _floor_name(), " wakes and is dangerous again.")
	var here := _cell_here()
	if board.is_hole(here):
		_hole = here
		_begin_fall()
		return
	if board.is_partial_hole(here):
		_hole = here
		_begin_fill()

# A hole he has already dropped through closes behind him.
func _fill_passed_holes() -> void:
	var bounds: Rect2i = board.used_cells()
	for y in range(_hole.y, bounds.position.y + bounds.size.y):
		var hole := Vector2i(_hole.x, y)
		if board.is_hole(hole) and global_position.y >= board.floor_line(hole) + STUCK_BELOW:
			board.close_hole(hole)
			print("Crabby falls through and the hole closes.")

func _hole_taken(cell: Vector2i) -> bool:
	for other in get_tree().get_nodes_in_group("crabby"):
		if other == self:
			continue
		if other.hole_cell() != cell:
			continue
		if other.is_stuck() or other.is_escaping() or (other.is_falling() and not other.is_dying()):
			return true
	return false

func is_dying() -> bool:
	return _dying

# The next stuck apple below him in this hole's column.
func _stuck_apple_below() -> Area2D:
	var bounds: Rect2i = board.used_cells()
	for y in range(_hole.y + 1, bounds.position.y + bounds.size.y):
		for other in get_tree().get_nodes_in_group("crabby"):
			if other != self and other.is_stuck() and other.hole_cell() == Vector2i(_hole.x, y):
				return other
	return null

func _splat() -> void:
	_falling = false
	_dying = true
	_set_stuck_hitbox(false)
	$AnimatedSprite2D.play("splat")
	splatted.emit()
	print("Crabby on ", _floor_name(), " falls to his death.")

func _on_animation_finished() -> void:
	if $AnimatedSprite2D.animation == "splat":
		queue_free()

# Stuck, the body still blocks the floor above and the legs reach the floor below.
func _set_stuck_hitbox(stuck: bool) -> void:
	var shape_node := $CollisionShape2D as CollisionShape2D
	var rect := shape_node.shape as RectangleShape2D
	if stuck:
		rect.size = Vector2(18, 34)
		shape_node.position = Vector2(0, -24)
	else:
		rect.size = Vector2(18, 12)
		shape_node.position = Vector2(0, -18)

# The node origin is the center of the feet. The sprite and the collision
# shape hang above that point, so this stays put when the pose changes.
func get_feet_position() -> Vector2:
	return global_position

func _cell_here() -> Vector2i:
	return board.feet_cell(get_feet_position())

# The choice point this step would land on, or an empty one.
# A point he is already standing on does not count. He has to reach it.
func _trigger(distance: float) -> Choice:
	if direction.y != 0:
		return _floor_ahead(distance)
	return _walk_ahead(distance)

func _walk_ahead(distance: float) -> Choice:
	var bounds: Rect2 = board.floor_bounds(_floor)
	if bounds.size.x <= 0.0:
		return Choice.new()
	var left: float = bounds.position.x + BODY_HALF
	var right: float = bounds.end.x - BODY_HALF
	var x: float = global_position.x
	# A bump can throw him across a ladder between frames.
	if _seen_ready and x != _seen_x:
		var jumped = board.ladder_between(_floor, _seen_x, x)
		if jumped != null:
			return _ladder_choice(float(jumped))
	var dest: float = x + float(direction.x) * distance
	var center = board.ladder_between(_floor, x, dest)
	var wall_x := x
	var hit_wall := false
	if direction.x < 0 and dest <= left:
		wall_x = left
		hit_wall = true
	elif direction.x > 0 and dest >= right:
		wall_x = right
		hit_wall = true
	if center != null and (not hit_wall or _sooner(x, float(center), wall_x)):
		return _ladder_choice(float(center))
	if hit_wall:
		return _wall_choice(wall_x)
	return Choice.new()

# True when `a` is reached before `b` while traveling from x.
func _sooner(x: float, a: float, b: float) -> bool:
	return absf(a - x) <= absf(b - x)

func _floor_ahead(distance: float) -> Choice:
	var y: float = get_feet_position().y
	var line = _further(y, direction.y, _shaft)
	# The top or the bottom. He is here, and he cannot keep going.
	if line == null:
		var here := Choice.new()
		here.kind = "floor"
		here.at = get_feet_position()
		here.cell = _cell_here()
		return here
	var dest: float = y + float(direction.y) * distance
	var line_y := float(line)
	# The next floor line is the stop. Snap to it when this step reaches it.
	var reached := false
	if direction.y < 0 and dest <= line_y:
		reached = true
	elif direction.y > 0 and dest >= line_y:
		reached = true
	if not reached:
		return Choice.new()
	var point := Choice.new()
	point.kind = "floor"
	point.at = Vector2(_ladder_x(), line_y)
	point.cell = board.feet_cell(point.at)
	return point

func _ladder_choice(center: float) -> Choice:
	var point := Choice.new()
	point.kind = "ladder"
	point.at = Vector2(center, get_feet_position().y)
	point.cell = board.feet_cell(point.at)
	return point

func _wall_choice(x: float) -> Choice:
	var point := Choice.new()
	point.kind = "wall"
	point.at = Vector2(x, get_feet_position().y)
	point.cell = board.feet_cell(point.at)
	return point

func _glide(distance: float) -> void:
	if direction.y != 0:
		var feet := get_feet_position()
		feet.x = _ladder_x()
		feet.y += float(direction.y) * distance
		global_position = feet
		return
	var bounds: Rect2 = board.floor_bounds(_floor)
	var left: float = bounds.position.x + BODY_HALF
	var right: float = bounds.end.x - BODY_HALF
	var x: float = global_position.x + float(direction.x) * distance
	global_position.x = clampf(x, left, right)

func _stop(point: Choice) -> void:
	if point.kind == "floor":
		global_position = Vector2(_ladder_x(), point.at.y)
	else:
		global_position.x = point.at.x

func _choose(point: Choice) -> void:
	if point.kind == "floor":
		_floor = board.floor_number(point.cell)
	var pick := _pick(point, _options(point))
	if pick < 0:
		return
	_announce(pick)
	_apply(point, pick)

# Straight means keep this direction. The point is now behind him,
# so it will not fire again until he comes back to it.
func _apply(point: Choice, pick: int) -> void:
	if pick == Pick.STRAIGHT:
		return
	if pick == Pick.REVERSE:
		direction = -direction
		return
	if pick == Pick.UP or pick == Pick.DOWN:
		direction = Vector2i.UP if pick == Pick.UP else Vector2i.DOWN
		_column = point.cell.x
		_shaft = board.shaft_lines(point.cell)
		global_position = Vector2(_ladder_x(), get_feet_position().y)
		return
	direction = Vector2i.LEFT if pick == Pick.LEFT else Vector2i.RIGHT
	_shaft = []
	_column = -1
	_floor = board.floor_number(point.cell)

func _options(point: Choice) -> Array[int]:
	if point.kind == "wall":
		var only: Array[int] = [Pick.REVERSE]
		return only
	if point.kind == "floor":
		return _floor_options(point.cell)
	return _ladder_options(point.cell)

# Keep going, or turn around when that way leaves the board.
# Up and down join the list when the shaft has a floor that way.
func _ladder_options(cell: Vector2i) -> Array[int]:
	var options: Array[int] = []
	var bounds: Rect2 = board.floor_bounds(_floor)
	var left: float = bounds.position.x + BODY_HALF
	var right: float = bounds.end.x - BODY_HALF
	var x: float = global_position.x
	var at_wall := false
	if direction.x < 0 and x <= left:
		at_wall = true
	elif direction.x > 0 and x >= right:
		at_wall = true
	if at_wall:
		options.append(Pick.REVERSE)
	else:
		options.append(Pick.STRAIGHT)
	var lines: Array[float] = board.shaft_lines(cell)
	var y: float = get_feet_position().y
	if _further(y, -1, lines) != null:
		options.append(Pick.UP)
	if _further(y, 1, lines) != null:
		options.append(Pick.DOWN)
	return options

# Keep climbing, or turn around at the top or the bottom.
# Left and right step off when that side is still on the board.
func _floor_options(cell: Vector2i) -> Array[int]:
	var options: Array[int] = []
	if _further(get_feet_position().y, direction.y, _shaft) != null:
		options.append(Pick.STRAIGHT)
	else:
		options.append(Pick.REVERSE)
	if _side_open(cell, -1):
		options.append(Pick.LEFT)
	if _side_open(cell, 1):
		options.append(Pick.RIGHT)
	return options

# The next floor line in that direction. Null at the end of the shaft.
# -1 is up, 1 is down. The line he is already on does not count.
func _further(feet_y: float, dir: int, lines: Array[float]) -> Variant:
	var found := false
	var best := 0.0
	for line in lines:
		if dir < 0 and line < feet_y:
			if not found or line > best:
				best = line
				found = true
		elif dir > 0 and line > feet_y:
			if not found or line < best:
				best = line
				found = true
	if found:
		return best
	return null

func _side_open(cell: Vector2i, side: int) -> bool:
	var neighbor := Vector2i(cell.x + side, cell.y)
	for spot in board.spots_on_floor(board.floor_number(cell)):
		if spot == neighbor:
			return true
	return false

func _ladder_x() -> float:
	var cell := _cell_here()
	if _column != -1:
		cell.x = _column
	return float(board.cell_x(cell))

func splat_points() -> int:
	return 10

# Floors a knock-through fall must cover before this kind splats.
# Rotten dies on any such fall. Golden and green override this.
func floors_to_splat() -> int:
	return 1

func _pick(point: Choice, options: Array[int]) -> int:
	if options.is_empty():
		print("Crabby on ", _floor_name(), " has nowhere to go.")
		return -1
	return move.pick(self, point.kind, options)

func _announce(pick: int) -> void:
	var where := _floor_name()
	if pick == Pick.UP:
		print("Crabby on ", where, " goes up.")
	elif pick == Pick.DOWN:
		print("Crabby on ", where, " goes down.")
	elif pick == Pick.LEFT:
		print("Crabby on ", where, " steps off to the left.")
	elif pick == Pick.RIGHT:
		print("Crabby on ", where, " steps off to the right.")
	elif pick == Pick.STRAIGHT:
		if direction.y != 0:
			print("Crabby on ", where, " keeps climbing.")
		else:
			print("Crabby on ", where, " keeps going.")
	elif pick == Pick.REVERSE:
		if direction.y != 0:
			print("Crabby on ", where, " climbs back the other way.")
		else:
			print("Crabby on ", where, " turns around.")

func _floor_name() -> String:
	if _floor <= 0:
		return "the ground"
	return "floor %d" % _floor

func _on_area_entered(area: Area2D) -> void:
	# Wedged, filling, or on the way down. The other apple still turns from his own bump.
	if not _marching or _falling or _stuck or _filling or _stunned or not area.is_in_group("crabby"):
		return
	# Forced. He does not roll. Negating the direction flips whichever
	# axis he is on: left/right on a floor, up/down on a ladder.
	var vertical := direction.y != 0
	direction = -direction
	if vertical:
		_separate_y(area)
		global_position.x = _ladder_x()
		print("Crabby on ", _floor_name(), " bumps someone and climbs the other way.")
	else:
		_separate_from(area)
		print("Crabby on ", _floor_name(), " bumps someone and turns around.")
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
	var mine := _hitbox_of(self)
	var theirs := _hitbox_of(other)
	var left: float = maxf(mine.position.x, theirs.position.x)
	var right: float = minf(mine.end.x, theirs.end.x)
	return right - left

func _overlap_y(other: Node2D) -> float:
	var mine := _hitbox_of(self)
	var theirs := _hitbox_of(other)
	var top: float = maxf(mine.position.y, theirs.position.y)
	var bottom: float = minf(mine.end.y, theirs.end.y)
	return bottom - top

func _hitbox_of(body: Node2D) -> Rect2:
	return board.hitbox_of(body)

# A place where movement stops and he picks a direction.
# kind is "ladder", "floor", "wall", or "" when the step is clear.
class Choice:
	var kind := ""
	var at := Vector2.ZERO
	var cell := Vector2i.ZERO
