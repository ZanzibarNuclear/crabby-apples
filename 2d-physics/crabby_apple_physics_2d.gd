extends RigidBody2D

const SPEED := -40.0

func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:
	var velocity := state.linear_velocity
	velocity.x = SPEED
	state.linear_velocity = velocity
