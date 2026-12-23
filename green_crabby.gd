class_name GreenCrabby
extends Crabby

# Green still wanders with the random strategy. Pursuit comes later.
# A knock-through of one or two floors stuns him. Three or more splat him.
func splat_points() -> int:
	return 40

func floors_to_splat() -> int:
	return 3
