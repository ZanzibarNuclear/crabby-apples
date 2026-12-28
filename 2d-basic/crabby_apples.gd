class_name CrabbyApplesBasic2D
extends Node2D

@export var level_number: int = 1
@export var levels: GameLevels

@onready var board: CrabbyGameBoardBasic2D = $CrabbyGameBoard
@onready var ui: CrabbyUI = $CrabbyUI
@onready var camera: CrabbyCamera = $CrabbyCamera
@onready var shoveler: ShovelerBasic2D = $Shoveler
@onready var sounds: CrabbySounds = $CrabbySounds

var round := CrabbyRound.new()
var _apples: Array[CrabbyBasic2D] = []
var _spawn := CrabbySpawnBasic2D.new()

func _ready() -> void:
	shoveler.started.connect(_on_shoveler_started)
	shoveler.caught.connect(round.on_shoveler_caught)
	shoveler.landed.connect(_on_shoveler_landed)
	shoveler.dig_began.connect(_on_shoveler_dig_began)
	shoveler.smash_began.connect(_on_shoveler_smash_began)
	shoveler.dig.connect(_on_shoveler_dig)
	shoveler.smash.connect(_on_shoveler_smash)
	round.setup(self, ui)
	camera.play_area = ui.play_area()
	camera.fit_board()
	_place_shoveler()
	_spawn.spawn(self)
	PlayLog.round_event("round_start", self)
	round.refresh_pause()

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
	return round.uses_random_layout()

func rolled_layout() -> LevelDefinition:
	return round.rolled_layout()

func register_apple(apple: CrabbyBasic2D) -> void:
	remember_apple(apple)
	apple.splatted.connect(_on_apple_splatted.bind(apple))
	apple.chained.connect(round.on_apple_chained)
	apple.tree_exited.connect(_on_apple_gone.bind(apple))
	PlayLog.apple_event("spawn", apple)

func escaping_apple_in(cell: Vector2i) -> CrabbyBasic2D:
	for apple in live_apples():
		if apple.is_escaping() and apple.hole_cell() == cell:
			return apple
	return null

func halt_apples() -> void:
	PlayLog.round_event("halt_apples", self)
	for apple in live_apples():
		apple.halt()

func shoveler_dead() -> bool:
	return shoveler != null and shoveler.is_dead()

func clear_actors() -> void:
	for apple in live_apples():
		apple.queue_free()
	_apples.clear()

func restore_opening() -> void:
	board.restore_opening()

func reset_shoveler() -> void:
	_place_shoveler()
	shoveler.reset_round()

func spawn_round() -> void:
	_spawn.spawn(self)
	PlayLog.round_event("round_spawn", self)

func roll_random() -> LevelDefinition:
	return _spawn.roll_random(self)

func play_sound(kind: String) -> void:
	sounds.play(kind)

func _check_level_clear() -> void:
	round.check_level_clear()

func _on_shoveler_started() -> void:
	for apple in live_apples():
		apple.begin()

func _on_shoveler_landed() -> void:
	if round.round_over:
		return
	sounds.play("ooph")

func _unhandled_input(event: InputEvent) -> void:
	round.handle_input(event)

func _on_apple_splatted(apple: CrabbyBasic2D) -> void:
	PlayLog.apple_event("splat", apple)
	round.on_apple_splatted(apple.splat_points())

func _on_apple_gone(apple: CrabbyBasic2D) -> void:
	_apples.erase(apple)
	round.on_apple_gone()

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
	if round.round_over:
		return
	sounds.play("dig")

func _on_shoveler_dig() -> void:
	if round.round_over:
		return
	board.dig_step(_cell_ahead())

func _on_shoveler_smash_began() -> void:
	if round.round_over:
		return
	var cell := _cell_ahead()
	if escaping_apple_in(cell) != null:
		return
	if stuck_apple_in(cell) != null:
		sounds.play("smash")
	else:
		sounds.play("dig")

func _on_shoveler_smash() -> void:
	if round.round_over:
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
