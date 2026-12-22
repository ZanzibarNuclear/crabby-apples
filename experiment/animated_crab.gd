extends AnimatedSprite2D

var speed = 50
var direction = Vector2i.ZERO

func _ready() -> void:
	print("AnimatedCrab ", position)

func _process(delta: float) -> void:
	if Input.is_action_just_pressed("ui_right"):
		direction = Vector2i.RIGHT
	elif Input.is_action_just_pressed("ui_left"):
		direction = Vector2i.LEFT
	elif Input.is_action_just_pressed("ui_up"):
		direction = Vector2i.UP
	elif Input.is_action_just_pressed("ui_down"):
		direction = Vector2i.DOWN

	position += direction * speed * delta
