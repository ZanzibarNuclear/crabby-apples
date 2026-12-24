@tool
class_name LevelDefinitionBasic2D
extends Resource

# One round inside 2d-basic/levels.tres.
# The round number is its place in that list: the first round is level 1.
# fixed shows the apple grid. random is rolled when the round starts:
# a new shoveler spot, and a new set of apples, up to max_apples.

enum Placement { FIXED, RANDOM }

@export var placement: Placement = Placement.FIXED:
	set(value):
		placement = value
		notify_property_list_changed()

# Where the shoveler stands when the round begins.
# floor_number 0 is the ground-floor. column 0 is the left tile.
@export_range(0, 5) var shoveler_floor: int = 1
@export_range(0, 9) var shoveler_column: int = 7

@export var apples: Array[AppleSpawnBasic2D] = []
# A random round rolls between these two counts. The cells and the
# shoveler's cell are chosen again every time the round starts.
@export_range(1, 10) var min_apples: int = 5
@export_range(1, 10) var max_apples: int = 10

func _validate_property(property: Dictionary) -> void:
	var random := placement == Placement.RANDOM
	if (property.name == "min_apples" or property.name == "max_apples") and not random:
		property.usage = PROPERTY_USAGE_NO_EDITOR
	elif random and (property.name == "apples" or property.name == "shoveler_floor" or property.name == "shoveler_column"):
		property.usage = PROPERTY_USAGE_NO_EDITOR
