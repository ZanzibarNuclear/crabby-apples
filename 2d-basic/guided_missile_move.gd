class_name GuidedMissileMoveBasic2D
extends AppleMoveBasic2D

# Green keeps its heading until a ladder or a floor crossing. At that
# intersection it chooses a direction toward the Shoveler, then sticks
# with that until the next intersection. On the Shoveler's floor, green
# steps off and walks toward him. A ladder that only leads away from
# his floor is ignored, and green keeps walking.
const SLACK := 4.0

func pick(apple: Node, point_kind: String, options: Array[int]) -> int:
	if options.is_empty():
		return -1
	if point_kind == "wall":
		return options[0]
	var usable := _without_wrong_way_climbs(apple, options)
	var toward := _toward_options(apple, usable)
	if not toward.is_empty():
		return toward[randi() % toward.size()]
	if usable.has(CrabbyBasic2D.Pick.STRAIGHT):
		return CrabbyBasic2D.Pick.STRAIGHT
	if usable.is_empty():
		return options[randi() % options.size()]
	return usable[randi() % usable.size()]

func _without_wrong_way_climbs(apple: Node, options: Array[int]) -> Array[int]:
	var usable: Array[int] = []
	for option in options:
		if _goes_away_vertically(apple, option):
			continue
		usable.append(option)
	return usable

func _goes_away_vertically(apple: Node, pick: int) -> bool:
	var way := _pick_direction(apple, pick)
	if way.y == 0:
		return false
	var shoveler := _shoveler(apple)
	if shoveler == null:
		return false
	var mine: Vector2 = apple.get_feet_position()
	var his: Vector2 = shoveler.get_feet_position()
	# Already on his floor. Climbing on would leave him behind.
	if _same_floor(apple, mine, his) or absf(his.y - mine.y) <= SLACK:
		return true
	if way.y < 0:
		return his.y > mine.y + SLACK
	return his.y < mine.y - SLACK

func _toward_options(apple: Node, options: Array[int]) -> Array[int]:
	var toward: Array[int] = []
	var climb_only := _passed_on_another_floor(apple)
	for option in options:
		if climb_only and not _is_climb(apple, option):
			continue
		if _pick_closes(apple, option):
			toward.append(option)
	if toward.is_empty() and climb_only:
		for option in options:
			if _pick_closes(apple, option):
				toward.append(option)
	return toward

# Walking on a different floor, with the Shoveler no longer ahead.
func _passed_on_another_floor(apple: Node) -> bool:
	if apple.direction.y != 0:
		return false
	var shoveler := _shoveler(apple)
	if shoveler == null or apple.board == null:
		return false
	var mine: Vector2 = apple.get_feet_position()
	var his: Vector2 = shoveler.get_feet_position()
	if _same_floor(apple, mine, his):
		return false
	if apple.direction.x < 0:
		return his.x >= mine.x - SLACK
	if apple.direction.x > 0:
		return his.x <= mine.x + SLACK
	return false

func _is_climb(apple: Node, pick: int) -> bool:
	var way := _pick_direction(apple, pick)
	return way.y != 0

func _pick_closes(apple: Node, pick: int) -> bool:
	var way := _pick_direction(apple, pick)
	if way == Vector2i.ZERO:
		return false
	var shoveler := _shoveler(apple)
	if shoveler == null:
		return false
	var mine: Vector2 = apple.get_feet_position()
	var his: Vector2 = shoveler.get_feet_position()
	if way.x < 0:
		return his.x < mine.x - SLACK
	if way.x > 0:
		return his.x > mine.x + SLACK
	if way.y < 0:
		return his.y < mine.y - SLACK
	if way.y > 0:
		return his.y > mine.y + SLACK
	return false

func _pick_direction(apple: Node, pick: int) -> Vector2i:
	if pick == CrabbyBasic2D.Pick.STRAIGHT:
		return apple.direction
	if pick == CrabbyBasic2D.Pick.REVERSE:
		return -apple.direction
	if pick == CrabbyBasic2D.Pick.UP:
		return Vector2i.UP
	if pick == CrabbyBasic2D.Pick.DOWN:
		return Vector2i.DOWN
	if pick == CrabbyBasic2D.Pick.LEFT:
		return Vector2i.LEFT
	if pick == CrabbyBasic2D.Pick.RIGHT:
		return Vector2i.RIGHT
	return Vector2i.ZERO

func _same_floor(apple: Node, mine: Vector2, his: Vector2) -> bool:
	var board: Node = apple.board
	return board.floor_number(board.feet_cell(mine)) == board.floor_number(board.feet_cell(his))

func _shoveler(apple: Node) -> Node2D:
	var game := apple.get_parent()
	if game == null:
		return null
	return game.get_node_or_null("Shoveler") as Node2D
