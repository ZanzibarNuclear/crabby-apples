extends Area2D

var speed = 200

func _ready() -> void:
	print("Ready in this general area")
	body_entered.connect(_on_body_entered)

func _process(delta):
	position += Vector2i.DOWN * speed * delta

func _on_body_entered(body: Node2D) -> void:
	if body.name == "BrickWall":
		speed -= 20
		print("slow down: ", speed)
	else:
		print("crossing the border")
		position.y = 0
	
	if speed < 0:
		speed = 0

	print(body)
