class_name CrabbyRound
extends RefCounted

# Score, lives, pause, retry, level clear, and advancement.
# The host still owns spawn, the board, and the Shoveler.

const CHAIN_POINTS := 5
const CLEAR_POINTS := 20
const CLEAR_PAUSE := 5.0
const START_LIVES := 3
const MAX_LIVES := 5

var host: Node
var ui: CrabbyUI
var score := 0
var lives := START_LIVES
var level_number := 1
var random_run := false
var rolled: LevelDefinition
var round_over := false
var _restarting := false
var _offering_random := false
var _savoring := false
var _savor_id := 0

func setup(game: Node, frame: CrabbyUI) -> void:
	host = game
	ui = frame
	level_number = int(game.get("level_number"))
	ui.restart_confirmed.connect(_on_restart_confirmed)
	ui.restart_canceled.connect(_on_restart_canceled)
	ui.random_confirmed.connect(_on_random_confirmed)
	ui.random_canceled.connect(_on_random_canceled)
	ui.quit_confirmed.connect(_on_quit_confirmed)
	ui.quit_canceled.connect(_on_quit_canceled)
	ui.game_over_confirmed.connect(_on_game_over_confirmed)
	ui.game_over_canceled.connect(_on_game_over_canceled)
	ui.help_changed.connect(refresh_pause)
	ui.set_level(level_number)
	ui.set_score(score)
	ui.set_lives(lives)
	refresh_pause()

func uses_random_layout() -> bool:
	return random_run

func rolled_layout() -> LevelDefinition:
	return rolled

func level_this_round() -> LevelDefinition:
	if random_run:
		return rolled
	var levels: GameLevels = host.get("levels")
	if levels == null:
		return null
	var index := level_number - 1
	if index < 0 or index >= levels.rounds.size():
		return null
	return levels.rounds[index]

func refresh_pause() -> void:
	if host == null or not host.is_inside_tree():
		return
	host.get_tree().paused = (
		_savoring
		or ui.is_asking_restart()
		or ui.is_asking_random()
		or ui.is_asking_quit()
		or ui.is_asking_game_over()
		or ui.is_help_visible()
	)

func handle_input(event: InputEvent) -> void:
	if event.is_echo() or not event.is_pressed():
		return
	if event.is_action("quit"):
		_on_quit_pressed()
	elif event.is_action("replay"):
		_on_replay_pressed()
	elif event.is_action("help"):
		ui.show_help()

func on_shoveler_caught() -> void:
	if round_over:
		return
	round_over = true
	PlayLog.round_event("death", host)
	_play("clank")
	host.halt_apples()
	# Keep the reserve count until the next round is set up. The Shoveler
	# on the board is the life that was just lost.
	if lives > 1:
		ui.show_retry()
		return
	ui.show_game_over()
	ui.ask_game_over()
	refresh_pause()

func on_apple_splatted(points: int) -> void:
	_add_score(points)
	_play("splat")

func on_apple_chained() -> void:
	_add_score(CHAIN_POINTS)

func on_apple_gone() -> void:
	if host != null and host.is_inside_tree():
		host.call_deferred("_check_level_clear")

func check_level_clear() -> void:
	if host == null or not host.is_inside_tree():
		return
	if _restarting or round_over or _offering_random or _savoring or host.shoveler_dead():
		return
	if not host.live_apples().is_empty():
		return
	_savoring = true
	_savor_id += 1
	var savor_id := _savor_id
	PlayLog.round_event("level_clear", host)
	_add_score(CLEAR_POINTS)
	lives = mini(MAX_LIVES, lives + 1)
	ui.set_lives(lives)
	_play("tada")
	ui.show_clear()
	refresh_pause()
	await host.get_tree().create_timer(CLEAR_PAUSE, true).timeout
	if savor_id != _savor_id or _restarting:
		return
	_savoring = false
	refresh_pause()
	var next := level_number + 1
	if random_run:
		rolled = host.roll_random()
		_begin_round(next)
		return
	var levels: GameLevels = host.get("levels")
	if levels != null and next <= levels.rounds.size():
		_begin_round(next)
		return
	if levels != null and levels.random_level != null:
		_offer_random()
		return
	_win()

func _on_quit_pressed() -> void:
	if _restarting or ui.is_asking_restart() or ui.is_asking_random() or ui.is_asking_quit() or ui.is_asking_game_over():
		return
	ui.ask_quit()
	refresh_pause()

func _on_quit_confirmed() -> void:
	host.get_tree().quit()

func _on_quit_canceled() -> void:
	refresh_pause()

func _on_replay_pressed() -> void:
	if _restarting or ui.is_asking_restart() or ui.is_asking_random() or ui.is_asking_quit() or ui.is_asking_game_over():
		return
	if round_over:
		if host.shoveler_dead() and lives > 1:
			_reset_round(false)
		else:
			_reset_round(true)
		return
	ui.ask_restart()
	refresh_pause()

func _on_restart_confirmed() -> void:
	_reset_round(true)

func _on_restart_canceled() -> void:
	refresh_pause()

func _reset_round(full_restart: bool) -> void:
	if _restarting:
		return
	_restarting = true
	_savoring = false
	_savor_id += 1
	ui.hide_help()
	ui.hide_game_over()
	refresh_pause()
	host.clear_actors()
	await host.get_tree().process_frame
	if full_restart:
		score = 0
		lives = START_LIVES
		level_number = 1
		random_run = false
		rolled = null
	elif host.shoveler_dead():
		lives = maxi(lives - 1, 1)
	round_over = false
	_offering_random = false
	host.set("level_number", level_number)
	host.restore_opening()
	host.reset_shoveler()
	await _await_shoveler_physics()
	ui.set_level(level_number)
	ui.set_score(score)
	ui.set_lives(lives)
	ui.show_opening()
	host.spawn_round()
	PlayLog.round_event("round_start", host, {"restart": full_restart})
	_restarting = false
	refresh_pause()

func _begin_round(number: int) -> void:
	level_number = number
	host.set("level_number", level_number)
	host.restore_opening()
	host.reset_shoveler()
	await _await_shoveler_physics()
	ui.set_level(level_number)
	ui.show_opening()
	host.spawn_round()
	PlayLog.round_event("round_start", host)

func _await_shoveler_physics() -> void:
	# CharacterBody2D keeps the previous physics transform until the next
	# step. Spawning an apple on the old cell before that catch-up can
	# overlap the stale body and kill the Shoveler at the new spawn.
	var tree := host.get_tree()
	if tree == null:
		return
	await tree.physics_frame
	await tree.physics_frame

func _offer_random() -> void:
	_offering_random = true
	ui.ask_random()
	refresh_pause()

func _on_random_confirmed() -> void:
	_offering_random = false
	random_run = true
	rolled = host.roll_random()
	refresh_pause()
	_begin_round(level_number + 1)

func _on_random_canceled() -> void:
	_offering_random = false
	refresh_pause()
	_win()

func _on_game_over_confirmed() -> void:
	_reset_round(true)

func _on_game_over_canceled() -> void:
	refresh_pause()

func _win() -> void:
	round_over = true
	ui.show_outcome(true)

func _add_score(points: int) -> void:
	score += points
	ui.set_score(score)

func _play(kind: String) -> void:
	if host != null and host.has_method("play_sound"):
		host.play_sound(kind)
