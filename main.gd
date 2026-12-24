extends Node2D

@export var levels: Array[PackedScene] = []
var current_level: Node = null
var active_level = 0

func _ready() -> void:
	load_level(active_level)

func load_level(index: int) -> void:
	if index < 0 or index >= levels.size() or levels[index] == null:
		return
	if current_level:
		remove_child(current_level)
		current_level.queue_free()
		current_level = null
	current_level = levels[index].instantiate()
	add_child(current_level)
	active_level = index

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action("play_game_1"):
		if active_level != 0:
			load_level(0)
	elif event.is_action("play_game_2"):
		if active_level != 1:
			load_level(1)
	elif event.is_action("play_game_3"):
		if active_level != 2:
			load_level(2)
