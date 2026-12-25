extends Node2D

const APPLE := preload("res://2d-physics/crabby_apple_physics_2d.tscn")

@onready var board: Node2D = $CrabbyPhysicsBoard

func _ready() -> void:
	spawn_apple(Vector2i(1, 0))

func spawn_apple(cell: Vector2i) -> RigidBody2D:
	var apple := APPLE.instantiate() as RigidBody2D
	add_child(apple)
	place_apple(apple, cell)
	apple.get_node("Rotten").play("default")
	return apple

func place_apple(apple: RigidBody2D, cell: Vector2i) -> void:
	var stand: Vector2 = board.stand_position(cell)
	apple.global_position = stand - Vector2(0, _collision_bottom(apple))
	apple.linear_velocity = Vector2.ZERO
	apple.angular_velocity = 0.0

func _collision_bottom(apple: RigidBody2D) -> float:
	var legs := apple.get_node("CollisionLegs") as CollisionShape2D	
	var bottom := legs.shape.get_rect().end.y
	return bottom
