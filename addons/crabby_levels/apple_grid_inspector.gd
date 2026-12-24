@tool
extends EditorInspectorPlugin

func _can_handle(object: Object) -> bool:
	return object is LevelDefinitionBasic2D

func _parse_property(object: Object, type: Variant.Type, name: String, hint_type: PropertyHint, hint_string: String, usage_flags: int, wide: bool) -> bool:
	if name != "apples" or not object is LevelDefinitionBasic2D:
		return false
	if object.placement != LevelDefinitionBasic2D.Placement.FIXED:
		return false
	var grid: EditorProperty = preload("res://addons/crabby_levels/apple_grid_editor.gd").new()
	add_property_editor("apples", grid)
	return true
