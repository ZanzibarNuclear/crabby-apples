extends RigidBody2D

const SPEED := 40.0
var direction := 1.0

func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:
	for index in state.get_contact_count():
		var normal := state.get_contact_local_normal(index)
		if normal.x * direction < -0.7:
			direction = -direction
			break
	var velocity := state.linear_velocity
	velocity.x = direction * SPEED
	state.linear_velocity = velocity
