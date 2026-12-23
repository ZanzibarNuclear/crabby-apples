class_name GoldenCrabby
extends Crabby

# Golden still wanders with the random strategy. Sight chase comes later.
# Fall distance and the short-fall stun also wait for the next pass.
func splat_points() -> int:
	return 20

func floors_to_splat() -> int:
	return 2
