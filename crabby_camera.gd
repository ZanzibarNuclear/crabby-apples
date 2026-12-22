extends Camera2D

# The one view. It fits the board into the frame's play opening and keeps it centered there.
# The opening is the PlayArea control, so editing the frame changes the fit.

@export var board: TileMapLayer
@export var play_area: Control

func _ready() -> void:
	make_current()
	get_viewport().size_changed.connect(fit_board)
	if play_area != null:
		play_area.resized.connect(fit_board)
	fit_board.call_deferred()

func fit_board() -> void:
	if board == null or play_area == null:
		return
	var opening := _opening()
	var board_rect := _board_rect()
	if opening.size.x <= 0.0 or opening.size.y <= 0.0 or board_rect.size.x <= 0.0:
		return
	var fit: Vector2 = opening.size / board_rect.size
	var z := minf(fit.x, fit.y)
	zoom = Vector2(z, z)
	var view := get_viewport_rect().size
	# Position is the world point kept at the center of the window.
	position = board_rect.get_center() - (opening.get_center() - view * 0.5) / z

# Screen rectangle inside the frame border.
func _opening() -> Rect2:
	var screen := play_area.get_global_rect()
	var style := play_area.get_theme_stylebox("panel")
	if style == null:
		return screen
	var left: int = style.get_border_width(SIDE_LEFT)
	var top: int = style.get_border_width(SIDE_TOP)
	var right: int = style.get_border_width(SIDE_RIGHT)
	var bottom: int = style.get_border_width(SIDE_BOTTOM)
	return Rect2(
		screen.position + Vector2(left, top),
		screen.size - Vector2(left + right, top + bottom)
	)

func _board_rect() -> Rect2:
	var cells := board.get_used_rect()
	var tile := Vector2(board.tile_set.tile_size)
	var first := board.to_global(board.map_to_local(cells.position))
	var origin := first - tile * 0.5
	return Rect2(origin, Vector2(cells.size) * tile)
