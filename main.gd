extends Node2D

@export var levels: Array[PackedScene] = []
var current_level: Node = null
var active_level = 1

func _ready() -> void:
	load_level(active_level)

func load_level(index: int) -> void:
	if index < 0 or index >= levels.size() or levels[index] == null:
		return
	get_tree().paused = false
	if current_level:
		remove_child(current_level)
		current_level.queue_free()
		current_level = null
	current_level = levels[index].instantiate()
	add_child(current_level)
	active_level = index
	PlayLog.event("variant", {"index": index})

func _process(_delta: float) -> void:
	if Input.is_action_just_pressed("play_game_1"):
		if active_level != 0:
			load_level(0)
	elif Input.is_action_just_pressed("play_game_2"):
		if active_level != 1:
			load_level(1)
	elif Input.is_action_just_pressed("play_game_3"):
		if active_level != 2:
			load_level(2)
	elif Input.is_action_just_pressed("play_game_4"):
		if active_level != 3:
			load_level(3)
