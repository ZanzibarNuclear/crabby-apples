extends Node2D

const FLOOR_SPAN := preload("res://fun-with-physics/floor_span.tscn")

# Atlas cells on art/2d/crabby_spritesheet.png, left to right.
const ATLAS_FLOOR := Vector2i(0, 0)
const ATLAS_LADDER_TOP := Vector2i(1, 0)
const ATLAS_LADDER_BOTTOM := Vector2i(2, 0)
const ATLAS_LADDER_MIDDLE := Vector2i(3, 0)
const ATLAS_PARTIAL_1 := Vector2i(4, 0)
const ATLAS_PARTIAL_2 := Vector2i(5, 0)
const ATLAS_HOLE := Vector2i(6, 0)
const ATLAS_GROUND := Vector2i(7, 0)
const ATLAS_LADDER_BOTTOM_GROUND := Vector2i(8, 0)

const DIG_STAGES: Array[Vector2i] = [
	ATLAS_FLOOR,
	ATLAS_PARTIAL_1,
	ATLAS_PARTIAL_2,
	ATLAS_HOLE,
]

const TILE_SIZE := 32.0
const LIP := 7.0
# Walking feet rest on the FloorSpanFunPhysics2D top, 1.3 px below stand_position().
const STAND_FEET_SLACK := 1.3

@onready var tiles: TileMapLayer = $GameBoardTiles
var _spans: Dictionary = {}
var _held_holes: Dictionary = {}
var _opening_tiles: PackedByteArray

func _ready() -> void:
	_opening_tiles = tiles.tile_map_data.duplicate()
	_set_up_board_constraints()

# Put every brick back the way the level found it.
func restore_opening() -> void:
	tiles.tile_map_data = _opening_tiles
	_held_holes.clear()
	for row in _spans.keys():
		_rebuild_row(row)
	PlayLog.event("board_reset", {"variant": "physics"})

# Outer edges of the painted cells, in world pixels.
func board_rect() -> Rect2:
	var cells := used_cells()
	var first := tiles.to_global(tiles.map_to_local(cells.position))
	var origin := first - Vector2(TILE_SIZE, TILE_SIZE) * 0.5
	return Rect2(origin, Vector2(cells.size) * Vector2(TILE_SIZE, TILE_SIZE))

func spots_on_floor(number: int) -> Array[Vector2i]:
	var bottom := _bottom_row()
	var row := bottom - number
	if row < tiles.get_used_rect().position.y or row > bottom:
		var none: Array[Vector2i] = []
		return none
	var spots: Array[Vector2i] = []
	var bounds := tiles.get_used_rect()
	for x in range(bounds.position.x, bounds.position.x + bounds.size.x):
		var cell := Vector2i(x, row)
		if _is_walkable(_atlas(cell)):
			spots.append(cell)
	return spots

func _set_up_board_constraints() -> void:
	var rows: Dictionary = {}
	for cell in tiles.get_used_cells():
		rows[cell.y] = true
	var row_numbers: Array = rows.keys()
	row_numbers.sort()
	for row in row_numbers:
		_add_span(row)

func _add_span(row: int) -> void:
	var span := FLOOR_SPAN.instantiate()
	span.name = "FloorSpanFunPhysics2D%d" % row
	span.position = Vector2(0, tiles.map_to_local(Vector2i(0, row)).y)
	span.ground = _row_is_ground(row)
	add_child(span)
	_spans[row] = span
	_rebuild_row(row)

func stand_position(cell: Vector2i) -> Vector2:
	# Feet rest 5 px above the bottom of the tile.
	return tiles.to_global(tiles.map_to_local(cell) + Vector2(0, 11))

func climb_feet_y(cell: Vector2i) -> float:
	return stand_position(cell).y + STAND_FEET_SLACK

func floor_bodies() -> Array[StaticBody2D]:
	var bodies: Array[StaticBody2D] = []
	for span in _spans.values():
		bodies.append(span)
	return bodies

func floor_body(row: int) -> StaticBody2D:
	return _spans.get(row) as StaticBody2D

func is_ladder_top(cell: Vector2i) -> bool:
	return _atlas(cell) == ATLAS_LADDER_TOP

func is_ladder_bottom(cell: Vector2i) -> bool:
	var atlas := _atlas(cell)
	return atlas == ATLAS_LADDER_BOTTOM or atlas == ATLAS_LADDER_BOTTOM_GROUND

func is_ladder_cell(cell: Vector2i) -> bool:
	return _atlas(cell) in [
		ATLAS_LADDER_TOP,
		ATLAS_LADDER_MIDDLE,
		ATLAS_LADDER_BOTTOM,
		ATLAS_LADDER_BOTTOM_GROUND,
	]

func shaft_cells(cell: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if not is_ladder_cell(cell):
		return cells
	var bounds := tiles.get_used_rect()
	var top := cell.y
	while not is_ladder_top(Vector2i(cell.x, top)):
		top -= 1
		if top < bounds.position.y:
			return cells
	var bottom := cell.y
	while not is_ladder_bottom(Vector2i(cell.x, bottom)):
		bottom += 1
		if bottom >= bounds.position.y + bounds.size.y:
			return cells
	for y in range(top, bottom + 1):
		cells.append(Vector2i(cell.x, y))
	return cells

func ladder_cell_near(feet: Vector2, column: int) -> Vector2i:
	var cell := cell_at(feet)
	cell.x = column
	if is_ladder_cell(cell):
		return cell
	var best := Vector2i(-1, -1)
	var best_dist := INF
	for row in range(0, 6):
		var shaft_cell := Vector2i(column, row)
		if not is_ladder_cell(shaft_cell):
			continue
		var dist := absf(climb_feet_y(shaft_cell) - feet.y)
		if dist < best_dist:
			best_dist = dist
			best = shaft_cell
	return best

func next_shaft_cell(feet: Vector2, dir: int, column: int) -> Vector2i:
	var probe := ladder_cell_near(feet, column)
	var best := Vector2i(-1, -1)
	var best_y := 0.0
	for shaft_cell in shaft_cells(probe):
		var line := climb_feet_y(shaft_cell)
		if dir < 0 and line < feet.y - 0.5:
			if best.x < 0 or line > best_y:
				best = shaft_cell
				best_y = line
		elif dir > 0 and line > feet.y + 0.5:
			if best.x < 0 or line < best_y:
				best = shaft_cell
				best_y = line
	return best

func ladder_center_between(row: int, from_x: float, to_x: float) -> float:
	if from_x == to_x:
		return INF
	var found := false
	var best := 0.0
	for column in _columns_on(row):
		var cell := Vector2i(column, row)
		if not is_ladder_cell(cell):
			continue
		var center := cell_center(cell).x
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
		return best
	return INF

# Measured from the cup holding an apple in the hole at cell (1, 0).
const CUP_OFFSET := Vector2(0, 30)

func cup_position(cell: Vector2i) -> Vector2:
	return tiles.to_global(tiles.map_to_local(cell) + CUP_OFFSET)

func used_cells() -> Rect2i:
	return tiles.get_used_rect()

func tile_width() -> float:
	return TILE_SIZE

func cell_at(world: Vector2) -> Vector2i:
	return tiles.local_to_map(tiles.to_local(world))

func target_cell(world_pos: Vector2, facing: Vector2i) -> Vector2i:
	return cell_at(world_pos) + facing

func is_partial_hole(cell: Vector2i) -> bool:
	var atlas := _atlas(cell)
	return atlas == ATLAS_PARTIAL_1 or atlas == ATLAS_PARTIAL_2

# Scoops still needed to open this brick, or to fill it.
# -1 means the picture is not one of the diggable stages.
func scoops_left(cell: Vector2i, opening: bool) -> int:
	var stage := _dig_stage(cell)
	if stage < 0:
		return -1
	if opening:
		return DIG_STAGES.size() - 1 - stage
	return stage

func is_walkable(feet_pos: Vector2) -> bool:
	var cell := feet_cell(feet_pos)
	if _is_walkable(_atlas(cell)):
		return true
	return is_hole(cell) and not hole_gap(feet_pos, cell)

func feet_cell(feet: Vector2) -> Vector2i:
	return cell_at(feet)

# Floor number 0 is the ground-floor row. Floor 1 is the row above it.
func floor_number(cell: Vector2i) -> int:
	return _bottom_row() - cell.y

func cell_on_floor(number: int, column: int) -> Vector2i:
	return Vector2i(column, _bottom_row() - number)

func _bottom_row() -> int:
	var bounds := tiles.get_used_rect()
	return bounds.position.y + bounds.size.y - 1

func cell_x(cell: Vector2i) -> float:
	return cell_center(cell).x

func shaft_feet_lines(cell: Vector2i) -> Array[float]:
	var lines: Array[float] = []
	for shaft_cell in shaft_cells(cell):
		lines.append(climb_feet_y(shaft_cell))
	return lines

func can_climb(feet_pos: Vector2, dir: Vector2i) -> bool:
	var lines := shaft_feet_lines(feet_cell(feet_pos))
	for line in lines:
		if dir == Vector2i.UP and line < feet_pos.y - 0.5:
			return true
		if dir == Vector2i.DOWN and line > feet_pos.y + 0.5:
			return true
	return false

# Next floor line ahead of a climb, ignoring a line he is already on.
func floor_line_ahead(feet_y: float, climb_dir: Vector2i, lines: Array[float], slack: float = 0.01) -> float:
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
		return best
	return INF

# Closest floor line behind a climb, within slack pixels.
func floor_line_behind(feet_y: float, climb_dir: Vector2i, lines: Array[float], slack: float) -> float:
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
		return best
	return INF

func is_hole(cell: Vector2i) -> bool:
	return _atlas(cell) == ATLAS_HOLE

func can_walk(cell: Vector2i) -> bool:
	var atlas := _atlas(cell)
	return _is_walkable(atlas) or atlas == ATLAS_HOLE

func cell_center(cell: Vector2i) -> Vector2:
	return tiles.to_global(tiles.map_to_local(cell))

func hole_gap(world: Vector2, cell: Vector2i) -> bool:
	if not is_hole(cell):
		return false
	var center_x := tiles.to_global(tiles.map_to_local(cell)).x
	var into := world.x - (center_x - TILE_SIZE * 0.5)
	return into >= LIP and into < TILE_SIZE - LIP

func hold_hole(cell: Vector2i) -> void:
	_held_holes[cell] = true
	_rebuild_row(cell.y)

func release_hole(cell: Vector2i) -> void:
	_held_holes.erase(cell)
	_rebuild_row(cell.y)

func _atlas(cell: Vector2i) -> Vector2i:
	if tiles.get_cell_source_id(cell) == -1:
		return Vector2i(-1, -1)
	return tiles.get_cell_atlas_coords(cell)

func _row_is_ground(row: int) -> bool:
	for cell in tiles.get_used_cells():
		if cell.y != row:
			continue
		var atlas := _atlas(cell)
		if atlas == ATLAS_GROUND or atlas == ATLAS_LADDER_BOTTOM_GROUND:
			return true
	return false

func _columns_on(row: int) -> Array[int]:
	var columns: Array[int] = []
	for cell in tiles.get_used_cells():
		if cell.y == row:
			columns.append(cell.x)
	columns.sort()
	return columns

func _segments_for(row: int) -> Array[Vector2]:
	var columns := _columns_on(row)
	if columns.is_empty():
		return []
	var pieces: Array[Vector2] = []
	for x in range(columns[0], columns[-1] + 1):
		var cell := Vector2i(x, row)
		var center_x := tiles.map_to_local(cell).x
		var left := center_x - TILE_SIZE * 0.5
		var right := center_x + TILE_SIZE * 0.5
		var atlas := _atlas(cell)
		if atlas == ATLAS_HOLE or _held_holes.has(cell):
			pieces.append(Vector2(left, left + LIP))
			pieces.append(Vector2(right - LIP, right))
		elif _is_walkable(atlas):
			pieces.append(Vector2(left, right))
	return _merge_segments(pieces)

func _merge_segments(pieces: Array[Vector2]) -> Array[Vector2]:
	if pieces.is_empty():
		return []
	var merged: Array[Vector2] = [pieces[0]]
	for index in range(1, pieces.size()):
		var previous: Vector2 = merged[-1]
		var next: Vector2 = pieces[index]
		if next.x <= previous.y + 0.01:
			merged[-1] = Vector2(previous.x, maxf(previous.y, next.y))
		else:
			merged.append(next)
	return merged

func _is_walkable(atlas: Vector2i) -> bool:
	return atlas in [
		ATLAS_FLOOR,
		ATLAS_LADDER_TOP,
		ATLAS_LADDER_BOTTOM,
		ATLAS_LADDER_MIDDLE,
		ATLAS_PARTIAL_1,
		ATLAS_PARTIAL_2,
		ATLAS_GROUND,
		ATLAS_LADDER_BOTTOM_GROUND,
	]

func _is_floor_atlas(atlas: Vector2i) -> bool:
	return _is_walkable(atlas) or atlas == ATLAS_HOLE

func _rebuild_row(row: int) -> void:
	var span = _spans.get(row)
	if span == null:
		return
	span.rebuild(_segments_for(row))

func _to_solid(cell: Vector2i) -> void:
	_set_stage(cell, ATLAS_FLOOR)

func dig(cell: Vector2i) -> bool:
	var stage := _dig_stage(cell)
	if stage < 0 or stage >= DIG_STAGES.size() - 1:
		return false
	_set_stage(cell, DIG_STAGES[stage + 1])
	PlayLog.board_event("dig", self, cell)
	return true

func fill(cell: Vector2i) -> bool:
	var stage := _dig_stage(cell)
	if stage <= 0:
		return false
	_set_stage(cell, DIG_STAGES[stage - 1])
	PlayLog.board_event("fill", self, cell)
	return true

func restore(cell: Vector2i) -> void:
	_to_solid(cell)
	PlayLog.board_event("hole_restore", self, cell)

func _dig_stage(cell: Vector2i) -> int:
	return DIG_STAGES.find(_atlas(cell))

func _set_stage(cell: Vector2i, atlas: Vector2i) -> void:
	if tiles.get_cell_source_id(cell) == -1 or not _is_floor_atlas(atlas):
		return
	tiles.set_cell(cell, tiles.get_cell_source_id(cell), atlas)
	_rebuild_row(cell.y)
