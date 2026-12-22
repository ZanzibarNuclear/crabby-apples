extends RigidBody2D


const SPEED = 300.0
const JUMP_VELOCITY = -400.0

func _ready():
	linear_velocity = Vector2i(0, -200)
