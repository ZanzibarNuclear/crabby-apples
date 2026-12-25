class_name ShovelerPhysics2D
extends CharacterBody2D

# Standing pose for strategy tests. Both collision shapes share this bottom.
const FEET_FROM_ORIGIN := 12.0

func _ready() -> void:
	add_to_group("shoveler")
	$FacingFront.disabled = true
	$Sideways.disabled = false
	$AnimatedSprite2D.play("carry")

func feet_position() -> Vector2:
	return global_position + Vector2(0, FEET_FROM_ORIGIN)

func get_feet_position() -> Vector2:
	return feet_position()
