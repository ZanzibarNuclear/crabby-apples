extends Camera2D

@export var area: ColorRect

func _ready() -> void:
	var bounds := Rect2(area.position, area.size)
	position = bounds.get_center()
	var fit := get_viewport_rect().size / bounds.size
	var z := minf(fit.x, fit.y)
	zoom = Vector2(z, z)
