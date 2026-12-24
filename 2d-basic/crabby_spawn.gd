class_name CrabbySpawnBasic2D
extends RefCounted

const ROTTEN_SCENE := preload("res://2d-basic/rotten_crabby.tscn")
const GOLDEN_SCENE := preload("res://2d-basic/golden_crabby.tscn")
const GREEN_SCENE := preload("res://2d-basic/green_crabby.tscn")

# Places the round's apples and rolls a random layout.

func spawn(game: CrabbyApplesBasic2D) -> void:
	var level := level_this_round(game)
	if level == null:
		return
	var blocked: Array[Node2D] = [game.shoveler]
	for apple_spawn in level.apples:
		if apple_spawn == null:
			continue
		_place_apple(game, apple_spawn, blocked)

func roll_random(game: CrabbyApplesBasic2D) -> LevelDefinitionBasic2D:
	var template := game.levels.random_level
	var rolled := LevelDefinitionBasic2D.new()
	game.board.restore_opening()
	var open: Array[Vector2i] = []
	var height: int = game.board.used_cells().size.y
	for floor_number in height:
		for spot in game.board.spots_on_floor(floor_number):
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
	var apples: Array[AppleSpawnBasic2D] = []
	for index in count:
		var spot: Vector2i = open[index]
		var spawn_apple := AppleSpawnBasic2D.new()
		spawn_apple.floor_number = spot.y
		spawn_apple.column = spot.x
		spawn_apple.facing = AppleSpawnBasic2D.Facing.RIGHT if randi() % 2 == 0 else AppleSpawnBasic2D.Facing.LEFT
		apples.append(spawn_apple)
	rolled.apples = apples
	return rolled

func level_this_round(game: CrabbyApplesBasic2D) -> LevelDefinitionBasic2D:
	if game._random_run:
		return game._rolled
	if game.levels == null:
		return null
	var index := game.level_number - 1
	if index < 0 or index >= game.levels.rounds.size():
		return null
	return game.levels.rounds[index]

func _place_apple(game: CrabbyApplesBasic2D, apple_spawn: AppleSpawnBasic2D, blocked: Array[Node2D]) -> void:
	var apple := _scene_for(apple_spawn.kind).instantiate() as CrabbyBasic2D
	var feet: Vector2 = game.board.feet_at(apple_spawn.floor_number, apple_spawn.column)
	if feet == Vector2.INF:
		apple.free()
		return
	_stand_apple(game, apple, feet, blocked, apple_spawn.facing_dir())

func _stand_apple(game: CrabbyApplesBasic2D, apple: CrabbyBasic2D, feet: Vector2, blocked: Array[Node2D], facing: Vector2i = Vector2i.ZERO) -> bool:
	if not _misses_everyone(game, apple, feet, blocked):
		apple.free()
		return false
	apple.board = game.board
	apple.stand_on(feet)
	game.add_child(apple)
	game.remember_apple(apple)
	apple.splatted.connect(game._on_apple_splatted.bind(apple))
	apple.chained.connect(game._on_apple_chained)
	apple.tree_exited.connect(game._on_apple_gone.bind(apple))
	if facing != Vector2i.ZERO:
		apple.face(facing)
	blocked.append(apple)
	return true

func _misses_everyone(game: CrabbyApplesBasic2D, apple: Area2D, feet: Vector2, blocked: Array[Node2D]) -> bool:
	var mine: Rect2 = game.board.hitbox_at(apple, feet)
	for body in blocked:
		if mine.grow(1.0).intersects(game.board.hitbox_of(body)):
			return false
	return true

func _scene_for(kind: AppleSpawnBasic2D.Kind) -> PackedScene:
	match kind:
		AppleSpawnBasic2D.Kind.GOLDEN:
			return GOLDEN_SCENE
		AppleSpawnBasic2D.Kind.GREEN:
			return GREEN_SCENE
		_:
			return ROTTEN_SCENE
