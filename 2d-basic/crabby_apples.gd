class_name CrabbyApplesBasic2D
extends Node2D

const CHAIN_POINTS := 5
const CLEAR_POINTS := 20
const CLEAR_PAUSE := 5.0
const START_LIVES := 3

@export var level_number: int = 1
@export var levels: GameLevelsBasic2D

@onready var board: CrabbyGameBoardBasic2D = $CrabbyGameBoard
@onready var ui: CrabbyUIBasic2D = $CrabbyUI
@onready var camera: CrabbyCameraBasic2D = $CrabbyCamera
@onready var shoveler: ShovelerBasic2D = $Shoveler
@onready var splat_sound: AudioStreamPlayer = $SplatSound
@onready var dig_sound: AudioStreamPlayer = $DiggingSound
@onready var smash_sound: AudioStreamPlayer = $SmashingSound
@onready var ooph_sound: AudioStreamPlayer = $OophSound
@onready var clank_sound: AudioStreamPlayer = $ClankSound
@onready var tada_sound: AudioStreamPlayer = $TadaSound

var score := 0
var lives := START_LIVES
var _round_over := false
var _restarting := false
var _random_run := false
var _rolled: LevelDefinitionBasic2D
var _offering_random := false
var _savoring := false
var _savor_id := 0
var _apples: Array[CrabbyBasic2D] = []
var _spawn := CrabbySpawnBasic2D.new()

func _ready() -> void:
	shoveler.started.connect(_on_shoveler_started)
	shoveler.caught.connect(_on_shoveler_caught)
	shoveler.landed.connect(_on_shoveler_landed)
	shoveler.dig_began.connect(_on_shoveler_dig_began)
	shoveler.smash_began.connect(_on_shoveler_smash_began)
	shoveler.dig.connect(_on_shoveler_dig)
	shoveler.smash.connect(_on_shoveler_smash)
	ui.restart_confirmed.connect(_on_restart_confirmed)
	ui.restart_canceled.connect(_on_restart_canceled)
	ui.random_confirmed.connect(_on_random_confirmed)
	ui.random_canceled.connect(_on_random_canceled)
	ui.quit_confirmed.connect(_on_quit_confirmed)
	ui.quit_canceled.connect(_on_quit_canceled)
	ui.help_changed.connect(_refresh_pause)
	ui.set_level(level_number)
	ui.set_score(score)
	ui.set_lives(lives)
	camera.play_area = ui.play_area()
	camera.fit_board()
	_place_shoveler()
	_spawn.spawn(self)
	_refresh_pause()

func live_apples() -> Array[CrabbyBasic2D]:
	var live: Array[CrabbyBasic2D] = []
	for apple in _apples:
		if is_instance_valid(apple) and not apple.is_queued_for_deletion():
			live.append(apple)
	return live

func stuck_apple_in(cell: Vector2i) -> CrabbyBasic2D:
	for apple in live_apples():
		if apple.is_stuck() and apple.hole_cell() == cell:
			return apple
	return null

func remember_apple(apple: CrabbyBasic2D) -> void:
	_apples.append(apple)

func uses_random_layout() -> bool:
	return _random_run

func rolled_layout() -> LevelDefinitionBasic2D:
	return _rolled

func register_apple(apple: CrabbyBasic2D) -> void:
	remember_apple(apple)
	apple.splatted.connect(_on_apple_splatted.bind(apple))
	apple.chained.connect(_on_apple_chained)
	apple.tree_exited.connect(_on_apple_gone.bind(apple))

func escaping_apple_in(cell: Vector2i) -> CrabbyBasic2D:
	for apple in live_apples():
		if apple.is_escaping() and apple.hole_cell() == cell:
			return apple
	return null

func _refresh_pause() -> void:
	if not is_inside_tree():
		return
	get_tree().paused = (
		_savoring
		or ui.is_asking_restart()
		or ui.is_asking_random()
		or ui.is_asking_quit()
		or ui.is_help_visible()
	)

func _on_shoveler_started() -> void:
	for apple in live_apples():
		apple.begin()

func _on_shoveler_caught() -> void:
	_round_over = true
	lives = maxi(lives - 1, 0)
	ui.set_lives(lives)
	clank_sound.play()
	for apple in live_apples():
		apple.halt()
	if lives > 0:
		ui.show_retry()
	else:
		ui.show_outcome(false)

func _on_shoveler_landed() -> void:
	if _round_over:
		return
	ooph_sound.play()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo() or not event.is_pressed():
		return
	if event.is_action("quit"):
		_on_quit_pressed()
	elif event.is_action("replay"):
		_on_replay_pressed()
	elif event.is_action("help"):
		ui.show_help()

func _on_quit_pressed() -> void:
	if _restarting or ui.is_asking_restart() or ui.is_asking_random() or ui.is_asking_quit():
		return
	ui.ask_quit()
	_refresh_pause()

func _on_quit_confirmed() -> void:
	get_tree().quit()

func _on_quit_canceled() -> void:
	_refresh_pause()

func _on_replay_pressed() -> void:
	if _restarting or ui.is_asking_restart() or ui.is_asking_random() or ui.is_asking_quit():
		return
	if _round_over:
		if shoveler.is_dead() and lives > 0:
			_retry_level()
		else:
			_restart()
		return
	ui.ask_restart()
	_refresh_pause()

func _on_restart_confirmed() -> void:
	_restart()

func _on_restart_canceled() -> void:
	_refresh_pause()

func _restart() -> void:
	_reset_round(true)

func _retry_level() -> void:
	_reset_round(false)

func _reset_round(full_restart: bool) -> void:
	if _restarting:
		return
	_restarting = true
	_savoring = false
	_savor_id += 1
	ui.hide_help()
	_refresh_pause()
	for apple in live_apples():
		apple.queue_free()
	await get_tree().process_frame
	if full_restart:
		score = 0
		lives = START_LIVES
		level_number = 1
		_random_run = false
		_rolled = null
	_round_over = false
	_offering_random = false
	board.restore_opening()
	_place_shoveler()
	shoveler.reset_round()
	ui.set_level(level_number)
	ui.set_score(score)
	ui.set_lives(lives)
	ui.show_opening()
	_spawn.spawn(self)
	_restarting = false
	_refresh_pause()

func _add_score(points: int) -> void:
	score += points
	ui.set_score(score)

func _on_apple_splatted(apple: CrabbyBasic2D) -> void:
	_add_score(apple.splat_points())
	splat_sound.play()

func _on_apple_chained() -> void:
	_add_score(CHAIN_POINTS)

func _on_apple_gone(apple: CrabbyBasic2D) -> void:
	_apples.erase(apple)
	if is_inside_tree():
		call_deferred("_check_level_clear")

func _check_level_clear() -> void:
	if not is_inside_tree():
		return
	if _restarting or _round_over or _offering_random or _savoring or shoveler.is_dead():
		return
	if not live_apples().is_empty():
		return
	_savoring = true
	_savor_id += 1
	var savor_id := _savor_id
	_add_score(CLEAR_POINTS)
	lives = mini(START_LIVES, lives + 1)
	ui.set_lives(lives)
	tada_sound.play()
	ui.show_clear()
	_refresh_pause()
	await get_tree().create_timer(CLEAR_PAUSE, true).timeout
	if savor_id != _savor_id or _restarting:
		return
	_savoring = false
	_refresh_pause()
	var next := level_number + 1
	if _random_run:
		_rolled = _spawn.roll_random(self)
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
	shoveler.reset_round()
	ui.set_level(level_number)
	ui.show_opening()
	_spawn.spawn(self)

func _offer_random() -> void:
	_offering_random = true
	ui.ask_random()
	_refresh_pause()

func _on_random_confirmed() -> void:
	_offering_random = false
	_random_run = true
	_rolled = _spawn.roll_random(self)
	_refresh_pause()
	_begin_round(level_number + 1)

func _on_random_canceled() -> void:
	_offering_random = false
	_refresh_pause()
	_win()

func _win() -> void:
	_round_over = true
	ui.show_outcome(true)

func _place_shoveler() -> void:
	var level := _spawn.level_this_round(self)
	if level == null:
		return
	var feet: Vector2 = board.feet_at(level.shoveler_floor, level.shoveler_column)
	if feet == Vector2.INF:
		return
	shoveler.mark_start(feet)

func _cell_ahead() -> Vector2i:
	return board.target_cell(shoveler.get_feet_position(), shoveler.direction)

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
	if escaping_apple_in(cell) != null:
		return
	if stuck_apple_in(cell) != null:
		smash_sound.play()
	else:
		dig_sound.play()

func _on_shoveler_smash() -> void:
	if _round_over:
		return
	var cell := _cell_ahead()
	if escaping_apple_in(cell) != null:
		return
	var stuck := stuck_apple_in(cell)
	if not board.fill_step(cell):
		return
	if board.is_hole(cell) or board.is_partial_hole(cell):
		return
	if stuck != null:
		stuck.smash_through()
