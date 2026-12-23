class_name GreenCrabby
extends Crabby

# Green still wanders with the random strategy. Pursuit comes later.
# Fall distance and the short-fall stun also wait for the next pass.
func splat_points() -> int:
	return 40

func floors_to_splat() -> int:
	return 3
