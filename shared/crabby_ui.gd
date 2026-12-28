class_name CrabbyUI
extends CanvasLayer

const OPENING_MESSAGE := "Watch out! Apples are on the loose!!"
const RETRY_MESSAGE := "You died. Try again? (p)"
const DIED_MESSAGE := "You died. Play again? (p)"
const GAME_OVER_MESSAGE := "Game Over"
const WON_MESSAGE := "You won! Play again? (p)"
const CLEAR_MESSAGE := "Level clear!"

signal restart_confirmed
signal restart_canceled
signal random_confirmed
signal random_canceled
signal quit_confirmed
signal quit_canceled
signal game_over_confirmed
signal game_over_canceled
signal help_changed

@onready var _level: Label = $Frame/TopBar/Stats/Level
@onready var _score: Label = $Frame/TopBar/Stats/Score
@onready var _spare_lives: Array[TextureRect] = [
	$Frame/TopBar/Stats/Lives/Spare1,
	$Frame/TopBar/Stats/Lives/Spare2,
	$Frame/TopBar/Stats/Lives/Spare3,
	$Frame/TopBar/Stats/Lives/Spare4,
]
@onready var _message: Label = $Frame/BottomBar/Message
@onready var _help_button: Button = $Frame/BottomBar/HelpButton
@onready var _controls: AcceptDialog = $ControlsHelp
@onready var _restart_confirm: ConfirmationDialog = $Restart
@onready var _random_confirm: ConfirmationDialog = $Random
@onready var _quit_confirm: ConfirmationDialog = $Quit
@onready var _game_over: ConfirmationDialog = $GameOver
# Help is exclusive, so it steps aside while quit asks. No puts it back.
var _restore_help := false
var _help_open := false

func _ready() -> void:
	_restart_confirm.confirmed.connect(func() -> void: restart_confirmed.emit())
	_restart_confirm.canceled.connect(func() -> void: restart_canceled.emit())
	_random_confirm.confirmed.connect(func() -> void: random_confirmed.emit())
	_random_confirm.canceled.connect(func() -> void: random_canceled.emit())
	_quit_confirm.confirmed.connect(func() -> void: quit_confirmed.emit())
	_quit_confirm.canceled.connect(_on_quit_dialog_canceled)
	_game_over.confirmed.connect(func() -> void: game_over_confirmed.emit())
	_game_over.canceled.connect(func() -> void: game_over_canceled.emit())
	_controls.confirmed.connect(_on_help_closed)
	_controls.canceled.connect(_on_help_closed)
	_controls.close_requested.connect(_on_help_closed)
	_help_button.pressed.connect(show_help)
	set_message(OPENING_MESSAGE)

func play_area() -> Control:
	return $Frame/PlayArea

func set_level(number: int) -> void:
	_level.text = "Level %d" % number

func set_score(points: int) -> void:
	_score.text = "Score %d" % points

# The shoveler on the board is one life. The frame shows only the spares.
func set_lives(lives: int) -> void:
	var extras := maxi(lives - 1, 0)
	for index in _spare_lives.size():
		_spare_lives[index].visible = index < extras

func set_message(text: String) -> void:
	_message.text = text

func show_retry() -> void:
	set_message(RETRY_MESSAGE)

func show_outcome(won: bool) -> void:
	set_message(WON_MESSAGE if won else DIED_MESSAGE)

func show_game_over() -> void:
	set_message(GAME_OVER_MESSAGE)

func show_clear() -> void:
	set_message(CLEAR_MESSAGE)

# Back to the warning. A restart closes help if it is still up.
func show_opening() -> void:
	set_message(OPENING_MESSAGE)
	hide_help()

func ask_restart() -> void:
	if _restart_confirm.visible:
		return
	_restart_confirm.popup_centered()

func is_asking_restart() -> bool:
	return _restart_confirm.visible

func ask_random() -> void:
	if _random_confirm.visible:
		return
	_random_confirm.popup_centered(Vector2i(480, 150))

func is_asking_random() -> bool:
	return _random_confirm.visible

func ask_quit() -> void:
	if _quit_confirm.visible:
		return
	_restore_help = is_help_visible()
	if _restore_help:
		hide_help()
	_quit_confirm.popup_centered()

func is_asking_quit() -> bool:
	return _quit_confirm.visible

func ask_game_over() -> void:
	if _game_over.visible:
		return
	_game_over.popup_centered()

func hide_game_over() -> void:
	if _game_over.visible:
		_game_over.hide()

func is_asking_game_over() -> bool:
	return _game_over.visible

func is_help_visible() -> bool:
	return _help_open or _controls.visible

func _on_quit_dialog_canceled() -> void:
	if _restore_help:
		_restore_help = false
		show_help()
	quit_canceled.emit()

func show_help() -> void:
	if _help_open:
		return
	_help_open = true
	help_changed.emit()
	_fit_help.call_deferred()

func _fit_help() -> void:
	if not _help_open:
		return
	var fit := Vector2i(_controls.get_contents_minimum_size())
	_controls.popup_centered(fit)

func hide_help() -> void:
	if not _help_open and not _controls.visible:
		return
	_help_open = false
	_controls.hide()
	help_changed.emit()

func _on_help_closed() -> void:
	hide_help()
