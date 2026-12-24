@tool
class_name GameLevelsBasic2D
extends Resource

# Every designed round, in order. The first entry is level 1.
# random_level is not one of those rounds. After the last designed round,
# the player can keep going and each clear rolls that level again.

@export var rounds: Array[LevelDefinitionBasic2D] = []:
	set(value):
		rounds = value
		_name_rounds()

func _name_rounds() -> void:
	for index in rounds.size():
		if rounds[index] == null:
			continue
		rounds[index].resource_name = "Level %d" % [index + 1]

@export var random_level: LevelDefinitionBasic2D:
	set(value):
		random_level = value
		if random_level != null:
			random_level.resource_name = "Random"
