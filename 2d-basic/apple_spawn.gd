@tool
class_name AppleSpawnBasic2D
extends Resource

# One apple at the start of a level.
# floor_number 0 is the ground-floor. column is the tile x, 0 at the left.

enum Kind { ROTTEN, GOLDEN, GREEN }
enum Facing { LEFT, RIGHT }

@export var kind: Kind = Kind.ROTTEN
@export_range(0, 5) var floor_number: int = 0
@export_range(0, 9) var column: int = 0
@export var facing: Facing = Facing.LEFT

func kind_name() -> String:
	match kind:
		Kind.GOLDEN:
			return "golden"
		Kind.GREEN:
			return "green"
		_:
			return "rotten"

func facing_name() -> String:
	if facing == Facing.RIGHT:
		return "right"
	return "left"

func facing_dir() -> Vector2i:
	if facing == Facing.RIGHT:
		return Vector2i.RIGHT
	return Vector2i.LEFT
