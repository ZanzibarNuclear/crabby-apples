@tool
extends EditorInspectorPlugin

func _can_handle(object: Object) -> bool:
	return object is LevelDefinition

func _parse_property(object: Object, type: Variant.Type, name: String, hint_type: PropertyHint, hint_string: String, usage_flags: int, wide: bool) -> bool:
	if name != "apples" or not object is LevelDefinition:
		return false
	if object.placement != LevelDefinition.Placement.FIXED:
		return false
	var grid: EditorProperty = preload("res://addons/crabby_levels/apple_grid_editor.gd").new()
	add_property_editor("apples", grid)
	return true
