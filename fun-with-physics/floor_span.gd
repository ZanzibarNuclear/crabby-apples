class_name FloorSpanFunPhysics2D
extends StaticBody2D

const FLOOR_CENTER_Y := 14.0
const FLOOR_HEIGHT := 4.0
const BRICK := Color(0.78039217, 0.43529412, 0.101960786, 0.41960785)
const STONE := Color(0.5372549, 0.49803922, 0.5176471, 0.5529412)

var ground := false

func rebuild(segments: Array[Vector2]) -> void:
	for child in get_children():
		remove_child(child)
		child.free()
	var color := STONE if ground else BRICK
	for segment in segments:
		var width := segment.y - segment.x
		if width <= 0.0:
			continue
		var shape := RectangleShape2D.new()
		shape.size = Vector2(width, FLOOR_HEIGHT)
		var collision := CollisionShape2D.new()
		collision.shape = shape
		collision.position = Vector2((segment.x + segment.y) * 0.5, FLOOR_CENTER_Y)
		collision.debug_color = color
		add_child(collision)
