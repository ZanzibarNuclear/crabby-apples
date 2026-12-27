class_name CrabbyGameBoardBasic2D
extends Node2D

# Tile atlas, left to right on art/2d/crabby_spritesheet.png.
# Ask these names for a location. The atlas numbers are only for painting.
#
# floor          diggable brick
# ground-floor   solid bottom row, not diggable
# ladder top     the two rail ends touch the floor, and the shaft starts here
# ladder middle  the ladder runs through the whole cell, floor included
# ladder bottom  the ladder stands on this floor and goes no farther down
#                brick floors and the ground-floor use different pictures
# partial-1      first scoop
# partial-2      second scoop
# hole           open hole
#
# A shaft reads top to bottom: ladder top, zero or more ladder middle,
# then ladder bottom. Digging changes floor -> partial-1 -> partial-2 -> hole.
# Ladder tiles and the ground-floor stay as they are.

const FLOOR := Vector2i(0, 0)
const LADDER_TOP := Vector2i(1, 0)
const LADDER_BOTTOM := Vector2i(2, 0)
const LADDER_MIDDLE := Vector2i(3, 0)
const PARTIAL_1 := Vector2i(4, 0)
const PARTIAL_2 := Vector2i(5, 0)
const HOLE := Vector2i(6, 0)
const GROUND_FLOOR := Vector2i(7, 0)
const LADDER_BOTTOM_GROUND := Vector2i(8, 0)

# Diggable brick, from intact floor through the open hole.
const FLOOR_STAGES: Array[Vector2i] = [
	FLOOR,
	PARTIAL_1,
	PARTIAL_2,
	HOLE,
]

# Same place on the shaft. The ground-floor picture is the second one.
const LADDER_BOTTOMS: Array[Vector2i] = [
	LADDER_BOTTOM,
	LADDER_BOTTOM_GROUND,
]

const LADDERS: Array[Vector2i] = [
	LADDER_TOP,
	LADDER_MIDDLE,
	LADDER_BOTTOM,
	LADDER_BOTTOM_GROUND,
]

# Grass left on each side of an open hole. The gap between those sides is 18px.
const HOLE_LIP := 7.0

# Brick floors you can stand on. A hole is not one of these.
const FLOOR_TILES: Array[Vector2i] = [
	FLOOR,
	LADDER_TOP,
	LADDER_BOTTOM,
	LADDER_MIDDLE,
	PARTIAL_1,
	PARTIAL_2,
]

# The bottom row. Walk on it like any other floor. Dig and smash leave it alone.
const GROUND_FLOOR_TILES: Array[Vector2i] = [
	GROUND_FLOOR,
	LADDER_BOTTOM_GROUND,
]

@onready var tiles: TileMapLayer = $GameBoardTiles
var _opening_tiles: PackedByteArray

func _ready() -> void:
	_opening_tiles = tiles.tile_map_data.duplicate()

# Put every brick back the way the level found it.
func restore_opening() -> void:
	tiles.tile_map_data = _opening_tiles
	PlayLog.event("board_reset", {"variant": "basic"})

# Feet rest on the bottom edge of a floor cell. A point exactly on that edge
# belongs to the cell below, so look a few pixels up.
const FEET_SLACK := 3.0

func used_cells() -> Rect2i:
	return tiles.get_used_rect()

func tile_width() -> float:
	return float(tiles.tile_set.tile_size.x)

func tile_height() -> float:
	return float(tiles.tile_set.tile_size.y)

# Outer edges of the painted cells, in world pixels.
func board_rect() -> Rect2:
	var cells := used_cells()
	var first := tiles.to_global(tiles.map_to_local(cells.position))
	var origin := first - Vector2(tile_width(), tile_height()) * 0.5
	return Rect2(origin, Vector2(cells.size) * Vector2(tile_width(), tile_height()))

# Hitbox of a body whose origin is at this point. The body does not have
# to be in the tree yet.
func hitbox_at(body: Node2D, origin: Vector2) -> Rect2:
	var shape_node := body.get_node("CollisionShape2D") as CollisionShape2D
	var rect: Rect2 = shape_node.shape.get_rect()
	rect.position += shape_node.position + origin
	return rect

func hitbox_of(body: Node2D) -> Rect2:
	return hitbox_at(body, body.global_position)

func overlap_width(a: Node2D, b: Node2D) -> float:
	var mine := hitbox_of(a)
	var theirs := hitbox_of(b)
	var left: float = maxf(mine.position.x, theirs.position.x)
	var right: float = minf(mine.end.x, theirs.end.x)
	return right - left

# Push two bodies apart on x. half_share splits the overlap evenly.
func nudge_apart_x(leader: Node2D, other: Node2D, margin: float = 1.0, half_share: bool = false) -> void:
	var overlap: float = overlap_width(leader, other)
	if overlap <= 0.0:
		return
	var push: float = overlap * 0.5 + margin if half_share else overlap + margin
	if leader.global_position.x <= other.global_position.x:
		leader.global_position.x -= push
	else:
		leader.global_position.x += push

func overlap_height(a: Node2D, b: Node2D) -> float:
	var mine := hitbox_of(a)
	var theirs := hitbox_of(b)
	var top: float = maxf(mine.position.y, theirs.position.y)
	var bottom: float = minf(mine.end.y, theirs.end.y)
	return bottom - top

func nudge_apart_y(leader: Node2D, other: Node2D, margin: float = 1.0, half_share: bool = false) -> void:
	var overlap: float = overlap_height(leader, other)
	if overlap <= 0.0:
		return
	var push: float = overlap * 0.5 + margin if half_share else overlap + margin
	if leader.global_position.y <= other.global_position.y:
		leader.global_position.y -= push
	else:
		leader.global_position.y += push

func _atlas(cell: Vector2i) -> Vector2i:
	if tiles.get_cell_source_id(cell) == -1:
		return Vector2i(-1, -1)
	return tiles.get_cell_atlas_coords(cell)

# Cell of the character's position
func world_to_cell(world_pos: Vector2) -> Vector2i:
	return tiles.local_to_map(tiles.to_local(world_pos))

# Floor tile one step ahead of them (handy for digging a hole!)
func target_cell(world_pos: Vector2, facing: Vector2i) -> Vector2i:
	var cell = world_to_cell(world_pos)
	return cell + facing

func _get_stage(cell: Vector2i) -> int:
	if tiles.get_cell_source_id(cell) == -1:
		return -1
	return FLOOR_STAGES.find(_atlas(cell))

func is_ground_floor(cell: Vector2i) -> bool:
	return GROUND_FLOOR_TILES.has(_atlas(cell))

func dig_step(cell: Vector2i) -> bool:
	var stage := _get_stage(cell)
	if is_ground_floor(cell) or stage == -1 or stage >= FLOOR_STAGES.size() - 1:
		return false
	tiles.set_cell(cell, tiles.get_cell_source_id(cell), FLOOR_STAGES[stage + 1])
	PlayLog.board_event("dig", self, cell)
	return true

func fill_step(cell: Vector2i) -> bool:
	var stage := _get_stage(cell)
	if is_ground_floor(cell) or stage <= 0:
		return false
	tiles.set_cell(cell, tiles.get_cell_source_id(cell), FLOOR_STAGES[stage - 1])
	PlayLog.board_event("fill", self, cell)
	return true

# Pack this brick all the way back to floor.
func close_hole(cell: Vector2i) -> void:
	while is_hole(cell) or is_partial_hole(cell):
		if not fill_step(cell):
			return

func is_hole(cell: Vector2i) -> bool:
	return _atlas(cell) == HOLE

func is_partial_hole(cell: Vector2i) -> bool:
	var atlas := _atlas(cell)
	return atlas == PARTIAL_1 or atlas == PARTIAL_2

# Scoops still needed to open this brick, or to fill it.
# -1 means the picture is not one of the diggable stages.
func scoops_left(cell: Vector2i, opening: bool) -> int:
	var stage := _get_stage(cell)
	if stage < 0:
		return -1
	if opening:
		return FLOOR_STAGES.size() - 1 - stage
	return stage

func feet_cell(feet_pos: Vector2) -> Vector2i:
	return world_to_cell(feet_pos + Vector2(0, -FEET_SLACK))

func is_walkable(feet_pos: Vector2) -> bool:
	var cell := feet_cell(feet_pos)
	if _is_standable(cell):
		return true
	return is_hole(cell) and not hole_gap(feet_pos)

# True when his feet are over the open middle of a hole.
func hole_gap(feet_pos: Vector2) -> bool:
	var cell := feet_cell(feet_pos)
	if not is_hole(cell):
		return false
	var into := feet_pos.x - (cell_x(cell) - tile_width() * 0.5)
	return into >= HOLE_LIP and into < tile_width() - HOLE_LIP

# Floor number 0 is the ground-floor row. Floor 1 is the row above it.
# The count uses 0. While playing, that bottom row is the ground-floor.
func floor_number(cell: Vector2i) -> int:
	return _bottom_row() - cell.y

# Feet in the middle of this column on this numbered floor.
# Vector2.INF when that floor has no standing cell in the column.
func feet_at(number: int, column: int) -> Vector2:
	for spot in spots_on_floor(number):
		if spot.x == column:
			return Vector2(cell_x(spot), floor_line(spot))
	return Vector2.INF

func spots_on_floor(number: int) -> Array[Vector2i]:
	var bottom := _bottom_row()
	var row := bottom - number
	if row < tiles.get_used_rect().position.y or row > bottom:
		var none: Array[Vector2i] = []
		return none
	return _spots_on_row(row)

func _bottom_row() -> int:
	var bounds := tiles.get_used_rect()
	return bounds.position.y + bounds.size.y - 1

func _spots_on_row(row: int) -> Array[Vector2i]:
	var spots: Array[Vector2i] = []
	var bounds := tiles.get_used_rect()
	for x in range(bounds.position.x, bounds.position.x + bounds.size.x):
		var cell := Vector2i(x, row)
		if _is_standable(cell):
			spots.append(cell)
	return spots

# Left, right, and the floor line of this numbered floor.
# An empty rect means that floor is not on the board.
# The span runs from the outer edge of the leftmost standing cell
# to the outer edge of the rightmost.
func floor_bounds(number: int) -> Rect2:
	var spots := spots_on_floor(number)
	if spots.is_empty():
		return Rect2()
	var left := spots[0].x
	var right := spots[0].x
	for cell in spots:
		left = mini(left, cell.x)
		right = maxi(right, cell.x)
	var sample := Vector2i(left, spots[0].y)
	var tile := float(tiles.tile_set.tile_size.x)
	var x0 := cell_x(sample) - tile * 0.5
	var x1 := cell_x(Vector2i(right, sample.y)) + tile * 0.5
	return Rect2(x0, floor_line(sample), x1 - x0, 0.0)

# Ladder center on this floor strictly between from_x and to_x, closest to from_x.
# Missing when that stretch has no ladder.
func ladder_between(number: int, from_x: float, to_x: float) -> MaybeFloatBasic2D:
	if from_x == to_x:
		return MaybeFloatBasic2D.missing()
	var found := false
	var best := 0.0
	for spot in spots_on_floor(number):
		if shaft_lines(spot).is_empty():
			continue
		var center := cell_x(spot)
		if from_x < to_x:
			if center <= from_x or center > to_x:
				continue
			if not found or center < best:
				best = center
				found = true
		else:
			if center >= from_x or center < to_x:
				continue
			if not found or center > best:
				best = center
				found = true
	if found:
		return MaybeFloatBasic2D.of(best)
	return MaybeFloatBasic2D.missing()

# The next floor line in that direction. Missing at the end of the shaft.
# -1 is up, 1 is down. The line he is already on does not count.
func next_floor_line(feet_y: float, dir: int, lines: Array[float]) -> MaybeFloatBasic2D:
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
		return MaybeFloatBasic2D.of(best)
	return MaybeFloatBasic2D.missing()

# Next floor line ahead of a climb, ignoring a line he is already on.
func floor_line_ahead(feet_y: float, climb_dir: Vector2i, lines: Array[float], slack: float = 0.01) -> MaybeFloatBasic2D:
	var found := false
	var best := 0.0
	for line in lines:
		if climb_dir == Vector2i.UP and line < feet_y - slack:
			if not found or line > best:
				best = line
				found = true
		elif climb_dir == Vector2i.DOWN and line > feet_y + slack:
			if not found or line < best:
				best = line
				found = true
	if found:
		return MaybeFloatBasic2D.of(best)
	return MaybeFloatBasic2D.missing()

# Closest floor line behind a climb, within slack pixels.
func floor_line_behind(feet_y: float, climb_dir: Vector2i, lines: Array[float], slack: float) -> MaybeFloatBasic2D:
	var found := false
	var best := 0.0
	var best_dist := slack + 1.0
	for line in lines:
		var dist := (line - feet_y) if climb_dir == Vector2i.UP else (feet_y - line)
		if dist < -0.01 or dist > slack:
			continue
		if dist < best_dist:
			best_dist = dist
			best = line
			found = true
	if found:
		return MaybeFloatBasic2D.of(best)
	return MaybeFloatBasic2D.missing()

func _is_standable(cell: Vector2i) -> bool:
	var atlas := _atlas(cell)
	return FLOOR_TILES.has(atlas) or GROUND_FLOOR_TILES.has(atlas)

func is_ladder_top(cell: Vector2i) -> bool:
	return _atlas(cell) == LADDER_TOP

func is_ladder_bottom(cell: Vector2i) -> bool:
	return LADDER_BOTTOMS.has(_atlas(cell))

func is_ladder_cell(cell: Vector2i) -> bool:
	return LADDERS.has(_atlas(cell))

func cell_x(cell: Vector2i) -> float:
	return tiles.to_global(tiles.map_to_local(cell)).x

# The floor he hits falling from here. A hole lets him through.
# partial-1 and partial-2 still catch him.
func landing_line(feet_pos: Vector2) -> float:
	var cell := feet_cell(feet_pos)
	var bounds := tiles.get_used_rect()
	var last_row := bounds.position.y + bounds.size.y
	for row in range(cell.y, last_row):
		var below := Vector2i(cell.x, row)
		if catches_fall(below, feet_pos.y):
			return floor_line(below)
	return feet_pos.y

# True when this brick stops a fall that has not passed its floor line yet.
# A hole lets him through. partial-1 and partial-2 still catch him.
func catches_fall(cell: Vector2i, feet_y: float) -> bool:
	if is_hole(cell) or not _is_standable(cell):
		return false
	# Not past this brick yet. Rejecting a floor that is only a hair
	# below his feet makes that frame aim at the floor under it instead.
	return feet_y <= floor_line(cell) + 0.001

# Where his feet rest on this cell: one pixel above the cell's bottom edge.
func floor_line(cell: Vector2i) -> float:
	var center := tiles.to_global(tiles.map_to_local(cell))
	return center.y + float(tiles.tile_set.tile_size.y) * 0.5 - 1.0

# Floor lines along this shaft, from the ladder top down to the ladder bottom.
# A plain floor or the ground-floor is not a shaft, unless a ladder stands there.
func shaft_lines(cell: Vector2i) -> Array[float]:
	var lines: Array[float] = []
	if not is_ladder_cell(cell):
		return lines
	var bounds := tiles.get_used_rect()
	var top := cell.y
	while not is_ladder_top(Vector2i(cell.x, top)):
		top -= 1
		if top < bounds.position.y:
			return lines
	var bottom := cell.y
	while not is_ladder_bottom(Vector2i(cell.x, bottom)):
		bottom += 1
		if bottom >= bounds.position.y + bounds.size.y:
			return lines
	for y in range(top, bottom + 1):
		lines.append(floor_line(Vector2i(cell.x, y)))
	return lines

func can_climb(feet_pos: Vector2, dir: Vector2i) -> bool:
	var lines := shaft_lines(feet_cell(feet_pos))
	for line in lines:
		if dir == Vector2i.UP and line < feet_pos.y - 0.5:
			return true
		if dir == Vector2i.DOWN and line > feet_pos.y + 0.5:
			return true
	return false
