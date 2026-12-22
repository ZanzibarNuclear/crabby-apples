extends StaticBody2D

@export var velocity = Vector2i.ZERO

const SPEED = 200

func _ready() -> void:
	print("Static, so just sit here.")
