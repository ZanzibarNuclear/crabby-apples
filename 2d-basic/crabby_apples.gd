extends Node2D

const ROTTEN_SCENE := preload("res://2d-basic/rotten_crabby.tscn")
const GOLDEN_SCENE := preload("res://2d-basic/golden_crabby.tscn")
const GREEN_SCENE := preload("res://2d-basic/green_crabby.tscn")
const CHAIN_POINTS := 5
const CLEAR_POINTS := 20
# Hold the cleared board so the fanfare and the win can land.
const CLEAR_PAUSE := 5.0
const START_LIVES := 3

# The round that is playing. 1 is the first. Clear it without dying and the
# next designed round starts. After the last one, the player can keep going
# on random rolls. The score carries until the last life is gone.
@export var level_number: int = 1
@export var levels: GameLevelsBasic2D

@onready var board = $CrabbyGameBoard
@onready var ui = $CrabbyUI
@onready var camera = $CrabbyCamera
@onready var theme_music = $ThemeSong
@onready var splat_sound = $SplatSound
@onready var dig_sound = $DiggingSound
@onready var smash_sound = $SmashingSound
@onready var ooph_sound = $OophSound
@onready var clank_sound = $ClankSound
@onready var tada_sound = $TadaSound

var score := 0
var lives := START_LIVES
var _round_over := false
var _restarting := false
# Past the designed rounds. Each clear rolls random_level again.
var _random_run := false
var _rolled: LevelDefinitionBasic2D
var _offering_random := false
# Fanfare is playing and the next round has not started yet.
var _savoring := false
var _savor_id := 0

func _ready() -> void:
	$Shoveler.started.connect(_on_shoveler_started)
	$Shoveler.caught.connect(_on_shoveler_caught)
	$Shoveler.landed.connect(_on_shoveler_landed)
	$Shoveler.dig_began.connect(_on_shoveler_dig_began)
	$Shoveler.smash_began.connect(_on_shoveler_smash_began)
	ui.restart_confirmed.connect(_on_restart_confirmed)
	ui.restart_canceled.connect(_on_restart_canceled)
	ui.random_confirmed.connect(_on_random_confirmed)
	ui.random_canceled.connect(_on_random_canceled)
	ui.quit_confirmed.connect(_on_quit_confirmed)
	ui.quit_canceled.connect(_on_quit_canceled)
	ui.set_level(level_number)
	ui.set_score(score)
	ui.set_lives(lives)
	camera.play_area = ui.play_area()
	camera.fit_board()
	_place_shoveler()
	_spawn_apples()

func _on_shoveler_started() -> void:
	for apple in get_tree().get_nodes_in_group("crabby"):
		apple.begin()

func _on_shoveler_caught() -> void:
	_round_over = true
	lives = maxi(lives - 1, 0)
	ui.set_lives(lives)
	clank_sound.play()
	for apple in get_tree().get_nodes_in_group("crabby"):
		apple.halt()
	if lives > 0:
		ui.show_retry()
	else:
		ui.show_outcome(false)

func _on_shoveler_landed() -> void:
	if _round_over:
		return
	ooph_sound.play()

func _process(_delta: float) -> void:
	if Input.is_action_just_pressed("quit"):
		_on_quit_pressed()
	elif Input.is_action_just_pressed("replay"):
		_on_replay_pressed()
	elif Input.is_action_just_pressed("help"):
		ui.show_help()

# Q always asks first. Yes closes the game. No leaves the round as it is.
func _on_quit_pressed() -> void:
	if _restarting or ui.is_asking_restart() or ui.is_asking_random() or ui.is_asking_quit():
		return
	get_tree().paused = true
	ui.ask_quit()

func _on_quit_confirmed() -> void:
	get_tree().quit()

func _on_quit_canceled() -> void:
	get_tree().paused = false

# P in the middle of a round asks first. After a death with lives left it retries
# that level. After a win or the last life it starts over.
func _on_replay_pressed() -> void:
	if _restarting or ui.is_asking_restart() or ui.is_asking_random() or ui.is_asking_quit():
		return
	if _round_over:
		if $Shoveler.is_dead() and lives > 0:
			_retry_level()
		else:
			_restart()
		return
	get_tree().paused = true
	ui.ask_restart()

func _on_restart_confirmed() -> void:
	get_tree().paused = false
	_restart()

func _on_restart_canceled() -> void:
	get_tree().paused = false

func _restart() -> void:
	if _restarting:
		return
	_restarting = true
	_savoring = false
	_savor_id += 1
	get_tree().paused = false
	ui.hide_help()
	for apple in get_tree().get_nodes_in_group("crabby"):
		apple.queue_free()
	await get_tree().process_frame
	score = 0
	lives = START_LIVES
	level_number = 1
	_round_over = false
	_random_run = false
	_rolled = null
	_offering_random = false
	board.restore_opening()
	_place_shoveler()
	$Shoveler.reset_round()
	ui.set_level(level_number)
	ui.set_score(score)
	ui.set_lives(lives)
	ui.show_opening()
	print("Oh no. The place is crawling with mutant rotten apples. Dig some holes!")
	_spawn_apples()
	_restarting = false

# Same round, same score, one fewer life. The board starts clean again.
func _retry_level() -> void:
	if _restarting:
		return
	_restarting = true
	_savoring = false
	_savor_id += 1
	get_tree().paused = false
	ui.hide_help()
	for apple in get_tree().get_nodes_in_group("crabby"):
		apple.queue_free()
	await get_tree().process_frame
	_round_over = false
	_offering_random = false
	board.restore_opening()
	_place_shoveler()
	$Shoveler.reset_round()
	ui.set_level(level_number)
	ui.set_score(score)
	ui.set_lives(lives)
	ui.show_opening()
	print("Try that level again.")
	_spawn_apples()
	_restarting = false

func _add_score(points: int) -> void:
	score += points
	ui.set_score(score)

func _on_apple_splatted(apple: CrabbyBasic2D) -> void:
	_add_score(apple.splat_points())
	splat_sound.play()

func _on_apple_chained() -> void:
	_add_score(CHAIN_POINTS)

func _on_apple_gone() -> void:
	call_deferred("_check_level_clear")

func _check_level_clear() -> void:
	if _restarting or _round_over or _offering_random or _savoring or $Shoveler.is_dead():
		return
	if not get_tree().get_nodes_in_group("crabby").is_empty():
		return
	_savoring = true
	_savor_id += 1
	var savor_id := _savor_id
	_add_score(CLEAR_POINTS)
	lives = mini(START_LIVES, lives + 1)
	ui.set_lives(lives)
	tada_sound.play()
	ui.show_clear()
	get_tree().paused = true
	await get_tree().create_timer(CLEAR_PAUSE, true).timeout
	if savor_id != _savor_id or _restarting:
		return
	get_tree().paused = false
	_savoring = false
	var next := level_number + 1
	if _random_run:
		_rolled = _roll_random()
		_begin_round(next)
		return
	if levels != null and next <= levels.rounds.size():
		_begin_round(next)
		return
	if levels != null and levels.random_level != null:
		_offer_random()
		return
	_win()

func _begin_round(number: int) -> void:
	level_number = number
	board.restore_opening()
	_place_shoveler()
	$Shoveler.reset_round()
	ui.set_level(level_number)
	ui.show_opening()
	print("Level ", level_number, " is next.")
	_spawn_apples()

func _offer_random() -> void:
	_offering_random = true
	get_tree().paused = true
	ui.ask_random()

func _on_random_confirmed() -> void:
	get_tree().paused = false
	_offering_random = false
	_random_run = true
	_rolled = _roll_random()
	_begin_round(level_number + 1)

func _on_random_canceled() -> void:
	get_tree().paused = false
	_offering_random = false
	_win()

func _win() -> void:
	_round_over = true
	print("Every level is clear.")
	ui.show_outcome(true)

# Stand him on this round's floor and column. The spot is the middle of that tile.
func _place_shoveler() -> void:
	var level := _level_this_round()
	if level == null:
		return
	var feet: Vector2 = board.feet_at(level.shoveler_floor, level.shoveler_column)
	if feet == Vector2.INF:
		print("No standing cell for the shoveler on floor ", level.shoveler_floor, " column ", level.shoveler_column, ".")
		return
	$Shoveler.mark_start(feet)

func _spawn_apples() -> void:
	var level := _level_this_round()
	if level == null:
		print("No level resource for round ", level_number, ".")
		return
	_spawn_fixed(level)

# A new layout from the random level: shoveler cell, apple count, apple cells.
# The count stays between min_apples and max_apples, and no two share a cell.
func _roll_random() -> LevelDefinitionBasic2D:
	var template := levels.random_level
	var rolled := LevelDefinitionBasic2D.new()
	# Holes from the round just cleared are not part of the new layout.
	board.restore_opening()
	var open: Array[Vector2i] = []
	var height: int = board.used_cells().size.y
	for floor_number in height:
		for spot in board.spots_on_floor(floor_number):
			open.append(Vector2i(spot.x, floor_number))
	open.shuffle()
	if open.is_empty():
		print("The random level has nowhere to stand.")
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
		var spawn := AppleSpawnBasic2D.new()
		spawn.floor_number = spot.y
		spawn.column = spot.x
		spawn.facing = AppleSpawnBasic2D.Facing.RIGHT if randi() % 2 == 0 else AppleSpawnBasic2D.Facing.LEFT
		apples.append(spawn)
	rolled.apples = apples
	print("Random level: shoveler on floor ", stand.y, " column ", stand.x, ", ", count, " apples.")
	return rolled

func _scene_for(kind: AppleSpawnBasic2D.Kind) -> PackedScene:
	match kind:
		AppleSpawnBasic2D.Kind.GOLDEN:
			return GOLDEN_SCENE
		AppleSpawnBasic2D.Kind.GREEN:
			return GREEN_SCENE
		_:
			return ROTTEN_SCENE

func _level_this_round() -> LevelDefinitionBasic2D:
	if _random_run:
		return _rolled
	if levels == null:
		return null
	var index := level_number - 1
	if index < 0 or index >= levels.rounds.size():
		return null
	return levels.rounds[index]

func _spawn_fixed(level: LevelDefinitionBasic2D) -> void:
	print("Level ", level_number, " starts with ", level.apples.size(), " apples.")
	# The Shoveler is first. Landing on his hitbox at the start is a loss.
	var blocked: Array[Node2D] = [$Shoveler]
	for apple_spawn in level.apples:
		if apple_spawn == null:
			continue
		_place_apple(apple_spawn, blocked)

func _place_apple(apple_spawn: AppleSpawnBasic2D, blocked: Array[Node2D]) -> void:
	var kind := apple_spawn.kind_name()
	var floor_number := apple_spawn.floor_number
	var column := apple_spawn.column
	var facing := apple_spawn.facing_name()
	var apple := _scene_for(apple_spawn.kind).instantiate()
	var feet: Vector2 = board.feet_at(floor_number, column)
	if feet == Vector2.INF:
		apple.free()
		print("No standing cell on floor ", floor_number, " column ", column, ".")
		return
	if not _stand_apple(apple, feet, blocked, apple_spawn.facing_dir()):
		print("Floor ", floor_number, " column ", column, " is already taken.")
		return
	print(kind, " apple stands on floor ", floor_number, " column ", column, " facing ", facing, ".")

# Put the apple on the board and remember it, so later apples miss it.
# facing ZERO leaves the random facing from _ready.
func _stand_apple(apple: Area2D, feet: Vector2, blocked: Array[Node2D], facing: Vector2i = Vector2i.ZERO) -> bool:
	if not _misses_everyone(apple, feet, blocked):
		apple.free()
		return false
	apple.board = board
	apple.stand_on(feet)
	add_child(apple)
	apple.splatted.connect(_on_apple_splatted.bind(apple))
	apple.chained.connect(_on_apple_chained)
	apple.tree_exited.connect(_on_apple_gone)
	if facing != Vector2i.ZERO:
		apple.face(facing)
	blocked.append(apple)
	return true

# One pixel of air, so the rectangles are not already touching.
func _misses_everyone(apple: Area2D, feet: Vector2, blocked: Array[Node2D]) -> bool:
	var mine: Rect2 = board.hitbox_at(apple, feet)
	for body in blocked:
		if mine.grow(1.0).intersects(board.hitbox_of(body)):
			return false
	return true

func _cell_ahead() -> Vector2i:
	return board.target_cell($Shoveler.get_feet_position(), $Shoveler.direction)

func _on_shoveler_dig_began() -> void:
	if _round_over:
		return
	dig_sound.play()

func _on_shoveler_dig() -> void:
	if _round_over:
		return
	board.dig_step(_cell_ahead())

func _on_shoveler_smash_began() -> void:
	if _round_over:
		return
	var cell := _cell_ahead()
	for apple in get_tree().get_nodes_in_group("crabby"):
		if apple.is_escaping() and apple.hole_cell() == cell:
			return
	# Filling an empty hole is still a shovel in dirt. A stuck apple takes the hit.
	if _stuck_apple_in(cell) != null:
		smash_sound.play()
	else:
		dig_sound.play()

func _on_shoveler_smash() -> void:
	if _round_over:
		return
	var cell := _cell_ahead()
	for apple in get_tree().get_nodes_in_group("crabby"):
		if apple.is_escaping() and apple.hole_cell() == cell:
			return
	var stuck := _stuck_apple_in(cell)
	if not board.fill_step(cell):
		return
	# The apple stays put until the third swing puts the floor back.
	if board.is_hole(cell) or board.is_partial_hole(cell):
		return
	if stuck != null:
		stuck.smash_through()

func _stuck_apple_in(cell: Vector2i) -> Area2D:
	for apple in get_tree().get_nodes_in_group("crabby"):
		if apple.is_stuck() and apple.hole_cell() == cell:
			return apple
	return null
