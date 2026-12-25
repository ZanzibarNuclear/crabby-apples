extends Node2D

const STONE_FLOOR := preload("res://2d-physics/stone_floor.tscn")
const SOLID_FLOOR := preload("res://2d-physics/solid_floor.tscn")
const PARTIAL_HOLE_1 := preload("res://2d-physics/floor_with_partial_hole_1.tscn")
const PARTIAL_HOLE_2 := preload("res://2d-physics/floor_with_partial_hole_2.tscn")
const HOLE := preload("res://2d-physics/floor_with_hole.tscn")
const LADDER_SEGMENT := preload("res://2d-physics/ladder_segment.tscn")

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

@onready var tiles: TileMapLayer = $GameBoardTiles
var _floors: Dictionary = {}
var _speed := 0.75
var _demo_cell := Vector2i(3, 4)
var _demo_filling := false
var _count := 0.0
var _restore_demo_cell := Vector2i(5, 4)
var _restore_beat := 0.0

func _ready() -> void:
	get_tree().debug_collisions_hint = true
	_set_up_board_constraints()
	_to_solid(Vector2i(3, 0))
	_to_partial_1(Vector2i(3, 1))
	_to_partial_2(Vector2i(3, 2))
	_to_hole(Vector2i(3, 3))

func _process(_delta: float) -> void:
	dig_fill_demo(_delta)
	restore_demo(_delta)

func dig_fill_demo(delta: float):
	_count += delta
	if _count < _speed:
		return
	if _demo_filling:
		if not fill(_demo_cell):
			_demo_filling = false
	elif not dig(_demo_cell):
		_demo_filling = true
	_count = 0.0

func restore_demo(delta: float):
	_restore_beat += delta
	if _restore_beat < _speed:
		return
	if _demo_filling:
		restore(_restore_demo_cell)
	else:
		_to_hole(_restore_demo_cell)
	_restore_beat = 0.0

func _set_up_board_constraints() -> void:
	for cell in tiles.get_used_cells():
		var atlas := _atlas(cell)
		var floor_scene := _floor_scene_for(atlas)
		if floor_scene != null:
			_add_piece(floor_scene, cell)
		if _needs_ladder_segment(atlas):
			_add_piece(LADDER_SEGMENT, cell)

func stand_position(cell: Vector2i) -> Vector2:
	# Feet rest 5 px above the bottom of the tile.
	return tiles.to_global(tiles.map_to_local(cell) + Vector2(0, 11))

func _atlas(cell: Vector2i) -> Vector2i:
	if tiles.get_cell_source_id(cell) == -1:
		return Vector2i(-1, -1)
	return tiles.get_cell_atlas_coords(cell)

func _floor_scene_for(atlas: Vector2i) -> PackedScene:
	match atlas:
		ATLAS_GROUND, ATLAS_LADDER_BOTTOM_GROUND:
			return STONE_FLOOR
		ATLAS_FLOOR, ATLAS_LADDER_TOP, ATLAS_LADDER_MIDDLE, ATLAS_LADDER_BOTTOM:
			return SOLID_FLOOR
		ATLAS_PARTIAL_1:
			return PARTIAL_HOLE_1
		ATLAS_PARTIAL_2:
			return PARTIAL_HOLE_2
		ATLAS_HOLE:
			return HOLE
		_:
			return null

func _needs_ladder_segment(atlas: Vector2i) -> bool:
	return atlas in [
		ATLAS_LADDER_MIDDLE,
		ATLAS_LADDER_BOTTOM,
		ATLAS_LADDER_BOTTOM_GROUND,
	]

func _add_piece(scene: PackedScene, cell: Vector2i) -> void:
	var piece := scene.instantiate() as Node2D
	piece.position = tiles.map_to_local(cell)
	add_child(piece)
	if scene != LADDER_SEGMENT:
		_floors[cell] = piece

func _to_partial_1(cell: Vector2i) -> void:
	_set_stage(cell, ATLAS_PARTIAL_1)

func _to_partial_2(cell: Vector2i) -> void:
	_set_stage(cell, ATLAS_PARTIAL_2)

func _to_hole(cell: Vector2i) -> void:
	_set_stage(cell, ATLAS_HOLE)

func _to_solid(cell: Vector2i) -> void:
	_set_stage(cell, ATLAS_FLOOR)

func dig(cell: Vector2i) -> bool:
	var stage := _dig_stage(cell)
	if stage < 0 or stage >= DIG_STAGES.size() - 1:
		return false
	_set_stage(cell, DIG_STAGES[stage + 1])
	return true

func fill(cell: Vector2i) -> bool:
	var stage := _dig_stage(cell)
	if stage <= 0:
		return false
	_set_stage(cell, DIG_STAGES[stage - 1])
	return true

func restore(cell: Vector2i) -> void:
	_to_solid(cell)

func _dig_stage(cell: Vector2i) -> int:
	return DIG_STAGES.find(_atlas(cell))

func _set_stage(cell: Vector2i, atlas: Vector2i) -> void:
	var floor_scene := _floor_scene_for(atlas)
	if floor_scene == null or tiles.get_cell_source_id(cell) == -1:
		return
	tiles.set_cell(cell, tiles.get_cell_source_id(cell), atlas)
	var old_floor: Node = _floors.get(cell)
	if old_floor != null:
		_floors.erase(cell)
		old_floor.queue_free()
	_add_piece(floor_scene, cell)
